import Testing
@testable import ScreenRecCore

@Test func bundleIDIsStable() {
    #expect(ScreenRecCore.bundleID == "io.github.sonvh33.screenrec")
}
