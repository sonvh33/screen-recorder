import CoreMedia
import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct AudioNormalizerTests {
    @Test func monoIsDuplicatedToStereo() throws {
        let sb = try AudioBufferFactory.make(format: PCMFormat(sampleRate: 48_000, channels: 1, interleaved: false), start: .zero, frames: 3) { f, _ in Float(f) }
        #expect(try AudioNormalizer().normalize(sb) == [0, 0, 1, 1, 2, 2])
    }

    @Test func interleavedMonoMicIsDuplicatedToStereo() throws {
        let sb = try AudioBufferFactory.make(format: PCMFormat(sampleRate: 48_000, channels: 1, interleaved: true), start: .zero, frames: 3) { f, _ in Float(f) }
        #expect(try AudioNormalizer().normalize(sb) == [0, 0, 1, 1, 2, 2])
    }

    @Test func nonInterleavedStereoIsInterleaved() throws {
        let sb = try AudioBufferFactory.make(format: PCMFormat(sampleRate: 48_000, channels: 2, interleaved: false), start: .zero, frames: 2) { f, c in Float(f * 10 + c) }
        #expect(try AudioNormalizer().normalize(sb) == [0, 1, 10, 11])
    }

    @Test func unequalPlanesDoNotCrashInterleave() {
        #expect(AudioNormalizer.interleave([[1, 2], []]) == [])
    }

    @Test func unequalPlanesDoNotCrashResample() throws {
        let n = AudioNormalizer()
        #expect(try n.resample([[0.1, 0.2, 0.3], []], from: 24_000) == [])
        let out = try n.resample([[Float](repeating: 0.1, count: 2_400), [Float](repeating: 0.1, count: 1_200)], from: 24_000)
        #expect(out.count > 0 && out.count % 2 == 0)
        #expect(out.count / 2 < 2_700)
    }

    @Test func resamplerKeepsStateAcrossBuffers() throws {
        let normalizer = AudioNormalizer()
        var left: [Float] = []
        for i in 0..<10 {
            let sb = try AudioBufferFactory.make(format: PCMFormat(sampleRate: 24_000, channels: 1, interleaved: false),
                                                 start: CMTime(value: CMTimeValue(i * 2_400), timescale: 24_000), frames: 2_400) { f, _ in
                Float(0.5 * sin(2 * Double.pi * 440 * Double(i * 2_400 + f) / 24_000))
            }
            let out = try normalizer.normalize(sb)
            left += stride(from: 0, to: out.count, by: 2).map { out[$0] }
        }
        let body = Array(left.dropFirst(200))
        let maxStep = zip(body, body.dropFirst()).map { abs($1 - $0) }.max() ?? 1
        // Sine 440 Hz, biên độ 0,5, 48 kHz: bước lớn nhất khoảng 0,03. Converter tạo mới mỗi buffer sinh nhảy ở biên.
        #expect(maxStep < 0.06)
    }

    @Test func otherSampleRatesAreResampled() throws {
        let normalizer = AudioNormalizer()
        var total = 0
        for i in 0..<10 {
            let sb = try AudioBufferFactory.make(format: PCMFormat(sampleRate: 24_000, channels: 1, interleaved: false),
                                                 start: CMTime(value: CMTimeValue(i * 2_400), timescale: 24_000), frames: 2_400) { f, _ in
                Float(0.5 * sin(2 * Double.pi * 440 * Double(i * 2_400 + f) / 24_000))
            }
            total += try normalizer.normalize(sb).count / 2
        }
        // 1 giây ở 24 kHz thành khoảng 48.000 mẫu ở 48 kHz (bộ đổi giữ lại vài mẫu đầu).
        #expect(total > 47_000 && total <= 48_100)
    }
}

@Suite struct AudioCursorTests {
    @Test func defaultToleranceIsThirtyMilliseconds() {
        #expect(AudioCursor(sampleRate: 48_000).tolerance == 0.03)
    }

    @Test func contiguousWithinTolerance() {
        var c = AudioCursor(sampleRate: 48_000)
        #expect(c.place(fileTime: 0, frames: 480) == .place(start: 0, silence: nil))
        #expect(c.place(fileTime: 0.0105, frames: 480) == .place(start: 480, silence: nil))
        #expect(c.place(fileTime: 0.045, frames: 480) == .place(start: 960, silence: nil))  // trễ 25 ms: chưa sửa
        #expect(c.nextFrame == 1_440)
    }

    @Test func gapOverToleranceIsFilledWithExactSilence() {
        var c = AudioCursor(sampleRate: 48_000)
        _ = c.place(fileTime: 0, frames: 480)
        #expect(c.place(fileTime: 0.05, frames: 480) == .place(start: 2_400, silence: 480..<2_400))
        #expect(c.place(fileTime: 0.55, frames: 480) == .place(start: 26_400, silence: 2_880..<26_400))
        #expect(c.nextFrame == 26_880)
    }

    /// Chạy trước quá dung sai thì chỉ bỏ phần dư ở đầu buffer, không bỏ cả buffer.
    @Test func runningAheadTrimsOnlyTheExcess() {
        var c = AudioCursor(sampleRate: 48_000)
        _ = c.place(fileTime: 0, frames: 4_800)
        // target 2.400, next 4.800: dư 2.400 khung (50 ms) > 1.440
        #expect(c.place(fileTime: 0.05, frames: 3_000) == .place(start: 4_800, silence: nil, skip: 2_400))
        #expect(c.nextFrame == 5_400)
    }

    @Test func runningAheadDropsBufferWhenExcessCoversIt() {
        var c = AudioCursor(sampleRate: 48_000)
        _ = c.place(fileTime: 0, frames: 24_480)
        #expect(c.place(fileTime: 0.2, frames: 480) == .drop)
        #expect(c.nextFrame == 24_480)
        // dư đúng bằng độ dài buffer cũng bỏ
        var d = AudioCursor(sampleRate: 48_000)
        _ = d.place(fileTime: 0, frames: 4_800)
        #expect(d.place(fileTime: 0.05, frames: 2_400) == .drop)
    }

    /// M7: thời gian không hữu hạn (NaN, vô cực) bị bỏ, con trỏ không đổi.
    @Test func nonFiniteTimesAreIgnored() {
        var c = AudioCursor(sampleRate: 48_000)
        _ = c.place(fileTime: 0, frames: 480)
        #expect(c.place(fileTime: .nan, frames: 480) == .drop)
        #expect(c.place(fileTime: .infinity, frames: 480) == .drop)
        #expect(c.fill(to: .nan) == nil)
        #expect(c.fill(to: .infinity) == nil)
        #expect(c.nextFrame == 480)
    }

    @Test func fillBehindVideoOnlyWhenFarBehind() {
        var c = AudioCursor(sampleRate: 48_000)
        #expect(c.fill(to: 0.4, ifBehindBy: 0.5) == nil)
        #expect(c.fill(to: 1.6, ifBehindBy: 0.5) == 0..<76_800)
        #expect(c.fill(to: 2.0) == 76_800..<96_000)
        #expect(c.fill(to: 2.0) == nil)
    }
}
