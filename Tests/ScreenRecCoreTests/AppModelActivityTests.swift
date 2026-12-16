import Foundation
import Testing
@testable import ScreenRecCore

/// I1: giữ app thức (không App Nap, máy không tự ngủ) từ lúc bắt đầu ghi tới khi tạo file xong.
@MainActor
@Suite struct AppModelActivityTests {
    func until(_ cond: @MainActor () -> Bool) async {
        for _ in 0..<500 where !cond() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func heldWhileRecordingAndFinalizingThenReleasedOnSave() async {
        let h = makeHarness()
        await h.model.launch()
        #expect(h.activity.begins == 0)
        h.finalizer.hold = true
        await h.model.startTapped()
        #expect(h.model.phase == .recording)
        #expect(h.activity.begins == 1 && h.activity.active)
        #expect(h.activity.reasons == ["ScreenRec đang ghi"])
        h.advance(5)
        let stop = Task { @MainActor in await h.model.stopAndFinalize() }
        await until { h.finalizer.waiting != nil }
        #expect(h.model.phase == .finalizing)
        #expect(h.activity.active)
        h.finalizer.waiting?.resume()
        await stop.value
        #expect(h.model.phase == .saved)
        #expect(h.activity.begins == 1 && h.activity.ends == 1)
    }

    @Test func releasedWhenTooShort() async {
        let h = makeHarness()
        await h.model.launch()
        await h.model.startTapped()
        h.advance(0.5)
        await h.model.stopAndFinalize()
        #expect(h.model.phase == .ready)
        #expect(h.activity.begins == 1 && h.activity.ends == 1)
    }

    @Test func releasedWhenFinalizeFails() async {
        let h = makeHarness()
        await h.model.launch()
        await h.model.startTapped()
        h.finalizer.error = FinalizeError(underlying: MediaError.noVideo)
        h.advance(5)
        await h.model.stopAndFinalize()
        #expect(h.model.phase == .ready)
        #expect(h.activity.begins == 1 && h.activity.ends == 1)
    }

    @Test func releasedWhenStartFails() async {
        let h = makeHarness()
        await h.model.launch()
        h.nextStartError.value = Boom()
        await h.model.startTapped()
        #expect(h.model.phase == .ready)
        #expect(h.activity.begins == 1 && h.activity.ends == 1)
    }

    @Test func releasedWhenSessionStopFails() async {
        let h = makeHarness()
        await h.model.launch()
        await h.model.startTapped()
        h.session?.stopError = Boom()
        h.advance(5)
        await h.model.stopAndFinalize()
        #expect(h.model.phase == .ready)
        #expect(h.activity.begins == 1 && h.activity.ends == 1)
    }

    @Test func recoveryFinalizeAlsoHoldsAndReleases() async throws {
        let h = makeHarness(dialogAnswers: [.primary])
        let info = SessionInfo(startedAt: Date(timeIntervalSince1970: 1_797_412_320), sourceName: "Màn hình tích hợp",
                               quality: .standard, hasMic: true, exportMp3: true, baseName: "ScreenRec 2026-12-16 09-12-00")
        let p = try RecoveryStore(saveFolder: h.folder).create(info)
        try Data([1]).write(to: p.movieURL)
        await h.model.launch()
        #expect(h.model.phase == .saved)
        #expect(h.activity.begins == 1 && h.activity.ends == 1)
    }
}
