import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct RecoveryStoreTests {
    let folder: URL
    let store: RecoveryStore
    let info = SessionInfo(startedAt: Date(timeIntervalSince1970: 1_797_412_320), sourceName: "Màn hình tích hợp",
                           quality: .standard, hasMic: true, exportMp3: true, baseName: "ScreenRec 2026-12-16 09-12-00")

    init() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("rec-\(UUID().uuidString)", isDirectory: true)
        store = RecoveryStore(saveFolder: folder)
    }

    @Test func createWritesSessionJSONInHiddenFolder() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let p = try store.create(info)
        #expect(p.directory.deletingLastPathComponent().lastPathComponent == ".screenrec-tmp")
        #expect(p.movieURL.lastPathComponent == "capture.mov")
        let data = try Data(contentsOf: p.directory.appendingPathComponent("session.json"))
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        #expect(try dec.decode(SessionInfo.self, from: data) == info)
    }

    @Test func scanFindsOnlySessionsWithMovie() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let withMovie = try store.create(info)
        try Data([0, 1, 2]).write(to: withMovie.movieURL)
        var later = info
        later.startedAt = info.startedAt.addingTimeInterval(60)
        let empty = try store.create(later)

        let found = store.scanUnfinished()
        #expect(found == [withMovie])
        #expect(FileManager.default.fileExists(atPath: empty.directory.path))
    }

    @Test func scanKeepsExactStartTime() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        var exact = info
        exact.startedAt = Date(timeIntervalSince1970: 1_797_412_320.123456)
        let p = try store.create(exact)
        try Data([0, 1, 2]).write(to: p.movieURL)
        let found = store.scanUnfinished()
        #expect(found == [p])
        #expect(found.first?.info == exact)
    }

    @Test func removeDeletesRootWhenEmpty() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let p = try store.create(info)
        try store.remove(p)
        #expect(!FileManager.default.fileExists(atPath: store.root.path))
        #expect(FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func probeReturnsNilForGarbage() async throws {
        let url = Synthetic.tempURL("mov")
        try Data([0, 1, 2]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(await MediaProbe.duration(of: url) == nil)
    }
}
