import Foundation
import Testing
@testable import ScreenRecCore

/// M1: chỉ báo tiến trình khi đổi từ 0,005 trở lên, luôn báo 0 và 1.
@Suite struct ProgressThrottleTests {
    @Test func emitsOnlyMeaningfulChanges() {
        var out: [Double] = []
        let t = ProgressThrottle { out.append($0) }
        for v in [0, 0.001, 0.004, 0.005, 0.0099, 0.0101, 0.5, 0.5, 0.503, 1, 1] { t(v) }
        #expect(out == [0, 0.005, 0.0101, 0.5, 1, 1])
    }

    static func checkThrottled(_ values: [Double]) {
        #expect(values.first == 0)
        #expect(values.last == 1)
        for (a, b) in zip(values, values.dropFirst()) where b != 1 && a != 0 {
            #expect(abs(b - a) >= 0.005, "step \(a) -> \(b)")
        }
    }
}

@Suite(.enabled(if: Env.hasVideoEncoder, "cần bộ mã hóa H.264"))
struct ThrottledProgressTests {
    @Test func composerAndReaderAndFinalizerThrottle() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("thr-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let mov = dir.appendingPathComponent("capture.mov")
        try await Synthetic.writeIntermediate(to: mov, seconds: 20)

        var composer: [Double] = []
        try await Mp4Composer.compose(input: mov, output: dir.appendingPathComponent("a.mp4")) { composer.append($0) }
        ProgressThrottleTests.checkThrottled(composer)

        var reader: [Double] = []
        try await PCMReader.read(url: mov, trackIndices: [0], progress: { reader.append($0) }) { _ in }
        ProgressThrottleTests.checkThrottled(reader)

        let plan = OutputPlan.make(baseName: "T", folder: dir, exportMp3: true, hasMic: false)
        var steps: [Int: [Double]] = [:]
        _ = try await Finalizer().run(input: mov, plan: plan, lenient: false) { i, f in steps[i, default: []].append(f) }
        for (_, values) in steps { ProgressThrottleTests.checkThrottled(values) }
    }
}
