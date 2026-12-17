import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct SettingsTests {
    let defaults: UserDefaults
    let settings: Settings

    init() {
        defaults = UserDefaults(suiteName: "screenrec-test-\(UUID().uuidString)")!
        settings = Settings(defaults: defaults)
    }

    @Test func defaultsMatchUIDescription() {
        #expect(settings.isSetUp == false)
        #expect(settings.saveFolder.path == NSHomeDirectory() + "/Movies/ScreenRec")
        #expect(settings.sourceKind == .display)
        #expect(settings.quality == .standard)
        #expect(settings.showsCursor == true)
        #expect(settings.micEnabled == true)
        #expect(settings.exportMp3 == true)
        #expect(settings.micDeviceID == nil)
        #expect(settings.displayID == nil)
        #expect(settings.screenPermissionRequested == false)
    }

    @Test func valuesRoundTrip() {
        settings.isSetUp = true
        settings.saveFolder = URL(fileURLWithPath: "/tmp/rec", isDirectory: true)
        settings.sourceKind = .window
        settings.quality = .high
        settings.showsCursor = false
        settings.micEnabled = false
        settings.exportMp3 = false
        settings.micDeviceID = "BuiltInMicrophoneDevice"
        settings.displayID = 2

        let reread = Settings(defaults: defaults)
        #expect(reread.isSetUp)
        #expect(reread.saveFolder.path == "/tmp/rec")
        #expect(reread.sourceKind == .window)
        #expect(reread.quality == .high)
        #expect(reread.showsCursor == false)
        #expect(reread.micEnabled == false)
        #expect(reread.exportMp3 == false)
        #expect(reread.micDeviceID == "BuiltInMicrophoneDevice")
        #expect(reread.displayID == 2)

        reread.micDeviceID = nil
        reread.displayID = nil
        #expect(Settings(defaults: defaults).micDeviceID == nil)
        #expect(Settings(defaults: defaults).displayID == nil)
    }

    @Test func installerWrittenFolderWithTildeIsExpanded() {
        defaults.set("~/Desktop/Hop", forKey: "saveFolder")
        #expect(settings.saveFolder.path == NSHomeDirectory() + "/Desktop/Hop")
    }
}
