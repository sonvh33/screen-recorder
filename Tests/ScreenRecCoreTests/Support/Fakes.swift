import Foundation
@testable import ScreenRecCore

@MainActor final class FakePermissions: PermissionsProviding {
    var screenGranted: Bool
    var micPermission: MicPermission
    var micAnswer = true
    var requestScreenCount = 0
    var openScreenCount = 0
    var openMicCount = 0

    init(screen: Bool, mic: MicPermission) {
        screenGranted = screen
        micPermission = mic
    }

    func requestScreen() -> Bool { requestScreenCount += 1; return screenGranted }
    func requestMic() async -> Bool { micPermission = micAnswer ? .granted : .denied; return micAnswer }
    func openScreenSettings() { openScreenCount += 1 }
    func openMicSettings() { openMicCount += 1 }
}

@MainActor final class FakeSources: SourceCatalogProviding {
    var displayList: [DisplayItem]
    var windowList: [WindowItem]
    var existingWindows: Set<UInt32>

    init(displays: [DisplayItem], windows: [WindowItem]) {
        displayList = displays
        windowList = windows
        existingWindows = Set(windows.map(\.id))
    }

    /// Số lần gọi displays() tới sẽ ném lỗi / trả danh sách rỗng (lỗi thoáng qua của ScreenCaptureKit).
    var displayFailures = 0
    var displayOmissions = 0
    var displayCalls = 0
    /// Số thứ tự (tính từ 1) của những lần gọi displays() sẽ ném lỗi.
    var failingDisplayCalls: Set<Int> = []

    func displays() async throws -> [DisplayItem] {
        displayCalls += 1
        if failingDisplayCalls.contains(displayCalls) { throw Boom() }
        if displayFailures > 0 {
            displayFailures -= 1
            throw Boom()
        }
        if displayOmissions > 0 {
            displayOmissions -= 1
            return []
        }
        return displayList
    }
    func windows() async throws -> [WindowItem] { windowList }
    func windowExists(_ id: UInt32) async -> Bool { existingWindows.contains(id) }
}

@MainActor final class FakeMics: MicCatalogProviding {
    var items: [MicItem]
    var onChange: (() -> Void)?
    init(_ items: [MicItem]) { self.items = items }
    func microphones() -> [MicItem] { items }
}

final class FakeDisk: DiskSpaceProviding {
    var bytes: Int64?
    /// Dung lượng trống thật (không tính phần macOS có thể dọn). nil là bằng `bytes`.
    var realBytes: Int64?
    init(_ bytes: Int64?) { self.bytes = bytes }
    func freeBytes(at url: URL) -> Int64? { bytes }
    func realFreeBytes(at url: URL) -> Int64? { realBytes ?? bytes }
}

@MainActor final class FakeDialogs: DialogPresenting {
    var answers: [DialogChoice]
    var asked: [DialogKind] = []
    var suspend = false
    var waiting: CheckedContinuation<Void, Never>?
    init(_ answers: [DialogChoice] = []) { self.answers = answers }
    func ask(_ kind: DialogKind) async -> DialogChoice {
        asked.append(kind)
        if suspend { await withCheckedContinuation { waiting = $0 } }
        return answers.isEmpty ? .primary : answers.removeFirst()
    }
}

final class FakeFinalizer: Finalizing {
    var plans: [[OutputFile]] = []
    var lenients: [Bool] = []
    var error: Error?
    var hold = false
    var waiting: CheckedContinuation<Void, Never>?
    var cancelledRuns: [Bool] = []
    /// Tiến trình báo trước khi giữ (hold), theo đúng thứ tự, như các bước chạy song song.
    var progressScript: [(Int, Double)] = []

    func run(input: URL, plan: [OutputFile], lenient: Bool, progress: @escaping (Int, Double) -> Void) async throws -> [SavedFile] {
        plans.append(plan)
        cancelledRuns.append(Task.isCancelled)
        for (i, f) in progressScript { progress(i, f) }
        if hold { await withCheckedContinuation { waiting = $0 } }
        lenients.append(lenient)
        if let error { throw error }
        for i in plan.indices { progress(i, 1) }
        return plan.map { SavedFile(kind: $0.kind, url: $0.url, bytes: 1_000) }
    }
}

final class FakeSession: RecordingSessionProtocol {
    var hasMic = false
    var onStop: ((CaptureStopReason) -> Void)?
    var startError: Error?
    var stopError: Error?
    var requests: [CaptureRequest] = []
    var calls: [String] = []

    func start(_ request: CaptureRequest) async throws {
        requests.append(request)
        hasMic = request.micDeviceID != nil
        if let startError { throw startError }
    }

    func pause() { calls.append("pause") }
    func resume() { calls.append("resume") }
    func setMicMuted(_ muted: Bool) { calls.append("mute:\(muted)") }
    func stop() async throws {
        calls.append("stop")
        if let stopError { throw stopError }
    }
    func discard() async { calls.append("discard") }
}

final class FakeActivity: ActivityProviding {
    var begins = 0
    var ends = 0
    var reasons: [String] = []
    var active: Bool { begins > ends }

    func begin(reason: String) -> NSObjectProtocol {
        begins += 1
        reasons.append(reason)
        return NSObject()
    }

    func end(_ token: NSObjectProtocol) { ends += 1 }
}

final class Box<T> {
    var value: T
    init(_ value: T) { self.value = value }
}

@MainActor
struct Harness {
    let model: AppModel
    let settings: Settings
    let permissions: FakePermissions
    let sources: FakeSources
    let mics: FakeMics
    let disk: FakeDisk
    let dialogs: FakeDialogs
    let finalizer: FakeFinalizer
    let folder: URL
    let now: Box<Date>
    let sessions: Box<[FakeSession]>
    let folderWritable: Box<Bool>
    let opened: Box<[URL]>
    let nextStartError: Box<Error?>
    let activity: FakeActivity
    /// Kích thước giả của capture.mov mà AppModel đọc khi theo dõi ổ đĩa.
    let intermediateBytes: Box<Int64?>

    var session: FakeSession? { sessions.value.last }
    func advance(_ seconds: TimeInterval) { now.value = now.value.addingTimeInterval(seconds) }
}

let builtInDisplay = DisplayItem(id: 1, name: "Màn hình tích hợp", pixelWidth: 3024, pixelHeight: 1964, isMain: true)
let builtInMic = MicItem(id: "BuiltIn", name: "MacBook Pro Microphone", isDefault: true)
let zoomWindow = WindowItem(id: 42, appName: "Zoom", title: "Phỏng vấn ứng viên", bundleID: "us.zoom.xos")

@MainActor
func makeHarness(setUp: Bool = true, screen: Bool = true, mic: MicPermission = .granted,
                 freeBytes: Int64? = 50_000_000_000, dialogAnswers: [DialogChoice] = []) -> Harness {
    let defaults = UserDefaults(suiteName: "screenrec-model-\(UUID().uuidString)")!
    let settings = Settings(defaults: defaults)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("model-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    settings.saveFolder = folder
    settings.isSetUp = setUp
    let permissions = FakePermissions(screen: screen, mic: mic)
    let sources = FakeSources(displays: [builtInDisplay], windows: [zoomWindow])
    let mics = FakeMics([builtInMic])
    let disk = FakeDisk(freeBytes)
    let dialogs = FakeDialogs(dialogAnswers)
    let finalizer = FakeFinalizer()
    let now = Box(Date(timeIntervalSince1970: 1_797_431_405))
    let sessions = Box<[FakeSession]>([])
    let writable = Box(true)
    let opened = Box<[URL]>([])
    let nextStartError = Box<Error?>(nil)
    let activity = FakeActivity()
    let intermediateBytes = Box<Int64?>(nil)
    let env = AppEnvironment(
        settings: settings, permissions: permissions, sources: sources, mics: mics, disk: disk, dialogs: dialogs,
        finalizer: finalizer,
        makeSession: { _ in
            let s = FakeSession()
            s.startError = nextStartError.value
            nextStartError.value = nil
            sessions.value.append(s)
            return s
        },
        probeDuration: { _ in 125 },
        folderCheck: { _ in writable.value },
        now: { now.value },
        openURL: { opened.value.append($0) },
        reveal: { opened.value.append(contentsOf: $0) },
        activity: activity,
        fileSize: { _ in intermediateBytes.value })
    return Harness(model: AppModel(env: env), settings: settings, permissions: permissions, sources: sources, mics: mics,
                   disk: disk, dialogs: dialogs, finalizer: finalizer, folder: folder, now: now, sessions: sessions,
                   folderWritable: writable, opened: opened, nextStartError: nextStartError, activity: activity,
                   intermediateBytes: intermediateBytes)
}

@MainActor final class SuspendingDialogs: DialogPresenting {
    var asked: [DialogKind] = []
    var continuations: [CheckedContinuation<DialogChoice, Never>] = []
    /// When set, ask() answers at once instead of suspending, so a caller that
    /// arrives after the test drained `continuations` can never be stranded.
    var autoAnswer: DialogChoice?
    func ask(_ kind: DialogKind) async -> DialogChoice {
        asked.append(kind)
        if let autoAnswer { return autoAnswer }
        return await withCheckedContinuation { continuations.append($0) }
    }
}

struct Boom: Error {}
