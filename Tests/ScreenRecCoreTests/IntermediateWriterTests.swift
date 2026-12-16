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
}
