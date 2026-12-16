import Foundation
import Testing
@testable import ScreenRecCore

@MainActor
@Suite struct AppModelSessionTests {
    func recording(_ h: Harness) async {
        await h.model.launch()
        await h.model.startTapped()
        #expect(h.model.phase == .recording)
    }

    var tmpPath: (Harness) -> String { { $0.folder.appendingPathComponent(".screenrec-tmp").path } }

    @Test func pauseFreezesClockAndPausesSession() async {
        let h = makeHarness()
        await recording(h)
        h.advance(5)
        h.model.togglePause()
        #expect(h.model.phase == .paused)
        h.advance(10)
        #expect(h.model.elapsed(at: h.now.value) == 5)
        h.model.togglePause()
        #expect(h.model.phase == .recording)
        #expect(h.session?.calls == ["pause", "resume"])
    }

    @Test func micMuteOnlyWhenRecordingMic() async {
        let h = makeHarness()
        await recording(h)
        h.model.toggleMicMute()
        #expect(h.model.micMuted)
        #expect(h.model.micStatusTitle == "Mic: đã tắt tiếng")
        #expect(h.session?.calls == ["mute:true"])

        let h2 = makeHarness()
        await h2.model.launch()
        await h2.model.setMicEnabled(false)
        await h2.model.startTapped()
        h2.model.toggleMicMute()
        #expect(h2.session?.calls == [])
    }

    @Test func tooShortRecordingIsDiscarded() async {
        let h = makeHarness()
        await recording(h)
        h.advance(0.5)
        await h.model.stopAndFinalize()
        #expect(h.model.phase == .ready)
        #expect(h.model.notice == "Bản ghi quá ngắn (dưới 1 giây) nên không được lưu.")
        #expect(h.finalizer.plans.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: tmpPath(h)))
    }

    @Test func stopCreatesFilesAndShowsSaved() async throws {
        let h = makeHarness()
        await recording(h)
        h.advance(5)
        await h.model.stopAndFinalize()
        #expect(h.session?.calls.last == "stop")
        #expect(h.model.phase == .saved)
        let plan = try #require(h.finalizer.plans.first)
        #expect(plan.map(\.kind) == [.mp4, .mp3Mix, .mp3System, .mp3Mic])
        #expect(plan[0].url.lastPathComponent == "\(OutputPlan.baseName(startedAt: Date(timeIntervalSince1970: 1_797_431_405))).mp4")
        #expect(h.finalizer.lenients == [false])
        let saved = try #require(h.model.saved)
        #expect(saved.subtitle == "Dài 00:00:05 · 4 file trong \(Format.displayPath(h.folder))")
        #expect(!FileManager.default.fileExists(atPath: tmpPath(h)))
        h.model.revealSaved()
        #expect(h.opened.value == [plan[0].url])
        h.model.newRecording()
        #expect(h.model.phase == .ready)
    }

    @Test func finalizeFailureKeepsIntermediate() async {
        let h = makeHarness()
        await recording(h)
        h.finalizer.error = FinalizeError(underlying: MediaError.noVideo)
        h.advance(5)
        await h.model.stopAndFinalize()
        #expect(h.model.phase == .ready)
        #expect(h.model.notice == "Không tạo được file mp4. Bản ghi gốc vẫn được giữ, mở lại ScreenRec để thử lại.")
        #expect(FileManager.default.fileExists(atPath: tmpPath(h)))
    }

    @Test func closedWindowStopsAndSaves() async {
        let h = makeHarness()
        await h.model.launch()
        h.model.sourceKind = .window
        await h.model.refreshWindows()
        h.model.selectWindow(zoomWindow)
        await h.model.startTapped()
        h.advance(5)
        h.sources.existingWindows = []
        await h.model.checkIncidents()
        #expect(h.model.phase == .recording)
        #expect(h.model.toast == nil)
        await h.model.checkIncidents()
        #expect(h.model.toast == "Cửa sổ đang ghi đã đóng nên ScreenRec đã dừng và lưu phần đã ghi.")
        #expect(h.model.phase == .saved)
    }

    @Test func streamStopOnDisplayShowsDisplayMessage() async {
        let h = makeHarness()
        await recording(h)
        h.advance(5)
        h.session?.onStop?(.sourceGone)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(h.model.toast == "Màn hình đang ghi đã bị ngắt nên ScreenRec đã dừng và lưu phần đã ghi.")
        #expect(h.model.phase == .saved)
    }

    @Test func lowDiskWhileRecordingStops() async {
        let h = makeHarness()
        await recording(h)
        h.advance(5)
        h.disk.bytes = 400_000_000
        await h.model.checkIncidents()
        #expect(h.model.toast == "Ổ đĩa sắp đầy nên ScreenRec đã dừng ghi và lưu phần đã ghi.")
        #expect(h.model.phase == .saved)
    }

    @Test func lostMicKeepsRecordingSilently() async {
        let h = makeHarness()
        await recording(h)
        h.mics.items = []
        h.model.micsChanged()
        #expect(h.model.phase == .recording)
        #expect(h.model.micLost)
        #expect(h.model.micToggleEnabled == false)
        #expect(h.session?.calls == ["mute:true"])
        #expect(h.model.toast == "Micro vừa bị ngắt. Video vẫn đang ghi, tiếng mic từ lúc này sẽ im lặng.")
    }

    func leaveUnfinished(_ h: Harness, exportMp3: Bool) throws {
        let info = SessionInfo(startedAt: Date(timeIntervalSince1970: 1_797_412_320), sourceName: "Màn hình tích hợp",
                               quality: .standard, hasMic: true, exportMp3: true, baseName: "ScreenRec 2026-12-16 09-12-00")
        let p = try RecoveryStore(saveFolder: h.folder).create(info)
        try Data([1]).write(to: p.movieURL)
        h.model.exportMp3 = exportMp3
    }

    @Test func recoveryRestoresWithCurrentMp3Choice() async throws {
        let h = makeHarness(dialogAnswers: [.primary])
        try leaveUnfinished(h, exportMp3: false)
        await h.model.launch()
        let date = Format.recoveryDate(Date(timeIntervalSince1970: 1_797_412_320))
        #expect(h.dialogs.asked == [.recovery(date: date, duration: "00:02:05")])
        #expect(h.finalizer.lenients == [true])
        #expect(h.finalizer.plans.first?.map(\.kind) == [.mp4])
        #expect(h.model.phase == .saved)
        #expect(!FileManager.default.fileExists(atPath: tmpPath(h)))
    }

    @Test func recoveryDeleteAsksTwice() async throws {
        let h = makeHarness(dialogAnswers: [.secondary, .secondary])
        try leaveUnfinished(h, exportMp3: true)
        await h.model.launch()
        #expect(h.dialogs.asked.count == 2)
        #expect(h.dialogs.asked.last == .confirmDeleteRecovery)
        #expect(h.finalizer.plans.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: tmpPath(h)))
    }

    @Test func recoveryDeleteCancelledKeepsFiles() async throws {
        let h = makeHarness(dialogAnswers: [.secondary, .primary])
        try leaveUnfinished(h, exportMp3: true)
        await h.model.launch()
        #expect(FileManager.default.fileExists(atPath: tmpPath(h)))
        #expect(h.model.phase == .ready)
    }

    @Test func quitWhileRecording() async {
        let h = makeHarness(dialogAnswers: [.primary, .secondary])
        await recording(h)
        h.advance(5)
        #expect(await h.model.confirmQuit() == false)
        #expect(h.model.phase == .recording)
        #expect(await h.model.confirmQuit() == true)
        #expect(h.model.phase == .saved)
        #expect(h.dialogs.asked == [.quitWhileRecording, .quitWhileRecording])
    }

    @Test func quitWhenIdleNeedsNoDialog() async {
        let h = makeHarness()
        await h.model.launch()
        #expect(await h.model.confirmQuit())
        #expect(h.dialogs.asked.isEmpty)
    }
}
