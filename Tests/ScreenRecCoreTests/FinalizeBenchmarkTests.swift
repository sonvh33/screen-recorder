import Foundation
import Testing
@testable import ScreenRecCore

/// NFR-06: đo thời gian tạo 4 file từ 10 phút ghi rồi suy ra 1 giờ. Chỉ chạy khi SCREENREC_BENCH=1.
@Suite(.enabled(if: Env.hasVideoEncoder && ProcessInfo.processInfo.environment["SCREENREC_BENCH"] == "1", "đặt SCREENREC_BENCH=1 để đo"))
struct FinalizeBenchmarkTests {
    @Test(.timeLimit(.minutes(30))) func tenMinutesWithFourOutputs() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bench-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let mov = dir.appendingPathComponent("capture.mov")
        let seconds = 600.0
        let writeStart = Date()
        try await Synthetic.writeIntermediate(to: mov, seconds: seconds)
        let writeTime = Date().timeIntervalSince(writeStart)
        let movBytes = (try FileManager.default.attributesOfItem(atPath: mov.path)[.size] as? NSNumber)?.int64Value ?? 0

        let plan = OutputPlan.make(baseName: "Bench", folder: dir, exportMp3: true, hasMic: true)
        let clock = ContinuousClock()
        let start = clock.now
        var began: [Int: Duration] = [:]
        var ended: [Int: Duration] = [:]
        let saved = try await Finalizer().run(input: mov, plan: plan, lenient: false) { i, f in
            let at = clock.now - start
            if began[i] == nil { began[i] = at }
            if f == 1 { ended[i] = at }
        }
        let total = Self.seconds(clock.now - start)
        #expect(saved.count == 4)
        let steps = plan.indices.map { i in
            "\(plan[i].kind.rawValue)=\(String(format: "%.1f", Self.seconds(began[i] ?? .zero)))..\(String(format: "%.1f", Self.seconds(ended[i] ?? .zero)))s"
        }.joined(separator: " ")
        print("BENCH intermediate: \(Int(seconds)) s, \(movBytes) bytes, written in \(String(format: "%.1f", writeTime)) s")
        print("BENCH finalize 4 outputs: \(String(format: "%.1f", total)) s (\(steps))")
        print("BENCH extrapolated 1 h: \(String(format: "%.1f", total * 3_600 / seconds)) s")
    }

    static func seconds(_ d: Duration) -> Double { Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18 }
}
