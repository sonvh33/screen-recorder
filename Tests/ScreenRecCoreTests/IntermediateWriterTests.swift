import AVFoundation
import Foundation
import Testing
@testable import ScreenRecCore

@Suite(.enabled(if: Env.hasVideoEncoder, "cần bộ mã hóa H.264"))
struct IntermediateWriterTests {
    @Test func writesVideoAndTwoAudioTracks() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        try await Synthetic.writeIntermediate(to: url, seconds: 3)
        let asset = AVURLAsset(url: url)
        #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        #expect(audio.count == 2)
        let duration = try await asset.load(.duration).seconds
        #expect(abs(duration - 3.0) < 0.1)
        let videoTrack = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let videoDuration = try await videoTrack.load(.timeRange).duration.seconds
        #expect(abs(videoDuration - 3.0) < 0.1)
    }

    /// M9: video trung gian gắn nhãn màu BT.709 (primaries, transfer, matrix).
    @Test func videoIsTaggedRec709() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        try await Synthetic.writeIntermediate(to: url, seconds: 1, hasMic: false)
        let track = try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first)
        let desc = try #require(try await track.load(.formatDescriptions).first)
        func ext(_ key: CFString) -> String? { CMFormatDescriptionGetExtension(desc, extensionKey: key) as? String }
        #expect(ext(kCMFormatDescriptionExtension_ColorPrimaries) == (kCMFormatDescriptionColorPrimaries_ITU_R_709_2 as String))
        #expect(ext(kCMFormatDescriptionExtension_TransferFunction) == (kCMFormatDescriptionTransferFunction_ITU_R_709_2 as String))
        #expect(ext(kCMFormatDescriptionExtension_YCbCrMatrix) == (kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2 as String))
    }

    @Test func withoutMicHasOneAudioTrack() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        try await Synthetic.writeIntermediate(to: url, seconds: 1, hasMic: false)
        #expect(try await AVURLAsset(url: url).loadTracks(withMediaType: .audio).count == 1)
    }

    @Test func silentSystemAudioStillCoversWholeVideo() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        try await Synthetic.writeIntermediate(to: url, seconds: 3, hasMic: false, systemUntil: 0.5)
        let track = try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .audio).first)
        let range = try await track.load(.timeRange)
        #expect(range.duration.seconds > 2.9)
    }

    @Test func zeroDroppedBuffersWhenWaiting() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try IntermediateWriter(config: WriterConfig(url: url, width: 320, height: 240, fps: 30, videoBitrate: 500_000,
                                                                 hasMic: false, realTime: false))
        try writer.start()
        for i in 0..<30 {
            writer.appendVideo(Synthetic.videoFrame(pts: CMTime(value: CMTimeValue(i), timescale: 30)), at: Double(i) / 30, wait: true)
        }
        try await writer.finish()
        #expect(writer.droppedBuffers == 0)
        #expect(writer.lastVideoTime.map { abs($0 - 29.0 / 30) < 0.001 } == true)
    }

    /// Đường ghi thật của RecordingSession: thời gian thực, màn hình tĩnh (hết video sau 1 giây) mà tiếng vẫn chạy.
    @Test func realTimeStaticScreenKeepsAudio() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try IntermediateWriter(config: WriterConfig(url: url, width: 320, height: 240, fps: 30, videoBitrate: 500_000,
                                                                 hasMic: true, fragmentSeconds: 1, realTime: true))
        try writer.start()
        let chunk = 1_600
        for i in 0..<90 {
            let t = Double(i) / 30
            if t < 1.0 {
                writer.appendVideo(Synthetic.videoFrame(pts: CMTime(value: CMTimeValue(i), timescale: 30), shade: UInt8(i)), at: t)
                writer.fillAudio(to: t - 0.5, ifBehindBy: 0.5)
            }
            writer.appendAudio(Synthetic.sine(440, startFrame: i * chunk, frames: chunk), track: .system, at: t)
            writer.appendAudio(Synthetic.sine(880, startFrame: i * chunk, frames: chunk), track: .mic, at: t)
            try await Task.sleep(for: .milliseconds(33))
        }
        try await writer.finish()
        #expect(writer.droppedBuffers == 0)
        let asset = AVURLAsset(url: url)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        #expect(audio.count == 2)
        for track in audio {
            let d = try await track.load(.timeRange).duration.seconds
                #expect(d > 2.9)
        }
        let total = try await asset.load(.duration).seconds
        #expect(total > 2.9)
    }

    /// M5: finish lấp tiếng tới hết phiên (max của video và các track tiếng), không chỉ tới khung hình cuối.
    @Test func finishFillsAudioToSessionEnd() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try IntermediateWriter(config: WriterConfig(url: url, width: 320, height: 240, fps: 30, videoBitrate: 500_000,
                                                                 hasMic: true, fragmentSeconds: 1, realTime: true))
        try writer.start()
        let chunk = 1_600
        for i in 0..<90 {
            let t = Double(i) / 30
            if t < 1.0 {
                writer.appendVideo(Synthetic.videoFrame(pts: CMTime(value: CMTimeValue(i), timescale: 30), shade: UInt8(i)), at: t)
                writer.fillAudio(to: t - 0.5, ifBehindBy: 0.5)
            }
            writer.appendAudio(Synthetic.sine(440, startFrame: i * chunk, frames: chunk), track: .system, at: t)
            if t < 1.5 { writer.appendAudio(Synthetic.sine(880, startFrame: i * chunk, frames: chunk), track: .mic, at: t) }
            try await Task.sleep(for: .milliseconds(33))
        }
        try await writer.finish()
        #expect(writer.droppedBuffers == 0)
        let audio = try await AVURLAsset(url: url).loadTracks(withMediaType: .audio)
        #expect(audio.count == 2)
        for track in audio {
            let d = try await track.load(.timeRange).duration.seconds
            #expect(d > 2.95, "audio track only \(d) s")
        }
    }

    /// I4: buffer chạy trước quá 30 ms bị cắt phần dư ở đầu, phần còn lại vẫn vào file.
    @Test func audioRunningAheadIsTrimmedNotDropped() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try IntermediateWriter(config: WriterConfig(url: url, width: 320, height: 240, fps: 30, videoBitrate: 500_000,
                                                                 hasMic: false, fragmentSeconds: 1, realTime: true))
        try writer.start()
        #expect(writer.appendVideo(Synthetic.videoFrame(pts: .zero), at: 0, wait: true))
        #expect(writer.appendAudio(Synthetic.sine(440, startFrame: 0, frames: 4_800), track: .system, at: 0, wait: true))
        // next = 4.800, target = 2.400: bỏ 2.400 khung đầu, ghi 600 khung còn lại.
        #expect(writer.appendAudio(Synthetic.sine(440, startFrame: 2_400, frames: 3_000), track: .system, at: 0.05, wait: true))
        #expect(writer.droppedBuffers == 0)
        try await writer.finish()
        let track = try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .audio).first)
        let d = try await track.load(.timeRange).duration.seconds
        #expect(abs(d - 5_400.0 / 48_000) < 0.03)
    }

    @Test func regressedVideoTimeIsDropped() async throws {
        let url = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try IntermediateWriter(config: WriterConfig(url: url, width: 320, height: 240, fps: 30, videoBitrate: 500_000,
                                                                 hasMic: false, realTime: false))
        try writer.start()
        func frame(_ i: Int) -> CMSampleBuffer { Synthetic.videoFrame(pts: CMTime(value: CMTimeValue(i), timescale: 30)) }
        #expect(writer.appendVideo(frame(0), at: 0, wait: true))
        #expect(writer.appendVideo(frame(1), at: 1.0 / 30, wait: true))
        #expect(!writer.appendVideo(frame(2), at: 1.0 / 30, wait: true))
        #expect(!writer.appendVideo(frame(3), at: 0, wait: true))
        #expect(writer.appendVideo(frame(4), at: 2.0 / 30, wait: true))
        #expect(writer.droppedBuffers == 2)
        #expect(writer.failure == nil)
        try await writer.finish()
        #expect(writer.failure == nil)
    }
}
