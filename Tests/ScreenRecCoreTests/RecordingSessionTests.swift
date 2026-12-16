import CoreMedia
import Foundation
import Testing
@testable import ScreenRecCore

final class FakeEngine: CaptureEngine {
    weak var sink: CaptureSink?
    var queue: DispatchQueue?
    var prepared: CaptureRequest?
    var stopped = false

    func prepare(_ request: CaptureRequest) async throws -> VideoGeometry {
        prepared = request
        return VideoGeometry(width: 320, height: 240, fps: 30)
    }

    func start(queue: DispatchQueue) async throws { self.queue = queue }
    func stop() async { stopped = true }

    func emitVideo(host: Double) {
        queue!.sync { sink!.captureDidOutputVideo(Synthetic.videoFrame(pts: CMTime(seconds: host, preferredTimescale: 48_000))) }
    }

    func emitAudio(host: Double, track: MediaTrack) {
        let start = Int(host * 48_000)
        queue!.sync {
            sink!.captureDidOutputAudio(Synthetic.sine(440, startFrame: start, frames: 1_600, pts: CMTime(value: CMTimeValue(start), timescale: 48_000)),
                                        track: track)
        }
    }
}

final class FailingStartEngine: CaptureEngine {
    weak var sink: CaptureSink?
    struct Boom: Error {}
    func prepare(_ request: CaptureRequest) async throws -> VideoGeometry { VideoGeometry(width: 320, height: 240, fps: 30) }
    func start(queue: DispatchQueue) async throws { throw Boom() }
    func stop() async {}
}

final class HostClock {
    var now = 1_000.0
}

@Suite(.enabled(if: Env.hasVideoEncoder, "cần bộ mã hóa H.264"))
struct RecordingSessionTests {
    @Test func pausedSegmentIsCutFromFile() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let engine = FakeEngine()
        let clock = HostClock()
        let session = RecordingSession(engine: engine, movieURL: url, hostClock: { clock.now }, offline: true)
        try await session.start(CaptureRequest(target: .display(1), quality: .standard, showsCursor: true, micDeviceID: "BuiltIn"))
        #expect(session.hasMic)
        #expect(engine.prepared?.micDeviceID == "BuiltIn")

        for i in 0..<60 {
            let host = 1_000 + Double(i) / 30
            if i == 15 { clock.now = host; session.pause() }
            if i == 45 { clock.now = host; session.resume() }
            engine.emitVideo(host: host)
            engine.emitAudio(host: host, track: .system)
            engine.emitAudio(host: host, track: .mic)
        }
        try await session.stop()
        #expect(engine.stopped)
        let duration = try #require(await MediaProbe.duration(of: url))
        #expect(abs(duration - 1.0) < 0.1)
    }

    @Test func engineStopIsForwardedOnMainQueue() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let engine = FakeEngine()
        let session = RecordingSession(engine: engine, movieURL: url, offline: true)
        try await session.start(CaptureRequest(target: .window(5), quality: .standard, showsCursor: false, micDeviceID: nil))
        #expect(!session.hasMic)
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            session.onStop = { reason in
                #expect(Thread.isMainThread)
                #expect(reason == .sourceGone)
                cont.resume()
            }
            engine.queue!.async { engine.sink!.captureDidStop(.sourceGone) }
        }
        engine.emitVideo(host: 1)
        try await session.stop()
    }

    @Test func failedEngineStartCleansUp() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let session = RecordingSession(engine: FailingStartEngine(), movieURL: url, offline: true)
        await #expect(throws: FailingStartEngine.Boom.self) {
            try await session.start(CaptureRequest(target: .display(1), quality: .standard, showsCursor: true, micDeviceID: nil))
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func mutedMicIsSilentInFile() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let engine = FakeEngine()
        let session = RecordingSession(engine: engine, movieURL: url, hostClock: { 1_000 }, offline: true)
        try await session.start(CaptureRequest(target: .display(1), quality: .standard, showsCursor: true, micDeviceID: "BuiltIn"))
        for i in 0..<60 {
            let host = 1_000 + Double(i) / 30
            if i == 15 { session.setMicMuted(true) }
            if i == 30 { session.setMicMuted(false) }
            engine.emitVideo(host: host)
            engine.emitAudio(host: host, track: .system)
            engine.emitAudio(host: host, track: .mic)
        }
        try await session.stop()
        let mic = try await Synthetic.readLeft(url, tracks: [1])
        #expect(mic.count > 48_000)
        #expect(Synthetic.rms(mic[Int(0.6 * 48_000)..<Int(0.9 * 48_000)]) < 0.01)
        #expect(Synthetic.rms(mic[Int(0.1 * 48_000)..<Int(0.4 * 48_000)]) > 0.1)
    }
}
