import Foundation
import Observation

public enum Phase: Equatable, Sendable {
    case launching, setup, ready, starting, recording, paused, finalizing, saved
}

public struct FinalizeStatus: Equatable, Sendable {
    public var steps: [OutputKind]
    public var index: Int
    public var fraction: Double
    public let duration: Double
    /// Tiến trình riêng của từng bước. Các mp3 chạy song song nên báo xen kẽ (I8).
    public private(set) var stepFractions: [Double]

    public init(steps: [OutputKind], index: Int, fraction: Double, duration: Double) {
        self.steps = steps
        self.index = index
        self.fraction = fraction
        self.duration = duration
        stepFractions = Array(repeating: 0, count: steps.count)
    }

    /// Ghi tiến trình của một bước. Bước đang làm là bước đầu tiên chưa xong, thanh tiến trình là của chính bước đó,
    /// nên danh sách bước luôn đi tới theo thứ tự dù các bước xong lệch nhau.
    public mutating func update(step: Int, fraction value: Double) {
        guard stepFractions.indices.contains(step) else {
            index = step
            fraction = value
            return
        }
        stepFractions[step] = max(stepFractions[step], value)
        if let first = stepFractions.firstIndex(where: { $0 < 1 }) {
            index = first
            fraction = stepFractions[first]
        } else {
            index = steps.count - 1
            fraction = 1
        }
    }

    public var overall: Double { steps.isEmpty ? 0 : (Double(index) + fraction) / Double(steps.count) }
    public var currentTitle: String { steps.indices.contains(index) ? steps[index].progressTitle : "" }
}

public struct SavedResult: Equatable, Sendable {
    public let files: [SavedFile]
    public let duration: Double
    public let folder: URL

    public var subtitle: String { Msg.savedSubtitle(duration: duration, count: files.count, folder: folder) }
}

/// State machine của app (spec 6.3) và mọi lựa chọn của người dùng. Giao diện chỉ đọc và gọi hàm ở đây.
@MainActor
@Observable
public final class AppModel {
    let env: AppEnvironment
    var settings: Settings { env.settings }

    public internal(set) var phase: Phase = .launching { didSet { updateActivity() } }

    // Lựa chọn, nhớ cho lần sau (FR-15)
    public var sourceKind: SourceKind { didSet { settings.sourceKind = sourceKind; windowError = nil } }
    public var quality: Quality { didSet { settings.quality = quality } }
    public var showsCursor: Bool { didSet { settings.showsCursor = showsCursor } }
    public internal(set) var micEnabled: Bool { didSet { settings.micEnabled = micEnabled } }
    public var exportMp3: Bool { didSet { settings.exportMp3 = exportMp3 } }
    public internal(set) var saveFolder: URL
    public var selectedDisplayID: UInt32? { didSet { settings.displayID = selectedDisplayID } }
    public var selectedMicID: String? { didSet { settings.micDeviceID = selectedMicID } }
    public internal(set) var selectedWindow: WindowItem?

    // Danh sách nguồn
    public internal(set) var displays: [DisplayItem] = []
    public internal(set) var windows: [WindowItem] = []
    public internal(set) var mics: [MicItem] = []

    // Quyền và ổ đĩa
    public internal(set) var screenGranted = false
    public internal(set) var micPermission: MicPermission = .notDetermined
    public internal(set) var freeBytes: Int64?

    // Thông báo trong cửa sổ
    public internal(set) var windowError: String?
    public internal(set) var folderError: String?
    public var notice: String?
    public internal(set) var toast: String?

    // Lần ghi hiện tại
    public internal(set) var sessionHasMic = false
    public internal(set) var micMuted = false
    public internal(set) var micLost = false
    public internal(set) var recordingInfo = ""
    public internal(set) var recordingMicName: String?
    public internal(set) var finalize: FinalizeStatus?
    public internal(set) var saved: SavedResult?

    @ObservationIgnored var clock = RecordingClock()
    @ObservationIgnored var session: RecordingSessionProtocol?
    @ObservationIgnored var pending: PendingRecording?
    @ObservationIgnored var recordingTarget: CaptureTarget?
    @ObservationIgnored var recordingMicID: String?
    @ObservationIgnored var monitorTask: Task<Void, Never>?
    @ObservationIgnored var readyTask: Task<Void, Never>?
    @ObservationIgnored var toastTask: Task<Void, Never>?
    @ObservationIgnored var startInFlight = false
    @ObservationIgnored var windowMissCount = 0
    @ObservationIgnored var monitorInterval: Duration = .seconds(2)
    @ObservationIgnored var diskCheckEvery = 5
    @ObservationIgnored var activityToken: NSObjectProtocol?
    @ObservationIgnored var displayRecheckDelay: Duration = .milliseconds(500)

    static let activityReason = "ScreenRec đang ghi"

    public init(env: AppEnvironment) {
        self.env = env
        let s = env.settings
        sourceKind = s.sourceKind
        quality = s.quality
        showsCursor = s.showsCursor
        micEnabled = s.micEnabled
        exportMp3 = s.exportMp3
        saveFolder = s.saveFolder
        selectedDisplayID = s.displayID
        selectedMicID = s.micDeviceID
    }

    // MARK: Giá trị suy ra cho giao diện

    public var isRecording: Bool { phase == .recording || phase == .paused }
    public var showDisplayPicker: Bool { sourceKind == .display && displays.count >= 2 }
    public var diskLine: String? { freeBytes.map { DiskMath.freeLine(freeBytes: $0, quality: quality) } }
    public var diskWarning: Bool { freeBytes.map { DiskMath.needsConfirm(freeBytes: $0) } ?? false }

    /// Badge 14: lúc Sẵn sàng bật/tắt việc ghi mic, khi đang ghi thì tắt/bật tiếng mic (BR-03, BR-08).
    public var micToggleEnabled: Bool {
        switch phase {
        case .ready: return micPermission != .denied
        case .recording, .paused: return sessionHasMic && !micLost
        default: return false
        }
    }

    public var micSwitchOn: Bool {
        switch phase {
        case .recording, .paused: return sessionHasMic && !micMuted && !micLost
        default: return micEnabled && micPermission != .denied
        }
    }

    public var micStatusTitle: String {
        switch phase {
        case .recording, .paused:
            if !sessionHasMic { return Msg.micNotRecording }
            if micLost { return Msg.micLostStatus }
            return micMuted ? Msg.micMuted : Msg.micRecording
        default:
            return micSwitchOn ? Msg.micRecording : Msg.micMuted
        }
    }

    public func elapsed(at date: Date) -> TimeInterval { clock.elapsed(at: date) }

    // MARK: Giữ app thức (I1)

    /// Từ lúc vào Đang bắt đầu tới lúc rời Đang tạo file, macOS không được cho app ngủ (App Nap) hay máy tự ngủ.
    /// Gắn vào `phase` nên mọi lối ra (Sẵn sàng, Đã lưu, lỗi) đều nhả đúng một lần.
    func updateActivity() {
        switch phase {
        case .starting, .recording, .paused, .finalizing:
            if activityToken == nil { activityToken = env.activity.begin(reason: Self.activityReason) }
        default:
            if let token = activityToken {
                env.activity.end(token)
                activityToken = nil
            }
        }
    }

    // MARK: Khởi động và cài đặt lần đầu

    public func launch() async {
        refreshPermissions()
        env.mics.onChange = { [weak self] in self?.micsChanged() }
        guard settings.isSetUp else {
            phase = .setup
            return
        }
        phase = .ready
        await refreshSources()
        refreshDisk()
        startReadyTimer()
        await checkRecovery()
    }

    public func refreshPermissions() {
        screenGranted = env.permissions.screenGranted
        micPermission = env.permissions.micPermission
        if micPermission == .denied && !isRecording { micEnabled = false }
    }

    /// Badge 5: lần đầu hiện hộp xin quyền của macOS, các lần sau mở thẳng System Settings.
    public func requestScreenPermission() {
        if settings.screenPermissionRequested {
            env.permissions.openScreenSettings()
        } else {
            settings.screenPermissionRequested = true
            _ = env.permissions.requestScreen()
        }
        refreshPermissions()
    }

    public func requestMicPermission() async {
        switch env.permissions.micPermission {
        case .notDetermined: _ = await env.permissions.requestMic()
        case .denied: env.permissions.openMicSettings()
        case .granted: break
        }
        refreshPermissions()
    }

    public func openMicSettings() { env.permissions.openMicSettings() }

    @discardableResult
    public func chooseFolder(_ url: URL) -> Bool {
        guard env.folderCheck(url) else {
            folderError = Msg.folderNotWritable
            return false
        }
        folderError = nil
        saveFolder = url
        settings.saveFolder = url
        refreshDisk()
        return true
    }

    public func finishSetup() {
        guard chooseFolder(saveFolder) else { return }
        settings.isSetUp = true
        phase = .ready
        startReadyTimer()
        Task { await refreshSources() }
    }

    // MARK: Nguồn ghi và micro

    /// Trả false nếu không liệt kê được màn hình. Khi đó giữ nguyên danh sách cũ: lỗi thoáng qua không được xóa lựa chọn (I5).
    @discardableResult
    public func refreshSources() async -> Bool {
        let list = try? await env.sources.displays()
        if let list { displays = list }
        defer { refreshMics() }
        if let d = DisplaySelection.resolve(selected: selectedDisplayID, available: displays) { selectedDisplayID = d.id }
        return list != nil
    }

    public func refreshMics() {
        mics = env.mics.microphones()
        if !isRecording, !mics.isEmpty { selectedMicID = MicSelection.resolve(selected: selectedMicID, available: mics)?.id }
    }

    /// Badge 11: danh sách làm mới mỗi lần mở.
    public func refreshWindows() async {
        windows = (try? await env.sources.windows()) ?? []
        if let w = selectedWindow, !windows.contains(where: { $0.id == w.id }) { selectedWindow = nil }
    }

    public func selectWindow(_ window: WindowItem) {
        selectedWindow = window
        windowError = nil
    }

    public func setMicEnabled(_ on: Bool) async {
        guard phase == .ready else { return }
        guard on else {
            micEnabled = false
            return
        }
        switch env.permissions.micPermission {
        case .granted: micEnabled = true
        case .notDetermined: micEnabled = await env.permissions.requestMic()
        case .denied: micEnabled = false
        }
        refreshPermissions()
    }

    // MARK: Ổ đĩa

    public func refreshDisk() { freeBytes = env.disk.freeBytes(at: saveFolder) }

    /// Badge 19 cập nhật mỗi phút lúc Sẵn sàng.
    func startReadyTimer() {
        readyTask?.cancel()
        readyTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let self else { return }
                if self.phase == .ready { self.refreshDisk() }
            }
        }
    }

    // MARK: Bắt đầu ghi (BR-04)

    public func startTapped() async {
        guard phase == .ready, !startInFlight else { return }
        startInFlight = true
        defer { startInFlight = false }
        windowError = nil
        folderError = nil
        notice = nil
        refreshPermissions()
        // (1) quyền ghi màn hình
        guard screenGranted else {
            if await env.dialogs.ask(.noScreenPermission) == .primary { env.permissions.openScreenSettings() }
            return
        }
        // (2) đã chọn cửa sổ
        if sourceKind == .window && selectedWindow == nil {
            windowError = Msg.pickWindow
            return
        }
        // (3) thư mục lưu ghi được
        guard env.folderCheck(saveFolder) else {
            folderError = Msg.folderNotWritable
            return
        }
        // (4) dung lượng trống
        refreshDisk()
        if let free = freeBytes, DiskMath.needsConfirm(freeBytes: free) {
            guard await env.dialogs.ask(.lowDisk(freeBytes: free)) == .secondary else { return }
        }
        await beginRecording()
    }

    func beginRecording() async {
        phase = .starting
        if sourceKind == .display && displays.isEmpty { await refreshSources() }
        let target: CaptureTarget
        let sourceName: String
        switch sourceKind {
        case .display:
            guard let d = DisplaySelection.resolve(selected: selectedDisplayID, available: displays) else {
                notice = Msg.startFailed
                phase = .ready
                return
            }
            target = .display(d.id)
            sourceName = d.name
        case .window:
            guard let w = selectedWindow else {
                windowError = Msg.pickWindow
                phase = .ready
                return
            }
            target = .window(w.id)
            sourceName = w.label
        }
        if mics.isEmpty { refreshMics() }
        let mic = (micEnabled && micPermission == .granted) ? MicSelection.resolve(selected: selectedMicID, available: mics) : nil
        let started = env.now()
        let info = SessionInfo(startedAt: started, sourceName: sourceName, quality: quality, hasMic: mic != nil,
                               exportMp3: exportMp3, baseName: OutputPlan.baseName(startedAt: started))
        let store = RecoveryStore(saveFolder: saveFolder)
        var created: PendingRecording?
        do {
            let p = try store.create(info)
            created = p
            let s = env.makeSession(p.movieURL)
            s.onStop = { [weak self] reason in
                Task { @MainActor in await self?.handleCaptureStop(reason) }
            }
            try await s.start(CaptureRequest(target: target, quality: quality, showsCursor: showsCursor, micDeviceID: mic?.id))
            session = s
            pending = p
            recordingTarget = target
            sessionHasMic = mic != nil
            recordingMicID = mic?.id
            recordingMicName = mic?.name
            micMuted = false
            micLost = false
            recordingInfo = Msg.recordingInfo(source: sourceName, quality: quality, mp3: exportMp3)
            clock.start(at: env.now())
            windowMissCount = 0
            readyTask?.cancel()
            phase = .recording
            startMonitors()
        } catch {
            if let created { try? store.remove(created) }
            if target.isWindow, (error as? CaptureError) == .sourceNotFound {
                selectedWindow = nil
                windowError = Msg.pickWindow
            } else {
                notice = Msg.startFailed
            }
            phase = .ready
        }
    }
}
