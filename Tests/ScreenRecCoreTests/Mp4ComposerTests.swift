import AVFoundation
import Foundation
import Testing
@testable import ScreenRecCore

@Suite(.enabled(if: Env.hasVideoEncoder, "cần bộ mã hóa H.264"))
struct Mp4ComposerTests {
    @Test func mp4HasOneAacTrackMixingSystemAndMic() async throws {
        let mov = Synthetic.tempURL("mov")
        let mp4 = Synthetic.tempURL("mp4")
        defer { [mov, mp4].forEach { try? FileManager.default.removeItem(at: $0) } }
        try await Synthetic.writeIntermediate(to: mov, seconds: 3)

        var last = 0.0
        try await Mp4Composer.compose(input: mov, output: mp4) { last = $0 }
        #expect(last == 1)

        let asset = AVURLAsset(url: mp4)
        #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        #expect(audio.count == 1)
        let desc = try #require(try await audio[0].load(.formatDescriptions).first)
        #expect(CMFormatDescriptionGetMediaSubType(desc) == kAudioFormatMPEG4AAC)

        let left = try await Synthetic.readLeft(mp4)
        let middle = left[48_000..<96_000]
        let noise = Synthetic.power(middle, freq: 660)
        #expect(Synthetic.power(middle, freq: 440) > 100 * noise)
        #expect(Synthetic.power(middle, freq: 880) > 100 * noise)
    }

    @Test func readerSeparatesTracks() async throws {
        let mov = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: mov) }
        try await Synthetic.writeIntermediate(to: mov, seconds: 2)
        let system = try await Synthetic.readLeft(mov, tracks: [0])[24_000..<72_000]
        #expect(Synthetic.power(system, freq: 440) > 100 * Synthetic.power(system, freq: 880))
        let mic = try await Synthetic.readLeft(mov, tracks: [1])[24_000..<72_000]
        #expect(Synthetic.power(mic, freq: 880) > 100 * Synthetic.power(mic, freq: 440))
    }

    @Test func mutedMicIsSilentInMicTrack() async throws {
        let mov = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: mov) }
        try await Synthetic.writeIntermediate(to: mov, seconds: 3, micMuted: 1.0..<2.0)
        let mic = try await Synthetic.readLeft(mov, tracks: [1])
        #expect(Synthetic.rms(mic[9_600..<38_400]) > 0.1)    // 0,2 đến 0,8 giây
        #expect(Synthetic.rms(mic[57_600..<86_400]) < 0.01)  // 1,2 đến 1,8 giây
    }

    @Test func videoOnlyInputGetsSilentAacTrack() async throws {
        let mov = Synthetic.tempURL("mov")
        let mp4 = Synthetic.tempURL("mp4")
        defer { [mov, mp4].forEach { try? FileManager.default.removeItem(at: $0) } }

        let writer = try AVAssetWriter(outputURL: mov, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 240,
        ])
        input.expectsMediaDataInRealTime = false
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for i in 0..<60 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            let frame = Synthetic.videoFrame(pts: CMTime(value: CMTimeValue(i), timescale: 30), shade: UInt8(i))
            #expect(input.append(frame))
        }
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)

        try await Mp4Composer.compose(input: mov, output: mp4) { _ in }

        let asset = AVURLAsset(url: mp4)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        #expect(audio.count == 1)
        let desc = try #require(try await audio[0].load(.formatDescriptions).first)
        #expect(CMFormatDescriptionGetMediaSubType(desc) == kAudioFormatMPEG4AAC)
        let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let vDur = try await video.load(.timeRange).duration.seconds
        let aDur = try await audio[0].load(.timeRange).duration.seconds
        #expect(abs(aDur - vDur) < 0.1)
        let left = try await Synthetic.readLeft(mp4)
        #expect(!left.isEmpty)
        #expect(Synthetic.rms(left[0..<left.count]) < 0.001)
    }
}
