import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct CatalogTests {
    let zoom = WindowItem(id: 1, appName: "Zoom", title: "Phỏng vấn ứng viên", bundleID: "us.zoom.xos")
    let chrome = WindowItem(id: 2, appName: "Google Chrome", title: "Họp sprint review", bundleID: "com.google.Chrome")

    @Test func windowLabel() {
        #expect(zoom.label == "Zoom · Phỏng vấn ứng viên")
    }

    @Test func eligibleWindows() {
        #expect(WindowFilter.eligible(title: "Doc", layer: 0, bundleID: "a", ownBundleID: "me"))
        #expect(!WindowFilter.eligible(title: "", layer: 0, bundleID: "a", ownBundleID: "me"))
        #expect(!WindowFilter.eligible(title: "  ", layer: 0, bundleID: "a", ownBundleID: "me"))
        #expect(!WindowFilter.eligible(title: nil, layer: 0, bundleID: "a", ownBundleID: "me"))
        #expect(!WindowFilter.eligible(title: "Menu", layer: 25, bundleID: "a", ownBundleID: "me"))
        #expect(!WindowFilter.eligible(title: "ScreenRec", layer: 0, bundleID: "me", ownBundleID: "me"))
    }

    @Test func filterIgnoresCaseAndDiacritics() {
        #expect(WindowFilter.matches(zoom, query: ""))
        #expect(WindowFilter.matches(zoom, query: "zoom"))
        #expect(WindowFilter.matches(zoom, query: "phong van"))
        #expect(WindowFilter.matches(chrome, query: "SPRINT"))
        #expect(!WindowFilter.matches(chrome, query: "zoom"))
    }

    @Test func filterFoldsDStroke() {
        let login = WindowItem(id: 3, appName: "Safari", title: "Đăng nhập", bundleID: nil)
        #expect(WindowFilter.matches(login, query: "dang"))
        #expect(WindowFilter.matches(login, query: "Đăng"))
        #expect(WindowFilter.matches(login, query: "DANG NHAP"))
    }

    @Test func displaySelectionFallsBackToMain() {
        let main = DisplayItem(id: 1, name: "Màn hình tích hợp", pixelWidth: 3024, pixelHeight: 1964, isMain: true)
        let ext = DisplayItem(id: 7, name: "DELL U2723QE", pixelWidth: 3840, pixelHeight: 2160, isMain: false)
        #expect(main.label == "Màn hình tích hợp · 3024 × 1964")
        #expect(DisplaySelection.resolve(selected: 7, available: [main, ext]) == ext)
        #expect(DisplaySelection.resolve(selected: 9, available: [ext, main]) == main)
        #expect(DisplaySelection.resolve(selected: nil, available: [ext]) == ext)
        #expect(DisplaySelection.resolve(selected: nil, available: []) == nil)
    }

    @Test func micSelectionFallsBackToDefault() {
        let builtIn = MicItem(id: "BuiltIn", name: "MacBook Pro Microphone", isDefault: true)
        let airpods = MicItem(id: "AirPods", name: "AirPods Pro", isDefault: false)
        #expect(builtIn.label == "MacBook Pro Microphone (mặc định)")
        #expect(airpods.label == "AirPods Pro")
        #expect(MicSelection.resolve(selected: "AirPods", available: [builtIn, airpods]) == airpods)
        #expect(MicSelection.resolve(selected: "Gone", available: [airpods, builtIn]) == builtIn)
        #expect(MicSelection.resolve(selected: nil, available: [airpods]) == airpods)
    }
}
