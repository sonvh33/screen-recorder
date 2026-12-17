import AVFoundation
import Foundation

public struct SessionInfo: Codable, Equatable, Sendable {
    public var startedAt: Date
    public var sourceName: String
    public var quality: Quality
    public var hasMic: Bool
    public var exportMp3: Bool
    public var baseName: String

    public init(startedAt: Date, sourceName: String, quality: Quality, hasMic: Bool, exportMp3: Bool, baseName: String) {
        self.startedAt = startedAt
        self.sourceName = sourceName
        self.quality = quality
        self.hasMic = hasMic
        self.exportMp3 = exportMp3
        self.baseName = baseName
    }

    public var id: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: startedAt)
    }
}

public struct PendingRecording: Equatable, Sendable {
    public let directory: URL
    public let info: SessionInfo
    public var movieURL: URL { directory.appendingPathComponent("capture.mov") }
}

/// Thư mục tạm `.screenrec-tmp/<id>/` trong thư mục lưu (BR-14).
public struct RecoveryStore {
    public static let folderName = ".screenrec-tmp"
    public let saveFolder: URL

    public init(saveFolder: URL) { self.saveFolder = saveFolder }

    public var root: URL { saveFolder.appendingPathComponent(Self.folderName, isDirectory: true) }

    public func create(_ info: SessionInfo) throws -> PendingRecording {
        let fm = FileManager.default
        var dir = root.appendingPathComponent(info.id, isDirectory: true)
        var n = 2
        while fm.fileExists(atPath: dir.path) {
            dir = root.appendingPathComponent("\(info.id)-\(n)", isDirectory: true)
            n += 1
        }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(info).write(to: dir.appendingPathComponent("session.json"), options: .atomic)
        return PendingRecording(directory: dir, info: info)
    }

    /// Bản ghi dở có cả session.json và capture.mov, cũ nhất trước. Không bao giờ xóa gì ở đây: thư mục thiếu
    /// capture.mov có thể là phiên đang ghi (session.json đã có, capture.mov chưa tạo) hoặc của instance khác.
    public func scanUnfinished() -> [PendingRecording] {
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        var found: [PendingRecording] = []
        for listed in dirs {
            // Dựng lại URL từ root để giữ đúng dạng đường dẫn mà create() trả về (contentsOfDirectory trả về /private/var).
            let dir = root.appendingPathComponent(listed.lastPathComponent, isDirectory: true)
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("session.json")),
                  let info = try? dec.decode(SessionInfo.self, from: data) else { continue }
            let p = PendingRecording(directory: dir, info: info)
            if fm.fileExists(atPath: p.movieURL.path) { found.append(p) }
        }
        return found.sorted { $0.info.startedAt < $1.info.startedAt }
    }

    public func remove(_ p: PendingRecording) throws {
        let fm = FileManager.default
        try fm.removeItem(at: p.directory)
        // rmdir chỉ xóa thư mục rỗng, không bao giờ đệ quy. Nếu có phiên khác vừa tạo thì nó tự thất bại an toàn.
        if let rest = try? fm.contentsOfDirectory(atPath: root.path), rest.allSatisfy({ $0 == ".DS_Store" }) {
            if !rest.isEmpty { try? fm.removeItem(at: root.appendingPathComponent(".DS_Store")) }
            _ = rmdir(root.path)
        }
    }
}

public enum MediaProbe {
    public static func duration(of url: URL) async -> Double? {
        guard let d = try? await AVURLAsset(url: url).load(.duration), d.isNumeric, d.seconds > 0 else { return nil }
        return d.seconds
    }
}
