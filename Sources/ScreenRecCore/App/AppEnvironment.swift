import AppKit
import Foundation

/// Mọi phụ thuộc của AppModel, thay được bằng bản giả trong test.
@MainActor
public struct AppEnvironment {
    public var settings: Settings
    public var permissions: PermissionsProviding
    public var sources: SourceCatalogProviding
    public var mics: MicCatalogProviding
    public var disk: DiskSpaceProviding
    public var dialogs: DialogPresenting
    public var finalizer: Finalizing
    public var makeSession: (URL) -> RecordingSessionProtocol
    public var probeDuration: (URL) async -> Double?
    public var folderCheck: (URL) -> Bool
    public var now: () -> Date
    public var openURL: (URL) -> Void
    public var reveal: ([URL]) -> Void
    public var activity: ActivityProviding
    /// Kích thước hiện tại của một file (capture.mov), nil nếu không đọc được.
    public var fileSize: (URL) -> Int64?

    public init(settings: Settings, permissions: PermissionsProviding, sources: SourceCatalogProviding,
                mics: MicCatalogProviding, disk: DiskSpaceProviding, dialogs: DialogPresenting, finalizer: Finalizing,
                makeSession: @escaping (URL) -> RecordingSessionProtocol, probeDuration: @escaping (URL) async -> Double?,
                folderCheck: @escaping (URL) -> Bool, now: @escaping () -> Date,
                openURL: @escaping (URL) -> Void, reveal: @escaping ([URL]) -> Void,
                activity: ActivityProviding = SystemActivity(),
                fileSize: @escaping (URL) -> Int64? = AppEnvironment.systemFileSize) {
        self.settings = settings
        self.permissions = permissions
        self.sources = sources
        self.mics = mics
        self.disk = disk
        self.dialogs = dialogs
        self.finalizer = finalizer
        self.makeSession = makeSession
        self.probeDuration = probeDuration
        self.folderCheck = folderCheck
        self.now = now
        self.openURL = openURL
        self.reveal = reveal
        self.activity = activity
        self.fileSize = fileSize
    }

    public nonisolated static func systemFileSize(_ url: URL) -> Int64? {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
    }

    public static func live(dialogs: DialogPresenting) -> AppEnvironment {
        AppEnvironment(
            settings: Settings(defaults: .standard),
            permissions: SystemPermissions(),
            sources: SystemSourceCatalog(),
            mics: SystemMicCatalog(),
            disk: SystemDiskSpace(),
            dialogs: dialogs,
            finalizer: Finalizer(),
            makeSession: { RecordingSession(engine: ScreenCaptureEngine(), movieURL: $0) },
            probeDuration: { await MediaProbe.duration(of: $0) },
            folderCheck: FolderCheck.ensureWritable,
            now: Date.init,
            openURL: { _ = NSWorkspace.shared.open($0) },
            reveal: { NSWorkspace.shared.activateFileViewerSelecting($0) }
        )
    }
}
