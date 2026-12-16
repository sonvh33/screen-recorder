import AVFoundation
import Foundation
import Testing
@testable import ScreenRecCore

@Suite(.enabled(if: Env.hasVideoEncoder, "cần bộ mã hóa H.264"))
struct FinalizerTests {
    func makeFolder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fin-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func createsAllFilesWithMatchingDurations() async throws {
        let dir = try makeFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let mov = dir.appendingPathComponent("capture.mov")
        try await Synthetic.writeIntermediate(to: mov, seconds: 3)
        let plan = OutputPlan.make(baseName: "ScreenRec test", folder: dir, exportMp3: true, hasMic: true)

        var events: [(Int, Double)] = []
        let saved = try await Finalizer().run(input: mov, plan: plan, lenient: false) { i, f in events.append((i, f)) }
        #expect(saved.map(\.kind) == [.mp4, .mp3Mix, .mp3System, .mp3Mic])
        // mp4 xong trước, rồi ba mp3 chạy song song nên có thể xong theo thứ tự bất kỳ (I8).
        let done = events.filter { $0.1 == 1 }.map(\.0)
        #expect(done.first == 0)
        #expect(Set(done) == [0, 1, 2, 3] && done.count == 4)
        let mp4Done = try #require(events.firstIndex { $0.0 == 0 && $0.1 == 1 })
        #expect(events[..<mp4Done].allSatisfy { $0.0 == 0 })
        #expect(saved.allSatisfy { $0.bytes > 0 })
        for file in saved where file.kind != .mp4 {
            let audio = try AVAudioFile(forReading: file.url)
            #expect(audio.fileFormat.sampleRate == 48_000)
            #expect(audio.fileFormat.channelCount == 2)
            #expect(abs(Double(audio.length) / audio.processingFormat.sampleRate - 3.0) < 0.06)
        }
        let micOnly = try await Synthetic.readLeft(saved[3].url)[24_000..<72_000]
        #expect(Synthetic.power(micOnly, freq: 880) > 100 * Synthetic.power(micOnly, freq: 440))
    }

    /// M8: mỗi file được ghi dưới tên tạm ẩn trong cùng thư mục rồi mới đổi sang tên thật khi xong.
    @Test func outputsAppearUnderFinalNameOnlyWhenComplete() async throws {
        let dir = try makeFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let mov = dir.appendingPathComponent("capture.mov")
        try await Synthetic.writeIntermediate(to: mov, seconds: 2)
        let plan = OutputPlan.make(baseName: "ScreenRec P", folder: dir, exportMp3: true, hasMic: true)
        var earlyFinal: [String] = []
        var sawPartial = false
        _ = try await Finalizer().run(input: mov, plan: plan, lenient: false) { i, f in
            if f > 0 && f < 1 && FileManager.default.fileExists(atPath: plan[i].url.path) { earlyFinal.append(plan[i].url.lastPathComponent) }
            let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
            if names.contains(where: { $0.hasPrefix(".ScreenRec P") && $0.contains(".partial.") }) { sawPartial = true }
        }
        #expect(earlyFinal.isEmpty)
        #expect(sawPartial)
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(!names.contains { $0.contains(".partial") })
        for f in plan { #expect(FileManager.default.fileExists(atPath: f.url.path)) }
    }

    @Test func partialNameIsHiddenInSameFolder() {
        let url = URL(fileURLWithPath: "/tmp/rec/ScreenRec 2026-12-16 09-12-00 - tieng-mic.mp3")
        #expect(Finalizer.partialURL(for: url).path == "/tmp/rec/.ScreenRec 2026-12-16 09-12-00 - tieng-mic.partial.mp3")
    }

    @Test func withoutMicOnlyMp4AndSystemMp3() async throws {
        let dir = try makeFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let mov = dir.appendingPathComponent("capture.mov")
        try await Synthetic.writeIntermediate(to: mov, seconds: 1, hasMic: false)
        let plan = OutputPlan.make(baseName: "A", folder: dir, exportMp3: true, hasMic: false)
        let saved = try await Finalizer().run(input: mov, plan: plan, lenient: false) { _, _ in }
        #expect(saved.map(\.url.lastPathComponent) == ["A.mp4", "A - tieng-he-thong.mp3"])
    }

    @Test func failureRemovesPartialOutputs() async throws {
        let dir = try makeFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let garbage = dir.appendingPathComponent("capture.mov")
        try Data([0, 1, 2, 3]).write(to: garbage)
        let plan = OutputPlan.make(baseName: "B", folder: dir, exportMp3: true, hasMic: true)
        await #expect(throws: FinalizeError.self) {
            _ = try await Finalizer().run(input: garbage, plan: plan, lenient: false) { _, _ in }
        }
        for f in plan { #expect(!FileManager.default.fileExists(atPath: f.url.path)) }
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(!names.contains { $0.contains(".partial") })
    }

    @Test func recoversTruncatedIntermediate() async throws {
        let dir = try makeFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let mov = dir.appendingPathComponent("capture.mov")
        let crashed = dir.appendingPathComponent("crashed.mov")
        try await Synthetic.writeIntermediate(to: mov, seconds: 6, snapshot: (at: 4, url: crashed))

        let duration = try #require(await MediaProbe.duration(of: crashed))
        #expect(duration >= 2)
        let plan = OutputPlan.make(baseName: "C", folder: dir, exportMp3: true, hasMic: true)
        let saved = try await Finalizer().run(input: crashed, plan: plan, lenient: true) { _, _ in }
        #expect(saved.count == 4)
        let mp4Duration = try await AVURLAsset(url: saved[0].url).load(.duration).seconds
        #expect(mp4Duration >= 2)
    }
}
