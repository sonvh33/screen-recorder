import Foundation
import Testing
@testable import ScreenRecCore

/// C1: PCMReader chuyển `body` sang một khối GCD. Nếu `body` không thật sự escaping, bản release (-O)
/// trap khi khối còn giữ closure sau lúc continuation resume (khoảng 1% mỗi lần đọc).
/// Test này đọc hàng nghìn lần song song để bắt lỗi đó. Chỉ chạy khi SCREENREC_STRESS=1, qua scripts/stress-release.sh.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["SCREENREC_STRESS"] == "1", "đặt SCREENREC_STRESS=1 để chạy"))
struct PCMReaderReleaseStressTests {
    @Test func thousandsOfReadsDoNotTrap() async throws {
        let mov = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: mov) }
        try await Synthetic.writeIntermediate(to: mov, seconds: 0.2, hasMic: false)
        let rounds = Int(ProcessInfo.processInfo.environment["SCREENREC_STRESS_READS"] ?? "") ?? 4_000
        let width = 8
        let total = try await withThrowingTaskGroup(of: Int.self) { group in
            for w in 0..<width {
                group.addTask {
                    var reads = 0
                    for _ in stride(from: w, to: rounds, by: width) {
                        var frames = 0
                        try await PCMReader.read(url: mov, trackIndices: nil) { frames += $0.count / 2 }
                        if frames > 0 { reads += 1 }
                    }
                    return reads
                }
            }
            return try await group.reduce(0, +)
        }
        #expect(total == rounds)
    }
}
