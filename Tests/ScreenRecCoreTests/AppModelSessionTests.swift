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
        #expect(h2.model.micStatusTitle == "Mic: không ghi lần này")
    }

    @Test func tooShortRecordingIsDiscarded() async {
        let h = makeHarness()
        await recording(h)
        h.advance(0.5)
        await h.model.stopAndFinalize()
        // M6: dưới 1 giây thì bỏ luôn (dừng engine, hủy writer), không tốn công finish file trung gian.
        #expect(h.session?.calls == ["discard"])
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
        await until { h.model.phase == .saved }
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
        #expect(h.model.micStatusTitle == "Mic: đã ngắt")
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
        // Lần trước app bị tắt giữa lúc tạo file: còn file tạm ẩn, phải được dọn.
        let stale = h.folder.appendingPathComponent(".ScreenRec 2026-12-16 09-12-00 - tieng-mic.partial.mp3")
        try Data([1]).write(to: stale)
        await h.model.launch()
        #expect(!FileManager.default.fileExists(atPath: stale.path))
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

    func until(_ cond: @MainActor () -> Bool) async {
        for _ in 0..<500 where !cond() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func quitWaitsForFinalizeInProgress() async {
        let h = makeHarness(dialogAnswers: [.secondary])
        await recording(h)
        h.advance(5)
        h.dialogs.suspend = true
        h.finalizer.hold = true
        let quit = Task { @MainActor in await h.model.confirmQuit() }
        await until { h.dialogs.waiting != nil }
        let stopper = Task { @MainActor in await h.model.stopAndFinalize() }
        await until { h.finalizer.waiting != nil }
        #expect(h.model.phase == .finalizing)
        h.dialogs.waiting?.resume()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(h.model.phase == .finalizing)
        h.finalizer.waiting?.resume()
        #expect(await quit.value == true)
        #expect(h.model.phase == .saved)
        await stopper.value
    }

    @Test func recoveryDialogDoesNotRaceNewRecording() async throws {
        let h = makeHarness(dialogAnswers: [.primary])
        try leaveUnfinished(h, exportMp3: true)
        h.dialogs.suspend = true
        let launch = Task { @MainActor in await h.model.launch() }
        await until { h.dialogs.waiting != nil }
        h.dialogs.suspend = false
        await h.model.startTapped()
        #expect(h.model.phase == .recording)
        h.dialogs.waiting?.resume()
        await launch.value
        #expect(h.finalizer.plans.isEmpty)
        #expect(h.model.phase == .recording)
    }

    @Test func monitorTriggeredStopRunsUncancelled() async {
        let h = makeHarness()
        await recording(h)
        h.advance(5)
        h.model.monitorInterval = .milliseconds(10)
        h.model.diskCheckEvery = 1
        h.model.startMonitors()
        h.disk.bytes = 400_000_000
        await until { h.model.phase == .saved }
        #expect(h.model.phase == .saved)
        #expect(h.finalizer.cancelledRuns == [false])
    }

    @Test func windowHitResetsMissCounter() async {
        let h = makeHarness()
        await h.model.launch()
        h.model.sourceKind = .window
        await h.model.refreshWindows()
        h.model.selectWindow(zoomWindow)
        await h.model.startTapped()
        h.advance(5)
        h.sources.existingWindows = []
        await h.model.checkIncidents()
        h.sources.existingWindows = [zoomWindow.id]
        await h.model.checkIncidents()
        h.sources.existingWindows = []
        await h.model.checkIncidents()
        #expect(h.model.phase == .recording)
    }

    @Test func doubleStopIsNoOp() async {
        let h = makeHarness()
        await recording(h)
        h.advance(5)
        await h.model.stopAndFinalize()
        await h.model.stopAndFinalize()
        #expect(h.finalizer.plans.count == 1)
        #expect(h.session?.calls.filter { $0 == "stop" }.count == 1)
    }
}

/// I2: ổ đĩa phải còn đủ chỗ để tạo file sau khi dừng.
@MainActor
@Suite struct AppModelDiskTests {
    func recording(_ h: Harness) async {
        await h.model.launch()
        await h.model.startTapped()
        #expect(h.model.phase == .recording)
    }

    @Test func stopThresholdFollowsIntermediateSize() async {
        let h = makeHarness()
        await recording(h)
        h.advance(60)
        h.intermediateBytes.value = 1_000_000_000
        h.disk.realBytes = 1_700_000_000
        await h.model.checkDisk()
        #expect(h.model.phase == .recording)
        h.disk.realBytes = 1_500_000_000
        await h.model.checkDisk()
        #expect(h.model.toast == "Ổ đĩa sắp đầy nên ScreenRec đã dừng ghi và lưu phần đã ghi.")
        #expect(h.model.phase == .saved)
    }

    @Test func stopUsesRealFreeSpace() async {
        let h = makeHarness()
        await recording(h)
        h.advance(60)
        h.disk.bytes = 50_000_000_000
        h.disk.realBytes = 400_000_000
        await h.model.checkDisk()
        #expect(h.model.phase == .saved)
    }

    @Test func finalizeIsSkippedWhenSpaceIsShort() async {
        let h = makeHarness()
        await recording(h)
        h.advance(3_600)
        h.intermediateBytes.value = 2_000_000_000
        h.disk.realBytes = 2_500_000_000  // cần 2,2 GB + 3 × 86,4 MB + 100 MB = 2,5592 GB
        await h.model.stopAndFinalize()
        #expect(h.finalizer.plans.isEmpty)
        #expect(h.model.phase == .ready)
        #expect(h.model.notice == "Ổ đĩa không đủ chỗ để tạo file. Bản ghi gốc vẫn được giữ, giải phóng dung lượng rồi mở lại ScreenRec để thử lại.")
        #expect(FileManager.default.fileExists(atPath: h.folder.appendingPathComponent(".screenrec-tmp").path))
        #expect(!h.activity.active)
    }

    @Test func finalizeRunsWhenSpaceIsEnough() async {
        let h = makeHarness()
        await recording(h)
        h.advance(3_600)
        h.intermediateBytes.value = 2_000_000_000
        h.disk.realBytes = 2_560_000_000
        await h.model.stopAndFinalize()
        #expect(h.finalizer.plans.count == 1)
        #expect(h.model.phase == .saved)
    }
}

/// I5: lỗi thoáng qua khi liệt kê màn hình không được làm mất danh sách hay dừng bản ghi.
@MainActor
@Suite struct AppModelDisplayTests {
    func recording(_ h: Harness) async {
        await h.model.launch()
        h.model.displayRecheckDelay = .milliseconds(10)
        await h.model.startTapped()
        #expect(h.model.phase == .recording)
        h.advance(5)
    }

    @Test func refreshKeepsDisplaysWhenCatalogThrows() async {
        let h = makeHarness()
        await h.model.launch()
        #expect(h.model.displays == [builtInDisplay])
        h.sources.displayFailures = 1
        await h.model.refreshSources()
        #expect(h.model.displays == [builtInDisplay])
        #expect(h.model.selectedDisplayID == 1)
    }

    @Test func singleOmissionDoesNotStop() async {
        let h = makeHarness()
        await recording(h)
        h.sources.displayOmissions = 1
        await h.model.screensChanged()
        #expect(h.model.phase == .recording)
        #expect(h.model.toast == nil)
    }

    @Test func catalogErrorDoesNotStop() async {
        let h = makeHarness()
        await recording(h)
        h.sources.displayFailures = 1
        await h.model.screensChanged()
        #expect(h.model.phase == .recording)
        #expect(h.model.displays == [builtInDisplay])
    }

    @Test func errorOnRecheckDoesNotStop() async {
        let h = makeHarness()
        await recording(h)
        h.sources.displayList = []
        // Lần đầu thấy mất, lần kiểm tra lại thì lỗi: chưa đủ để kết luận.
        h.sources.failingDisplayCalls = [h.sources.displayCalls + 2]
        await h.model.screensChanged()
        #expect(h.sources.displayCalls >= 2)
        #expect(h.model.phase == .recording)
    }

    @Test func displayGoneTwiceStopsAndSaves() async {
        let h = makeHarness()
        await recording(h)
        h.sources.displayList = []
        await h.model.screensChanged()
        #expect(h.model.toast == "Màn hình đang ghi đã bị ngắt nên ScreenRec đã dừng và lưu phần đã ghi.")
        #expect(h.model.phase == .saved)
    }
}

/// M2: câu báo khi stream hoặc writer tự dừng.
@MainActor
@Suite struct AppModelStopReasonTests {
    func until(_ cond: @MainActor () -> Bool) async {
        for _ in 0..<500 where !cond() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    func recording(_ h: Harness) async {
        await h.model.launch()
        await h.model.startTapped()
        #expect(h.model.phase == .recording)
        h.advance(5)
    }

    @Test func failureWithLowDiskSaysDiskFull() async {
        let h = makeHarness()
        await recording(h)
        h.disk.realBytes = 1_900_000_000
        h.session?.onStop?(.failed("writer"))
        await until { h.model.phase == .saved }
        #expect(h.model.toast == "Ổ đĩa sắp đầy nên ScreenRec đã dừng ghi và lưu phần đã ghi.")
    }

    @Test func genericFailureSaysInterrupted() async {
        let h = makeHarness()
        await recording(h)
        h.session?.onStop?(.failed("engine"))
        await until { h.model.phase == .saved }
        #expect(h.model.toast == "Ghi bị gián đoạn nên ScreenRec đã dừng và lưu phần đã ghi.")
    }

    @Test func failureAfterWindowClosedSaysWindowClosed() async {
        let h = makeHarness()
        await h.model.launch()
        h.model.sourceKind = .window
        await h.model.refreshWindows()
        h.model.selectWindow(zoomWindow)
        await h.model.startTapped()
        h.advance(5)
        h.sources.existingWindows = []
        h.session?.onStop?(.failed("window gone"))
        await until { h.model.phase == .saved }
        #expect(h.model.toast == "Cửa sổ đang ghi đã đóng nên ScreenRec đã dừng và lưu phần đã ghi.")
    }
}
