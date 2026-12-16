import Foundation

public enum OutputKind: String, CaseIterable, Codable, Sendable {
    case mp4, mp3Mix, mp3System, mp3Mic

    /// Hậu tố tên file theo BR-09.
    public var suffix: String {
        switch self {
        case .mp4: return ""
        case .mp3Mix: return " - tieng-tron"
        case .mp3System: return " - tieng-he-thong"
        case .mp3Mic: return " - tieng-mic"
        }
    }

    public var fileExtension: String { self == .mp4 ? "mp4" : "mp3" }
    public var badge: String { self == .mp4 ? "MP4" : "MP3" }

    /// Dòng trong danh sách bước ở màn Đang tạo file (badge 25).
    public var stepTitle: String {
        self == .mp4 ? "Video mp4 kèm tiếng trộn" : String(suffix.dropFirst(3)) + ".mp3"
    }

    /// Tên bước đang làm, hiện cạnh thanh tiến trình.
    public var progressTitle: String {
        self == .mp4 ? "Tạo video mp4" : "Tạo " + stepTitle
    }

    /// Chỉ số track tiếng trong file trung gian: 0 là hệ thống, 1 là mic. nil là trộn mọi track.
    public var audioTracks: [Int]? {
        switch self {
        case .mp4: return nil
        case .mp3Mix: return [0, 1]
        case .mp3System: return [0]
        case .mp3Mic: return [1]
        }
    }
}

public struct OutputFile: Equatable, Sendable {
    public let kind: OutputKind
    public let url: URL
}

public enum OutputPlan {
    public static func baseName(startedAt: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return "ScreenRec " + f.string(from: startedAt)
    }

    /// BR-10: tắt mp3 thì chỉ mp4; không mic thì chỉ thêm mp3 hệ thống.
    public static func kinds(exportMp3: Bool, hasMic: Bool) -> [OutputKind] {
        guard exportMp3 else { return [.mp4] }
        return hasMic ? [.mp4, .mp3Mix, .mp3System, .mp3Mic] : [.mp4, .mp3System]
    }

    /// Trùng tên ở bất kỳ file nào thì cả nhóm cùng thêm (2), (3)... để các file của một lần ghi đi liền nhau.
    public static func make(
        baseName: String,
        folder: URL,
        exportMp3: Bool,
        hasMic: Bool,
        exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }
    ) -> [OutputFile] {
        let kinds = kinds(exportMp3: exportMp3, hasMic: hasMic)
        var n = 1
        while true {
            let base = n == 1 ? baseName : "\(baseName) (\(n))"
            let files = kinds.map {
                OutputFile(kind: $0, url: folder.appendingPathComponent(base + $0.suffix).appendingPathExtension($0.fileExtension))
            }
            if !files.contains(where: { exists($0.url) }) { return files }
            n += 1
        }
    }
}
