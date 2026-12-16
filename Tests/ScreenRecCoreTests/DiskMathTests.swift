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
