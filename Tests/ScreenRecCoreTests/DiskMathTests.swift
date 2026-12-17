import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct DiskMathTests {
    @Test func freeLineMatchesPrototype() {
        #expect(DiskMath.freeLine(freeBytes: 16_000_000_000, quality: .standard) == "Còn 16 GB trống · khoảng 13 giờ ở mức Tiêu chuẩn")
        #expect(DiskMath.freeLine(freeBytes: 16_000_000_000, quality: .high) == "Còn 16 GB trống · khoảng 4 giờ ở mức Nét")
    }

    @Test func underOneHourShowsMinutes() {
        #expect(DiskMath.freeLine(freeBytes: 800_000_000, quality: .standard) == "Còn 0,8 GB trống · khoảng 40 phút ở mức Tiêu chuẩn")
    }

    @Test func thresholds() {
        #expect(DiskMath.needsConfirm(freeBytes: 1_999_999_999))
        #expect(!DiskMath.needsConfirm(freeBytes: 2_000_000_000))
        #expect(DiskMath.mustStop(freeBytes: 499_999_999))
        #expect(!DiskMath.mustStop(freeBytes: 500_000_000))
    }

    /// I2a: ngưỡng dừng = max(500 MB, capture.mov × 1,3 + 300 MB) để còn chỗ tạo file sau khi dừng.
    @Test func stopThresholdGrowsWithIntermediate() {
        #expect(!DiskMath.mustStop(freeBytes: 500_000_000, intermediateBytes: 100_000_000))  // 430 MB < 500 MB
        #expect(DiskMath.mustStop(freeBytes: 1_599_999_999, intermediateBytes: 1_000_000_000))
        #expect(!DiskMath.mustStop(freeBytes: 1_600_000_000, intermediateBytes: 1_000_000_000))
        #expect(DiskMath.mustStop(freeBytes: 5_000_000_000, intermediateBytes: 4_000_000_000))  // cần 5,5 GB
    }

    /// I2b: cần ≈ capture.mov × 1,1 + mỗi mp3 24 KB/giây × thời lượng + 100 MB dự phòng.
    @Test func finalizeRequirement() {
        #expect(DiskMath.finalizeRequiredBytes(intermediateBytes: 1_000_000_000, duration: 0, mp3Count: 0) == 1_200_000_000)
        #expect(DiskMath.finalizeRequiredBytes(intermediateBytes: 2_000_000_000, duration: 3_600, mp3Count: 3)
                == 2_200_000_000 + 3 * 86_400_000 + 100_000_000)
    }

    @Test func realFreeSpaceIsAvailableCapacity() {
        let url = FileManager.default.temporaryDirectory
        let real = SystemDiskSpace().realFreeBytes(at: url)
        let expected = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity
        #expect(real != nil)
        #expect(real.map { abs($0 - Int64(expected ?? 0)) < 200_000_000 } == true)
    }

    @Test func systemDiskSpaceReadsExistingAncestor() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID())/deeper")
        let bytes = SystemDiskSpace().freeBytes(at: missing)
        #expect((bytes ?? 0) > 0)
    }

    @Test func folderCheck() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("rec-\(UUID())/sub")
        defer { try? FileManager.default.removeItem(at: dir.deletingLastPathComponent()) }
        #expect(FolderCheck.ensureWritable(dir))
        #expect(FileManager.default.fileExists(atPath: dir.path))
        #expect(!FolderCheck.ensureWritable(URL(fileURLWithPath: "/System/ScreenRecTest")))
    }
}
