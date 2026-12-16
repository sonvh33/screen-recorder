import Foundation

public enum DiskMath {
    /// Dưới mức này thì hỏi lại trước khi ghi (BR-04).
    public static let confirmBelow: Int64 = 2_000_000_000
    /// Dưới mức này khi đang ghi thì dừng và lưu (BR-13).
    public static let stopBelow: Int64 = 500_000_000

    public static func hours(freeBytes: Int64, quality: Quality) -> Double {
        Double(max(0, freeBytes)) / quality.bytesPerHour
    }

    public static func needsConfirm(freeBytes: Int64) -> Bool { freeBytes < confirmBelow }
    public static func mustStop(freeBytes: Int64) -> Bool { freeBytes < stopBelow }

    /// Badge 19: "Còn {x} GB trống · khoảng {y} giờ ở mức {chất lượng}".
    public static func freeLine(freeBytes: Int64, quality: Quality) -> String {
        let h = hours(freeBytes: freeBytes, quality: quality)
        let duration = h >= 1 ? "\(Int(h)) giờ" : "\(Int(h * 60)) phút"
        return "Còn \(Format.gigabytes(freeBytes)) GB trống · khoảng \(duration) ở mức \(quality.title)"
    }
}

public protocol DiskSpaceProviding {
    func freeBytes(at url: URL) -> Int64?
}

public struct SystemDiskSpace: DiskSpaceProviding {
    public init() {}

    /// Đọc dung lượng của ổ chứa `url`. Thư mục chưa tồn tại thì đi ngược lên thư mục cha gần nhất.
    public func freeBytes(at url: URL) -> Int64? {
        var probe = url.standardizedFileURL
        while !FileManager.default.fileExists(atPath: probe.path) && probe.path != "/" {
            probe.deleteLastPathComponent()
        }
        let values = try? probe.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }
}

public enum FolderCheck {
    /// BR-01: tự tạo thư mục nếu chưa có, rồi kiểm tra ghi được.
    public static func ensureWritable(_ url: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            return false
        }
        return FileManager.default.isWritableFile(atPath: url.path)
    }
}
