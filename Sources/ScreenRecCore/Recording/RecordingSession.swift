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
}

/// Nối CaptureEngine với TimelineMapper và IntermediateWriter. Mọi buffer và lệnh đi qua một hàng đợi nối tiếp.
public final class RecordingSession: RecordingSessionProtocol, CaptureSink {
    public private(set) var hasMic = false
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
        }
        do {
            try await engine.start(queue: queue)
        } catch {
            let dead: IntermediateWriter? = queue.sync {
                defer { writer = nil }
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
            return writer
        }
        try await w?.finish()
    }

    // MARK: CaptureSink (chạy trên `queue`)

    public func captureDidOutputVideo(_ sb: CMSampleBuffer) {
        guard let writer else { return }
        let host = CMSampleBufferGetPresentationTimeStamp(sb).seconds
        guard case let .write(t, _) = mapper.map(.video, hostTime: host) else { return }
        writer.appendVideo(sb, at: t, wait: offline)
        writer.fillAudio(to: t - 0.5, ifBehindBy: 0.5, wait: offline)
        reportWriterFailureIfNeeded(writer)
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
