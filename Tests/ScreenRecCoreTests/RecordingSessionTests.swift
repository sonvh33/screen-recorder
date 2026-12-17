import AVFoundation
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

    func emitVideo(host: Double, shade: UInt8 = 128) {
        queue!.sync {
            sink!.captureDidOutputVideo(Synthetic.videoFrame(pts: CMTime(seconds: host, preferredTimescale: 48_000), shade: shade))
        }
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

    /// N1: nhịp giữ khung ghi khung cũ ở "bây giờ"; khung thật mới chụp ngay trước nhịp đó (PTS sớm hơn) phải vẫn vào file,
    /// nếu không khung kết thúc đoạn màn hình tĩnh bị mất và file kẹt ở hình cũ.
    @Test func frameCapturedJustBeforeKeepAliveTickIsStillWritten() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let engine = FakeEngine()
        let clock = HostClock()
        let session = RecordingSession(engine: engine, movieURL: url, hostClock: { clock.now }, offline: true)
        try await session.start(CaptureRequest(target: .display(1), quality: .standard, showsCursor: true, micDeviceID: nil))
        engine.emitVideo(host: 1_000, shade: 40)
        engine.emitAudio(host: 1_000, track: .system)
        // Màn hình tĩnh 1,5 s: nhịp giữ khung ghi lại khung tối ở 1001,5.
        clock.now = 1_001.5
        session.tickKeepAliveForTesting()
        // Khung sáng chụp ở 1001,4 nhưng tới sau nhịp. Sau đó màn hình lại tĩnh.
        clock.now = 1_001.6
        engine.emitVideo(host: 1_001.4, shade: 220)
        engine.emitAudio(host: 1_001.4, track: .system)
        try await session.stop()
        let frames = try await Self.videoFrames(url)
        let shades = frames.map(\.shade)
        #expect(frames.count == 3, "khung đầu, khung giữ nhịp và khung mới: \(frames)")
        #expect(shades.first.map { abs(Int($0) - 40) < 20 } == true, "\(frames)")
        #expect(shades.last.map { abs(Int($0) - 220) < 20 } == true, "khung cuối phải là hình mới: \(frames)")
    }

    /// N1: khung tới muộn được đặt ngay sau dấu của nhịp, không theo giờ tới nơi; khung chụp sau nhịp giữ PTS gốc,
    /// để hình không trễ dần so với tiếng khi màn hình bắt đầu chuyển động trở lại.
    @Test func framesAfterKeepAliveKeepTheirCaptureTime() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let engine = FakeEngine()
        let clock = HostClock()
        let session = RecordingSession(engine: engine, movieURL: url, hostClock: { clock.now }, offline: true)
        try await session.start(CaptureRequest(target: .display(1), quality: .standard, showsCursor: true, micDeviceID: nil))
        engine.emitVideo(host: 1_000, shade: 40)
        engine.emitAudio(host: 1_000, track: .system)
        clock.now = 1_001.5
        session.tickKeepAliveForTesting()
        // Các khung tới khi đồng hồ đã ở 1001,9 (độ trễ giao khung lớn).
        clock.now = 1_001.9
        engine.emitVideo(host: 1_001.45, shade: 100)
        engine.emitVideo(host: 1_001.48, shade: 160)
        engine.emitVideo(host: 1_001.53, shade: 220)
        engine.emitAudio(host: 1_001.5, track: .system)
        try await session.stop()
        let frames = try await Self.videoFrames(url)
        #expect(frames.count == 5, "\(frames)")
        let pts = frames.map(\.pts)
        let step = RecordingSession.retimeStep
        let expected = [0, 1.5, 1.5 + step, 1.5 + 2 * step, 1.53]
        #expect(pts.count == expected.count && zip(pts, expected).allSatisfy { abs($0 - $1) < 0.002 }, "\(frames)")
        #expect(zip(frames.map(\.shade).suffix(3), [100, 160, 220]).allSatisfy { abs(Int($0) - $1) < 20 }, "\(frames)")
    }

    /// PTS (giây) và độ sáng (kênh B ở giữa ảnh) của từng khung video trong file.
    static func videoFrames(_ url: URL) async throws -> [(pts: Double, shade: UInt8)] {
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        reader.add(output)
        #expect(reader.startReading())
        var frames: [(pts: Double, shade: UInt8)] = []
        while let sb = output.copyNextSampleBuffer() {
            guard let pb = CMSampleBufferGetImageBuffer(sb) else { continue }
            CVPixelBufferLockBaseAddress(pb, .readOnly)
            let base = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt8.self)
            let offset = CVPixelBufferGetHeight(pb) / 2 * CVPixelBufferGetBytesPerRow(pb) + CVPixelBufferGetWidth(pb) / 2 * 4
            frames.append((CMSampleBufferGetPresentationTimeStamp(sb).seconds, base[offset]))
            CVPixelBufferUnlockBaseAddress(pb, .readOnly)
        }
        return frames.sorted { $0.pts < $1.pts }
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

    /// M6: bản ghi quá ngắn bị bỏ: engine dừng, writer hủy, không còn file.
    @Test func discardStopsEngineAndRemovesFile() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let engine = FakeEngine()
        let session = RecordingSession(engine: engine, movieURL: url, offline: true)
        try await session.start(CaptureRequest(target: .display(1), quality: .standard, showsCursor: true, micDeviceID: nil))
        for i in 0..<10 {
            engine.emitVideo(host: 1_000 + Double(i) / 30)
            engine.emitAudio(host: 1_000 + Double(i) / 30, track: .system)
        }
        await session.discard()
        #expect(engine.stopped)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        engine.emitVideo(host: 1_001)  // sau khi bỏ thì buffer tới muộn không làm gì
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

/// I7: màn hình tĩnh lâu (không có khung hình mới), tiếng hệ thống vẫn chạy, mic ngừng gửi sau 10 giây.
/// Chạy theo thời gian thực đúng như bản thật (writer realTime, không chờ input), mất khoảng 65 giây.
@Suite(.enabled(if: Env.hasVideoEncoder, "cần bộ mã hóa H.264"), .serialized)
struct LongStaticScreenTests {
    static func hostNow() -> Double { CMClockGetTime(CMClockGetHostTimeClock()).seconds }

    @Test(.timeLimit(.minutes(3))) func staticScreenWithStarvingMicKeepsAudioFlowing() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("static-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("capture.mov")
        let snapshot = dir.appendingPathComponent("snapshot.mov")
        let engine = FakeEngine()
        let session = RecordingSession(engine: engine, movieURL: url)
        try await session.start(CaptureRequest(target: .display(1), quality: .standard, showsCursor: true, micDeviceID: "BuiltIn"))
        let queue = try #require(engine.queue)

        let total = 61.0
        let chunk = 1_600  // 33,3 ms ở 48 kHz
        let origin = Self.hostNow()
        var tookSnapshot = false
        var i = 0
        while true {
            let t = Double(i) / 30
            guard t < total else { break }
            let host = origin + t
            let wait = host - Self.hostNow()
            if wait > 0 { try await Task.sleep(for: .milliseconds(Int(wait * 1_000))) }
            let start = Int(host * 48_000)
            let pts = CMTime(value: CMTimeValue(start), timescale: 48_000)
            queue.sync {
                if t < 1 { engine.sink?.captureDidOutputVideo(Synthetic.videoFrame(pts: pts, shade: UInt8(i % 255))) }
                engine.sink?.captureDidOutputAudio(Synthetic.sine(440, startFrame: start, frames: chunk, pts: pts), track: .system)
                if t < 10 { engine.sink?.captureDidOutputAudio(Synthetic.sine(880, startFrame: start, frames: chunk, pts: pts), track: .mic) }
            }
            if !tookSnapshot && t >= 40 {
                try FileManager.default.copyItem(at: url, to: snapshot)
                tookSnapshot = true
            }
            i += 1
        }
        try await session.stop()

        // Bản chụp ở giây 40 (giả lập app bị tắt đột ngột): tiếng phải đọc được tới ít nhất giây 25.
        var snapFrames = 0
        do {
            try await PCMReader.read(url: snapshot, trackIndices: [0], lenient: true) { snapFrames += $0.count / 2 }
        } catch {
            Issue.record("snapshot unreadable: \(error)")
        }
        let snapSeconds = Double(snapFrames) / 48_000
        print("I7 snapshot at 40 s: system audio readable to \(snapSeconds) s")
        #expect(snapSeconds >= 25, "snapshot system audio only \(snapSeconds) s")

        #expect(session.droppedBuffers == 0)
        let audio = try await AVURLAsset(url: url).loadTracks(withMediaType: .audio)
        #expect(audio.count == 2)
        for (n, track) in audio.enumerated() {
            let d = try await track.load(.timeRange).duration.seconds
            print("I7 final audio track \(n): \(d) s, dropped \(session.droppedBuffers)")
            #expect(d >= 60, "audio track \(n) only \(d) s")
        }
    }
}
