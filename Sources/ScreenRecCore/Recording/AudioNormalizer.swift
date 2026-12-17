import AVFoundation
import CoreMedia

public enum NormalizeError: Error { case convertFailed }

/// Chuẩn hóa mọi buffer tiếng về Float32 stereo xen kẽ 48 kHz, để mỗi track của file trung gian chỉ có một định dạng
/// và đoạn im lặng chèn vào luôn khớp định dạng.
public final class AudioNormalizer {
    public static let sampleRate: Double = 48_000

    private var converter: AVAudioConverter?
    private var converterRate: Double = 0

    public init() {}

    public func normalize(_ sb: CMSampleBuffer) throws -> [Float] {
        let (format, planes) = try AudioBufferReader.planes(sb)
        let stereo = Self.toStereo(planes)
        if format.sampleRate == Self.sampleRate { return Self.interleave(stereo) }
        return try resample(stereo, from: format.sampleRate)
    }

    static func toStereo(_ planes: [[Float]]) -> [[Float]] {
        switch planes.count {
        case 0: return [[], []]
        case 1: return [planes[0], planes[0]]
        default: return [planes[0], planes[1]]
        }
    }

    static func interleave(_ s: [[Float]]) -> [Float] {
        let n = min(s[0].count, s[1].count)
        var out = [Float](repeating: 0, count: n * 2)
        for i in 0..<n {
            out[2 * i] = s[0][i]
            out[2 * i + 1] = s[1][i]
        }
        return out
    }

    func resample(_ stereo: [[Float]], from rate: Double) throws -> [Float] {
        guard let inFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 2, interleaved: false),
              let outFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate, channels: 2, interleaved: false)
        else { throw NormalizeError.convertFailed }
        if converter == nil || converterRate != rate {
            converter = AVAudioConverter(from: inFmt, to: outFmt)
            converterRate = rate
        }
        guard let converter else { throw NormalizeError.convertFailed }
        let frames = min(stereo[0].count, stereo[1].count)
        guard frames > 0 else { return [] }
        guard let input = AVAudioPCMBuffer(pcmFormat: inFmt, frameCapacity: AVAudioFrameCount(frames)) else { throw NormalizeError.convertFailed }
        input.frameLength = AVAudioFrameCount(frames)
        for c in 0..<2 {
            stereo[c].withUnsafeBufferPointer { input.floatChannelData![c].update(from: $0.baseAddress!, count: frames) }
        }
        let capacity = AVAudioFrameCount(Double(frames) * Self.sampleRate / rate) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: outFmt, frameCapacity: capacity) else { throw NormalizeError.convertFailed }
        var fed = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            if fed {
                outStatus.pointee = .noDataNow
                return nil
            }
            fed = true
            outStatus.pointee = .haveData
            return input
        }
        guard status != .error else { throw error ?? NormalizeError.convertFailed }
        let n = Int(output.frameLength)
        let l = output.floatChannelData![0]
        let r = output.floatChannelData![1]
        var out = [Float](repeating: 0, count: n * 2)
        for i in 0..<n {
            out[2 * i] = l[i]
            out[2 * i + 1] = r[i]
        }
        return out
    }
}
