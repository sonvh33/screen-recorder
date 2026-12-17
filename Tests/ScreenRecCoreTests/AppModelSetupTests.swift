import Foundation
import Testing
@testable import ScreenRecCore

@MainActor
@Suite struct AppModelSetupTests {
    @Test func firstLaunchShowsSetup() async {
        let h = makeHarness(setUp: false)
        await h.model.launch()
        #expect(h.model.phase == .setup)
        #expect(h.model.saveFolder == h.folder)
    }

    @Test func laterLaunchGoesStraightToReady() async {
        let h = makeHarness()
        await h.model.launch()
        #expect(h.model.phase == .ready)
        #expect(h.model.displays == [builtInDisplay])
        #expect(h.model.selectedDisplayID == 1)
        #expect(h.model.selectedMicID == "BuiltIn")
        #expect(h.model.diskLine == "Còn 50 GB trống · khoảng 41 giờ ở mức Tiêu chuẩn")
        #expect(h.model.showDisplayPicker == false)
    }

    @Test func finishSetupPersists() async {
        let h = makeHarness(setUp: false)
        await h.model.launch()
        h.model.finishSetup()
        #expect(h.model.phase == .ready)
        #expect(h.settings.isSetUp)
        #expect(h.settings.saveFolder == h.folder)
    }

    @Test func unwritableFolderShowsBR01Message() async {
        let h = makeHarness()
        await h.model.launch()
        h.folderWritable.value = false
        #expect(!h.model.chooseFolder(URL(fileURLWithPath: "/Volumes/Gone")))
        #expect(h.model.folderError == "Không ghi được vào thư mục này. Chọn thư mục khác.")
        #expect(h.model.saveFolder == h.folder)
    }

    @Test func screenPermissionAsksOnceThenOpensSettings() async {
        let h = makeHarness(screen: false)
        await h.model.launch()
        h.model.requestScreenPermission()
        h.model.requestScreenPermission()
        #expect(h.permissions.requestScreenCount == 1)
        #expect(h.permissions.openScreenCount == 1)
    }

    @Test func choicesArePersisted() async {
        let h = makeHarness()
        await h.model.launch()
        h.model.quality = .high
        h.model.sourceKind = .window
        h.model.showsCursor = false
        h.model.exportMp3 = false
        #expect(h.settings.quality == .high)
        #expect(h.settings.sourceKind == .window)
        #expect(h.settings.showsCursor == false)
        #expect(h.settings.exportMp3 == false)
        #expect(h.model.diskLine == "Còn 50 GB trống · khoảng 12 giờ ở mức Nét")
    }

    @Test func deniedMicLocksSwitchOff() async {
        let h = makeHarness(mic: .denied)
        await h.model.launch()
        #expect(h.model.micSwitchOn == false)
        #expect(h.model.micToggleEnabled == false)
        await h.model.setMicEnabled(true)
        #expect(h.model.micEnabled == false)
    }

    @Test func undeterminedMicAsksWhenTurnedOn() async {
        let h = makeHarness(mic: .notDetermined)
        await h.model.launch()
        await h.model.setMicEnabled(false)
        await h.model.setMicEnabled(true)
        #expect(h.model.micEnabled)
        #expect(h.model.micPermission == .granted)
    }

    // BR-04: thứ tự kiểm tra, dừng ở lỗi đầu tiên.

    @Test func missingScreenPermissionComesFirst() async {
        let h = makeHarness(screen: false, dialogAnswers: [.primary])
        await h.model.launch()
        h.model.sourceKind = .window
        await h.model.startTapped()
        #expect(h.dialogs.asked == [.noScreenPermission])
        #expect(h.permissions.openScreenCount == 1)
        #expect(h.model.windowError == nil)
        #expect(h.model.phase == .ready)
        #expect(h.sessions.value.isEmpty)
    }

    @Test func windowModeRequiresAWindow() async {
        let h = makeHarness()
        await h.model.launch()
        h.model.sourceKind = .window
        await h.model.startTapped()
        #expect(h.model.windowError == "Chọn cửa sổ cần ghi.")
        #expect(h.sessions.value.isEmpty)
        await h.model.refreshWindows()
        h.model.selectWindow(zoomWindow)
        #expect(h.model.windowError == nil)
    }

    @Test func folderCheckedBeforeDisk() async {
        let h = makeHarness(freeBytes: 1_000_000_000)
        await h.model.launch()
        h.folderWritable.value = false
        await h.model.startTapped()
        #expect(h.model.folderError == "Không ghi được vào thư mục này. Chọn thư mục khác.")
        #expect(h.dialogs.asked.isEmpty)
    }

    @Test func lowDiskCancelKeepsReady() async {
        let h = makeHarness(freeBytes: 1_600_000_000, dialogAnswers: [.primary])
        await h.model.launch()
        await h.model.startTapped()
        #expect(h.dialogs.asked == [.lowDisk(freeBytes: 1_600_000_000)])
        #expect(h.model.phase == .ready)
        #expect(h.sessions.value.isEmpty)
    }

    @Test func lowDiskContinueStartsRecording() async {
        let h = makeHarness(freeBytes: 1_600_000_000, dialogAnswers: [.secondary])
        await h.model.launch()
        await h.model.startTapped()
        #expect(h.model.phase == .recording)
    }

    @Test func happyPathStartsSessionWithChoices() async throws {
        let h = makeHarness()
        await h.model.launch()
        h.model.showsCursor = false
        await h.model.startTapped()
        #expect(h.model.phase == .recording)
        let request = try #require(h.session?.requests.first)
        #expect(request == CaptureRequest(target: .display(1), quality: .standard, showsCursor: false, micDeviceID: "BuiltIn"))
        #expect(h.model.recordingInfo == "Màn hình tích hợp · Tiêu chuẩn · mp3 bật")
        #expect(h.model.micStatusTitle == "Mic: đang thu tiếng")
        let tmp = h.folder.appendingPathComponent(".screenrec-tmp")
        #expect((try? FileManager.default.contentsOfDirectory(atPath: tmp.path).count) == 1)
    }

    @Test func micOffRecordsWithoutMic() async throws {
        let h = makeHarness()
        await h.model.launch()
        await h.model.setMicEnabled(false)
        await h.model.startTapped()
        #expect(try #require(h.session?.requests.first).micDeviceID == nil)
        #expect(h.model.micToggleEnabled == false)
    }

    @Test func vanishedWindowAtStartShowsPickWindow() async {
        let h = makeHarness()
        await h.model.launch()
        h.model.sourceKind = .window
        await h.model.refreshWindows()
        h.model.selectWindow(zoomWindow)
        h.nextStartError.value = CaptureError.sourceNotFound
        await h.model.startTapped()
        #expect(h.model.phase == .ready)
        #expect(h.model.selectedWindow == nil)
        #expect(h.model.windowError == "Chọn cửa sổ cần ghi.")
        let tmp = h.folder.appendingPathComponent(".screenrec-tmp")
        #expect(!FileManager.default.fileExists(atPath: tmp.path))
    }
}

@MainActor
@Suite struct AppModelStartGuardTests {
    @Test func secondStartDuringDialogIsIgnored() async {
        let h = makeHarness(freeBytes: 1_600_000_000)
        let dialogs = SuspendingDialogs()
        var env = h.model.env
        env.dialogs = dialogs
        let model = AppModel(env: env)
        await model.launch()
        let t1 = Task { await model.startTapped() }
        var spins = 0
        while dialogs.continuations.isEmpty, spins < 200 {
            await Task.yield()
            spins += 1
        }
        if dialogs.continuations.isEmpty {
            Issue.record("first dialog never appeared")
            return
        }
        let t2 = Task { await model.startTapped() }
        var more = 0
        while dialogs.asked.count < 2, more < 200 {
            await Task.yield()
            more += 1
        }
        #expect(dialogs.asked.count == 1)
        // Auto-answer first: a late ask() from a regressed guard returns at once
        // and the test fails on the counts below instead of hanging.
        dialogs.autoAnswer = .secondary
        while !dialogs.continuations.isEmpty { dialogs.continuations.removeFirst().resume(returning: .secondary) }
        await t1.value
        await t2.value
        #expect(dialogs.asked.count == 1)
        #expect(h.sessions.value.count == 1)
        #expect(model.phase == .recording)
    }

    @Test func genericStartFailureShowsNotice() async {
        let h = makeHarness()
        await h.model.launch()
        h.nextStartError.value = Boom()
        await h.model.startTapped()
        #expect(h.model.phase == .ready)
        #expect(h.model.notice == "Không bắt đầu ghi được. Thử lại hoặc mở lại ScreenRec.")
        let tmp = h.folder.appendingPathComponent(".screenrec-tmp")
        #expect(!FileManager.default.fileExists(atPath: tmp.path))
    }
}
