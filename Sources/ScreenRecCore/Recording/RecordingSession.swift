import CoreMedia
import Foundation

public protocol RecordingSessionProtocol: AnyObject {
    var hasMic: Bool { get }
    /// Gọi trên main queue khi stream tự dừng (nguồn mất, lỗi).
    var onStop: ((CaptureStopReason) -> Void)? { get set }
    func start(_ request: CaptureRequest) async throws
    func pause()
    func resume()
    func setMicMuted(_ muted: Bool)
    func stop() async throws
    /// Dừng và bỏ hẳn bản ghi (quá ngắn, BR-12): không finish file trung gian.
    func discard() async
}

/// Nối CaptureEngine với TimelineMapper và IntermediateWriter. Mọi buffer và lệnh đi qua một hàng đợi nối tiếp.
public final class RecordingSession: RecordingSessionProtocol, CaptureSink {
    public private(set) var hasMic = false
    /// Số buffer writer đã bỏ, đọc sau stop() (dùng cho test).
    public private(set) var droppedBuffers = 0
    public var onStop: ((CaptureStopReason) -> Void)?

    private let engine: CaptureEngine
    private let movieURL: URL
    private let hostClock: () -> Double
    private let offline: Bool
    private let queue = DispatchQueue(label: "io.github.sonvh33.screenrec.capture")
    private var mapper = TimelineMapper(hasMic: false)
    private var writer: IntermediateWriter?
    private var stopReported = false
    private var stopped = false
    // Giữ nhịp video khi màn hình tĩnh (I7): ScreenCaptureKit không gửi khung mới khi hình không đổi,
    // mà AVAssetWriter thiếu video thì không xả mảnh nào, tiếng dồn trong bộ nhớ và file trung gian không đọc được.
    private var lastVideo: CMSampleBuffer?
    private var lastVideoHost: Double?
    /// Host time của khung thật (từ ScreenCaptureKit) cuối cùng đã ghi, không tính khung giữ nhịp.
    private var lastRealVideoHost: Double?
    private var keepAlive: DispatchSourceTimer?
    /// Không có khung mới quá ngần này giây (theo đồng hồ host) thì ghi lại khung cuối.
    static let keepAliveAfter = 1.0

    /// `offline: true` chỉ dùng trong test: append chờ input sẵn sàng thay vì bỏ buffer. Writer luôn realTime (realTime:false có thể kẹt interleave khi video chạy trước audio).
    public init(engine: CaptureEngine, movieURL: URL,
                hostClock: @escaping () -> Double = { CMClockGetTime(CMClockGetHostTimeClock()).seconds },
                offline: Bool = false) {
        self.engine = engine
        self.movieURL = movieURL
        self.hostClock = hostClock
        self.offline = offline
    }

    public func start(_ request: CaptureRequest) async throws {
        hasMic = request.micDeviceID != nil
        engine.sink = self
        let g = try await engine.prepare(request)
        let w = try IntermediateWriter(config: WriterConfig(
            url: movieURL, width: g.width, height: g.height, fps: g.fps,
            videoBitrate: request.quality.videoBitrate(width: g.width, height: g.height),
            hasMic: hasMic, realTime: true))
        try w.start()
        let mic = hasMic
        queue.sync {
            mapper = TimelineMapper(hasMic: mic)
            writer = w
            stopReported = false
            stopped = false
            lastVideo = nil
            lastVideoHost = nil
            lastRealVideoHost = nil
            startKeepAlive()
        }
        do {
            try await engine.start(queue: queue)
        } catch {
            let dead: IntermediateWriter? = queue.sync {
                defer { writer = nil }
                stopKeepAlive()
                return writer
            }
            dead?.cancel()
            throw error
        }
    }

    public func pause() {
        let t = hostClock()
        queue.async { self.mapper.pause(at: t) }
    }

    public func resume() {
        let t = hostClock()
        queue.async { self.mapper.resume(at: t) }
    }

    public func setMicMuted(_ muted: Bool) {
        queue.async { self.mapper.setMicMuted(muted) }
    }

    public func stop() async throws {
        // Từ đây onStop không được gọi nữa (người dùng đã chủ động dừng).
        queue.sync { stopped = true }
        await engine.stop()
        let w: IntermediateWriter? = queue.sync {
            defer { writer = nil }
            stopKeepAlive()
            return writer
        }
        defer { droppedBuffers = w?.droppedBuffers ?? 0 }
        try await w?.finish()
    }

    public func discard() async {
        queue.sync { stopped = true }
        await engine.stop()
        let w: IntermediateWriter? = queue.sync {
            defer { writer = nil }
            stopKeepAlive()
            return writer
        }
        w?.cancel()
        try? FileManager.default.removeItem(at: movieURL)
    }

    // MARK: CaptureSink (chạy trên `queue`)

    public func captureDidOutputVideo(_ sb: CMSampleBuffer) {
        guard let writer else { return }
        let host = CMSampleBufferGetPresentationTimeStamp(sb).seconds
        if case let .write(t, _) = mapper.map(.video, hostTime: host) {
            lastVideo = sb
            lastVideoHost = host
            lastRealVideoHost = host
            writeVideo(sb, at: t, to: writer)
            return
        }
        retimeFrameOverlappingKeepAlive(sb, host: host, writer: writer)
    }

    /// N1: khung giữ nhịp được đóng dấu "bây giờ". Khung thật chụp ngay trước nhịp đó nhưng tới sau thì bị
    /// mapper bỏ vì thời gian lùi, và khung kết thúc một đoạn màn hình tĩnh bị mất. Khung như vậy mới hơn khung
    /// thật cuối cùng, nên ghi nó ngay sau dấu của khung trước (`retimeStep`). Không đóng dấu theo giờ tới nơi: các khung
    /// thật chụp sau nhịp vẫn đi đường thường với PTS gốc, hình không bị trễ so với tiếng.
    private func retimeFrameOverlappingKeepAlive(_ sb: CMSampleBuffer, host: Double, writer: IntermediateWriter) {
        guard host.isFinite, let stamped = lastVideoHost, host <= stamped,
              lastRealVideoHost.map({ host > $0 }) ?? false,
              !mapper.isPaused, !mapper.isInsidePause(host) else { return }
        lastVideo = sb
        lastRealVideoHost = host
        let retimed = stamped + Self.retimeStep
        guard case let .write(t, _) = mapper.map(.video, hostTime: retimed) else { return }
        lastVideoHost = retimed
        writeVideo(sb, at: t, to: writer)
    }

    /// Hai đơn vị của timescale 600 mà writer dùng cho video, để PTS sau khi làm tròn vẫn tăng ngặt.
    static let retimeStep = 2.0 / 600

    /// Chỉ cho test: chạy một nhịp giữ khung ngay (trên `queue`), không phải chờ timer.
    func tickKeepAliveForTesting() { queue.sync { keepVideoAlive() } }

    private func writeVideo(_ sb: CMSampleBuffer, at t: Double, to writer: IntermediateWriter) {
        writer.appendVideo(sb, at: t, wait: offline)
        writer.fillAudio(to: t - 0.5, ifBehindBy: 0.5, wait: offline)
        reportWriterFailureIfNeeded(writer)
    }

    // MARK: Giữ nhịp video (chạy trên `queue`)

    private func startKeepAlive() {
        keepAlive?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 0.5, repeating: 0.5)
        timer.setEventHandler { [weak self] in self?.keepVideoAlive() }
        timer.resume()
        keepAlive = timer
    }

    private func stopKeepAlive() {
        keepAlive?.cancel()
        keepAlive = nil
        lastVideo = nil
        lastRealVideoHost = nil
    }

    /// Ghi lại khung cuối (đổi thời gian) nếu đã quá `keepAliveAfter` giây không có khung mới. Lúc tạm dừng thì mapper bỏ qua.
    private func keepVideoAlive() {
        guard !stopped, let writer, let sb = lastVideo, let last = lastVideoHost else { return }
        let now = hostClock()
        guard now - last >= Self.keepAliveAfter, case let .write(t, _) = mapper.map(.video, hostTime: now) else { return }
        lastVideoHost = now
        writeVideo(sb, at: t, to: writer)
    }

    public func captureDidOutputAudio(_ sb: CMSampleBuffer, track: MediaTrack) {
        guard let writer else { return }
        let host = CMSampleBufferGetPresentationTimeStamp(sb).seconds
        guard case let .write(t, silence) = mapper.map(track, hostTime: host) else { return }
        writer.appendAudio(sb, track: track, at: t, silence: silence, wait: offline)
        reportWriterFailureIfNeeded(writer)
    }

    /// Writer hỏng giữa chừng thì báo đúng một lần để app dừng và lưu phần đã có.
    private func reportWriterFailureIfNeeded(_ writer: IntermediateWriter) {
        guard let failure = writer.failure else { return }
        captureDidStop(.failed(String(describing: failure)))
    }

    public func captureDidStop(_ reason: CaptureStopReason) {
        // Có thể gọi từ luồng bất kỳ (delegate của ScreenCaptureKit) hoặc từ `queue` (báo lỗi writer),
        // nên luôn chuyển sang `queue` (async, không sync để khỏi kẹt) rồi mới đọc/ghi cờ.
        queue.async {
            guard !self.stopped, !self.stopReported else { return }
            self.stopReported = true
            DispatchQueue.main.async { self.onStop?(reason) }
        }
    }
}
