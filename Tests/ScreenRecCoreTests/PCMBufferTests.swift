import CoreMedia
import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct PCMBufferTests {
    @Test func interleavedRoundTrip() throws {
        let fmt = PCMFormat.canonical
        let sb = try AudioBufferFactory.make(format: fmt, start: CMTime(value: 480, timescale: 48_000), frames: 4) { f, c in Float(f * 10 + c) }
        #expect(CMSampleBufferGetNumSamples(sb) == 4)
        #expect(CMSampleBufferGetPresentationTimeStamp(sb) == CMTime(value: 480, timescale: 48_000))
        let (read, planes) = try AudioBufferReader.planes(sb)
        #expect(read == fmt)
        #expect(planes == [[0, 10, 20, 30], [1, 11, 21, 31]])
    }

    @Test func nonInterleavedRoundTripLikeScreenCaptureKit() throws {
        let fmt = PCMFormat(sampleRate: 48_000, channels: 2, interleaved: false)
        let sb = try AudioBufferFactory.make(format: fmt, start: .zero, frames: 3) { f, c in c == 0 ? Float(f) : Float(-f) }
        let (read, planes) = try AudioBufferReader.planes(sb)
        #expect(read == fmt)
        #expect(planes == [[0, 1, 2], [0, -1, -2]])
    }

    @Test func interleavedMonoRoundTripLikeBuiltInMic() throws {
        let fmt = PCMFormat(sampleRate: 48_000, channels: 1, interleaved: true)
        let sb = try AudioBufferFactory.make(format: fmt, start: .zero, frames: 4) { f, _ in Float(f) + 0.5 }
        let (read, planes) = try AudioBufferReader.planes(sb)
        #expect(read == fmt)
        #expect(planes == [[0.5, 1.5, 2.5, 3.5]])
    }

    @Test func makeFromInterleavedArray() throws {
        let sb = try AudioBufferFactory.make(format: .canonical, start: .zero, interleaved: [1, 2, 3, 4])
        let (_, planes) = try AudioBufferReader.planes(sb)
        #expect(planes == [[1, 3], [2, 4]])
    }

    @Test func formatFromDescription() throws {
        let sb = try AudioBufferFactory.silence(format: PCMFormat(sampleRate: 24_000, channels: 1, interleaved: false), start: .zero, frames: 10)
        let desc = try #require(CMSampleBufferGetFormatDescription(sb))
        #expect(PCMFormat(desc) == PCMFormat(sampleRate: 24_000, channels: 1, interleaved: false))
    }

    @Test func silenceChunksAreContiguousAndAtMostOneSecond() throws {
        var starts: [Int64] = []
        var sizes: [Int] = []
        try AudioBufferFactory.forEachSilenceChunk(format: .canonical, frames: 1_000..<121_000) { sb in
            starts.append(CMSampleBufferGetPresentationTimeStamp(sb).value)
            sizes.append(CMSampleBufferGetNumSamples(sb))
        }
        #expect(starts == [1_000, 49_000, 97_000])
        #expect(sizes == [48_000, 48_000, 24_000])
    }

    @Test func emptyBuffersThrowInsteadOfTrapping() {
        #expect(throws: PCMError.empty) { try AudioBufferFactory.silence(format: .canonical, start: .zero, frames: 0) }
        #expect(throws: PCMError.empty) { try AudioBufferFactory.make(format: .canonical, start: .zero, interleaved: []) }
        #expect(throws: PCMError.empty) { try AudioBufferFactory.make(format: .canonical, start: .zero, frames: 0) { _, _ in 0 } }
    }
}
