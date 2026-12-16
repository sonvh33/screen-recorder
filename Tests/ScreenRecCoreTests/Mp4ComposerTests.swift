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

/// I3: writer hỏng trong lúc một input đang chờ (không sẵn sàng) thì pump vẫn phải trả về, không treo mãi.
@Suite struct Mp4PumpWatchdogTests {
    final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        func set() { lock.lock(); value = true; lock.unlock() }
        var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
    }

    final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var total = 0
        func add(_ n: Int) { lock.lock(); total += n; lock.unlock() }
        var value: Int { lock.lock(); defer { lock.unlock() }; return total }
    }

    @Test func pumpReturnsWhenWriterDiesWhileInputIsNotReady() async throws {
        let out = Synthetic.tempURL("m4a")
        defer { try? FileManager.default.removeItem(at: out) }
        let writer = try AVAssetWriter(outputURL: out, fileType: .m4a)
        let fed = AVAssetWriterInput(mediaType: .audio, outputSettings: IntermediateWriter.aacSettings())
        let starved = AVAssetWriterInput(mediaType: .audio, outputSettings: IntermediateWriter.aacSettings())
        fed.expectsMediaDataInRealTime = false
        starved.expectsMediaDataInRealTime = false
        writer.add(fed)
        writer.add(starved)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)

        // `starved` không bao giờ có dữ liệu nên writer ngừng nhận `fed` để chờ xen kẽ.
        let silence = SilenceSource(duration: 600)
        let done = Flag()
        Task.detached {
            await Mp4Composer.pump(fed, writer: writer, next: { silence.next() }, queue: DispatchQueue(label: "test.pump")) { _ in }
            done.set()
        }
        for _ in 0..<200 where fed.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(200))
        #expect(!fed.isReadyForMoreMediaData)
        #expect(!done.isSet)

        writer.cancelWriting()
        for _ in 0..<300 where !done.isSet { try await Task.sleep(for: .milliseconds(10)) }
        #expect(done.isSet, "pump treo sau khi writer hỏng")
    }
}

/// copyNextSampleBuffer chặn luồng. Nếu chạy trên cooperative pool, nhiều lần đọc song song (mp3 song song, I8)
/// chiếm hết pool và AVAssetReader kẹt vĩnh viễn. PCMReader phải đọc trên luồng riêng.
@Suite(.enabled(if: Env.hasVideoEncoder, "cần bộ mã hóa H.264"))
struct PCMReaderConcurrencyTests {
    @Test func manyConcurrentReadsDoNotStarveThePool() async throws {
        let mov = Synthetic.tempURL("mov")
        defer { try? FileManager.default.removeItem(at: mov) }
        try await Synthetic.writeIntermediate(to: mov, seconds: 2)
        let width = ProcessInfo.processInfo.activeProcessorCount * 2
        let done = Mp4PumpWatchdogTests.Flag()
        let total = Mp4PumpWatchdogTests.Counter()
        Task.detached {
            await withTaskGroup(of: Int.self) { group in
                for _ in 0..<width {
                    group.addTask {
                        var frames = 0
                        try? await PCMReader.read(url: mov, trackIndices: nil) { frames += $0.count / 2 }
                        return frames
                    }
                }
                for await n in group { total.add(n) }
            }
            done.set()
        }
        for _ in 0..<3_000 where !done.isSet { try await Task.sleep(for: .milliseconds(10)) }
        #expect(done.isSet, "\(width) concurrent PCMReader reads did not finish in 30 s")
        #expect(total.value >= width * 95_000)
    }
}
