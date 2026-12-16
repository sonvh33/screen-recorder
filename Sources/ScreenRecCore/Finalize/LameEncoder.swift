import CLame
import Foundation

public enum LameError: Error, Equatable {
    case initFailed
    case encodeFailed(Int32)
}

/// Bọc LAME: mã hóa PCM Float32 xen kẽ thành mp3 CBR.
public final class LameEncoder {
    private let gf: OpaquePointer
    public let channels: Int

    public init(sampleRate: Int32 = 48_000, channels: Int32 = 2, bitrateKbps: Int32 = 192) throws {
        guard channels == 1 || channels == 2 else { throw LameError.initFailed }
        guard let gf = lame_init() else { throw LameError.initFailed }
        lame_set_in_samplerate(gf, sampleRate)
        lame_set_out_samplerate(gf, sampleRate)
        lame_set_num_channels(gf, channels)
        lame_set_mode(gf, channels == 1 ? MONO : JOINT_STEREO)
        lame_set_VBR(gf, vbr_off)
        lame_set_brate(gf, bitrateKbps)
        lame_set_quality(gf, 5)
        lame_set_write_id3tag_automatic(gf, 0)
        guard lame_init_params(gf) >= 0 else {
            lame_close(gf)
            throw LameError.initFailed
        }
        self.gf = gf
        self.channels = Int(channels)
    }

    deinit { lame_close(gf) }

    public func encode(interleaved samples: UnsafeBufferPointer<Float>) throws -> Data {
        let frames = samples.count / channels
        guard frames > 0 else { return Data() }
        let capacity = Int(1.25 * Double(frames)) + 7200
        var out = [UInt8](repeating: 0, count: capacity)
        let n = out.withUnsafeMutableBufferPointer { buf in
            if channels == 1 {
                return lame_encode_buffer_ieee_float(gf, samples.baseAddress, samples.baseAddress, Int32(frames), buf.baseAddress, Int32(capacity))
            }
            return lame_encode_buffer_interleaved_ieee_float(gf, samples.baseAddress, Int32(frames), buf.baseAddress, Int32(capacity))
        }
        guard n >= 0 else { throw LameError.encodeFailed(n) }
        return Data(out.prefix(Int(n)))
    }

    public func flush() throws -> Data {
        var out = [UInt8](repeating: 0, count: 7200)
        let n = out.withUnsafeMutableBufferPointer { lame_encode_flush(gf, $0.baseAddress, 7200) }
        guard n >= 0 else { throw LameError.encodeFailed(n) }
        return Data(out.prefix(Int(n)))
    }

    /// Khung Xing/LAME. Ghi đè lên đầu file sau khi flush để trình phát biết độ dài chính xác.
    public func lameTagFrame() -> Data {
        var out = [UInt8](repeating: 0, count: 2880)
        let n = out.withUnsafeMutableBufferPointer { lame_get_lametag_frame(gf, $0.baseAddress, 2880) }
        return Data(out.prefix(n))
    }
}
