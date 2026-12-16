import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct OutputPlanTests {
    let folder = URL(fileURLWithPath: "/tmp/out", isDirectory: true)

    @Test func baseNameUsesStartTime() {
        let utc = TimeZone(identifier: "UTC")!
        let date = Date(timeIntervalSince1970: 1_797_431_405) // 2026-12-16 14:30:05 UTC
        #expect(OutputPlan.baseName(startedAt: date, timeZone: utc) == "ScreenRec 2026-12-16 14-30-05")
    }

    @Test func fullPlanWithMic() {
        let files = OutputPlan.make(baseName: "ScreenRec 2026-12-16 14-30-05", folder: folder, exportMp3: true, hasMic: true) { _ in false }
        #expect(files.map(\.url.lastPathComponent) == [
            "ScreenRec 2026-12-16 14-30-05.mp4",
            "ScreenRec 2026-12-16 14-30-05 - tieng-tron.mp3",
            "ScreenRec 2026-12-16 14-30-05 - tieng-he-thong.mp3",
            "ScreenRec 2026-12-16 14-30-05 - tieng-mic.mp3",
        ])
        #expect(files.allSatisfy { $0.url.deletingLastPathComponent().path == "/tmp/out" })
    }

    @Test func withoutMicOnlySystemMp3() {
        let kinds = OutputPlan.kinds(exportMp3: true, hasMic: false)
        #expect(kinds == [.mp4, .mp3System])
    }

    @Test func mp3OffOnlyMp4() {
        #expect(OutputPlan.kinds(exportMp3: false, hasMic: true) == [.mp4])
    }

    @Test func collisionAddsNumberToWholeGroup() {
        let taken: Set<String> = ["/tmp/out/A.mp4", "/tmp/out/A (2) - tieng-he-thong.mp3"]
        let files = OutputPlan.make(baseName: "A", folder: folder, exportMp3: true, hasMic: false) { taken.contains($0.path) }
        #expect(files.map(\.url.lastPathComponent) == ["A (3).mp4", "A (3) - tieng-he-thong.mp3"])
    }

    @Test func trackMapping() {
        #expect(OutputKind.mp4.audioTracks == nil)
        #expect(OutputKind.mp3Mix.audioTracks == [0, 1])
        #expect(OutputKind.mp3System.audioTracks == [0])
        #expect(OutputKind.mp3Mic.audioTracks == [1])
    }

    @Test func titles() {
        #expect(OutputKind.mp4.stepTitle == "Video mp4 kèm tiếng trộn")
        #expect(OutputKind.mp3Mix.stepTitle == "tieng-tron.mp3")
        #expect(OutputKind.mp4.progressTitle == "Tạo video mp4")
        #expect(OutputKind.mp3Mic.progressTitle == "Tạo tieng-mic.mp3")
    }
}
