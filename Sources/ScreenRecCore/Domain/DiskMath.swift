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
    /// BR-13 (I2a): dừng khi còn dưới max(500 MB, capture.mov × 1,3 + 300 MB), để sau khi dừng vẫn đủ chỗ tạo file.
    public static func stopThreshold(intermediateBytes: Int64) -> Int64 {
        max(stopBelow, Int64(Double(max(0, intermediateBytes)) * 1.3) + 300_000_000)
    }

    public static func mustStop(freeBytes: Int64, intermediateBytes: Int64 = 0) -> Bool {
        freeBytes < stopThreshold(intermediateBytes: intermediateBytes)
    }

    /// Ước tính một file mp3 192 kbps: 24 KB mỗi giây.
    public static let mp3BytesPerSecond: Double = 24_000

    /// I2b: chỗ trống cần để tạo file: mp4 ≈ capture.mov × 1,1, mỗi mp3 24 KB/giây, cộng 100 MB dự phòng.
    public static func finalizeRequiredBytes(intermediateBytes: Int64, duration: Double, mp3Count: Int) -> Int64 {
        let mp4 = Int64(Double(max(0, intermediateBytes)) * 1.1)
        let mp3 = Int64(mp3BytesPerSecond * max(0, duration)) * Int64(max(0, mp3Count))
        return mp4 + mp3 + 100_000_000
    }

    /// Badge 19: "Còn {x} GB trống · khoảng {y} giờ ở mức {chất lượng}".
    public static func freeLine(freeBytes: Int64, quality: Quality) -> String {
        let h = hours(freeBytes: freeBytes, quality: quality)
        let duration = h >= 1 ? "\(Int(h)) giờ" : "\(Int(h * 60)) phút"
        return "Còn \(Format.gigabytes(freeBytes)) GB trống · khoảng \(duration) ở mức \(quality.title)"
    }
}

public protocol DiskSpaceProviding {
    /// Dung lượng hiển thị cho người dùng (badge 19, hỏi lại trước khi ghi).
    func freeBytes(at url: URL) -> Int64?
    /// Dung lượng trống thật, dùng khi quyết định dừng ghi hay có tạo file được không.
    func realFreeBytes(at url: URL) -> Int64?
}

extension DiskSpaceProviding {
    public func realFreeBytes(at url: URL) -> Int64? { freeBytes(at: url) }
}

public struct SystemDiskSpace: DiskSpaceProviding {
    public init() {}

    /// Đọc dung lượng của ổ chứa `url`. Thư mục chưa tồn tại thì đi ngược lên thư mục cha gần nhất.
    public func freeBytes(at url: URL) -> Int64? {
        let values = try? existingAncestor(of: url).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    /// Chỗ trống thật của ổ (không tính phần macOS có thể dọn khi cần), cho BR-13 và kiểm tra trước khi tạo file.
    public func realFreeBytes(at url: URL) -> Int64? {
        let values = try? existingAncestor(of: url).resourceValues(forKeys: [.volumeAvailableCapacityKey])
        return values?.volumeAvailableCapacity.map(Int64.init)
    }

    private func existingAncestor(of url: URL) -> URL {
        var probe = url.standardizedFileURL
        while !FileManager.default.fileExists(atPath: probe.path) && probe.path != "/" {
            probe.deleteLastPathComponent()
        }
        return probe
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
