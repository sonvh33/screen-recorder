import AudioToolbox
import CoreMedia
import Foundation

public enum PCMError: Error, Equatable {
    case unsupportedFormat
    case empty
    case status(OSStatus)
}

/// Định dạng Float32 LPCM. ScreenCaptureKit gửi dạng không xen kẽ (mỗi kênh một vùng nhớ).
public struct PCMFormat: Equatable, Sendable {
    public var sampleRate: Double
    public var channels: Int
    public var interleaved: Bool

    public static let canonical = PCMFormat(sampleRate: 48_000, channels: 2, interleaved: true)

    public init(sampleRate: Double, channels: Int, interleaved: Bool) {
        self.sampleRate = sampleRate
        self.channels = channels
        self.interleaved = interleaved
    }

    public init?(_ desc: CMFormatDescription) {
        guard let p = CMAudioFormatDescriptionGetStreamBasicDescription(desc) else { return nil }
        let a = p.pointee
        guard a.mFormatID == kAudioFormatLinearPCM,
              a.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              a.mBitsPerChannel == 32 else { return nil }
        self.init(sampleRate: a.mSampleRate,
                  channels: Int(a.mChannelsPerFrame),
                  interleaved: a.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0)
    }

    public var streamDescription: AudioStreamBasicDescription {
        let bytesPerFrame = UInt32(interleaved ? 4 * channels : 4)
        var flags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked
        if !interleaved { flags |= kAudioFormatFlagIsNonInterleaved }
        return AudioStreamBasicDescription(
            mSampleRate: sampleRate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: flags,
            mBytesPerPacket: bytesPerFrame, mFramesPerPacket: 1, mBytesPerFrame: bytesPerFrame,
            mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0)
    }
}

public enum AudioBufferFactory {
    /// Tạo buffer tiếng. `sample(frame, channel)` trả giá trị từng mẫu.
    public static func make(format: PCMFormat, start: CMTime, frames: Int, sample: (Int, Int) -> Float) throws -> CMSampleBuffer {
        var values = [Float](repeating: 0, count: frames * format.channels)
        for f in 0..<frames {
            for c in 0..<format.channels {
                values[index(format, frames, f, c)] = sample(f, c)
            }
        }
        return try build(format: format, start: start, frames: frames, values: values)
    }

    /// Tạo buffer từ mảng mẫu xen kẽ (L R L R ...).
    public static func make(format: PCMFormat, start: CMTime, interleaved samples: [Float]) throws -> CMSampleBuffer {
        let frames = samples.count / format.channels
        if format.interleaved { return try build(format: format, start: start, frames: frames, values: samples) }
        return try make(format: format, start: start, frames: frames) { f, c in samples[f * format.channels + c] }
    }

    public static func silence(format: PCMFormat, start: CMTime, frames: Int) throws -> CMSampleBuffer {
        try build(format: format, start: start, frames: frames, values: [Float](repeating: 0, count: frames * format.channels))
    }

    /// Chia khoảng mẫu `frames` thành các buffer im lặng tối đa 1 giây để không giữ cả khoảng dài trong bộ nhớ.
    public static func forEachSilenceChunk(format: PCMFormat, frames: Range<Int64>, _ body: (CMSampleBuffer) throws -> Void) throws {
        let chunk = Int64(format.sampleRate)
        var frame = frames.lowerBound
        while frame < frames.upperBound {
            let n = min(chunk, frames.upperBound - frame)
            try body(silence(format: format, start: CMTime(value: frame, timescale: CMTimeScale(format.sampleRate)), frames: Int(n)))
            frame += n
        }
    }

    private static func index(_ format: PCMFormat, _ frames: Int, _ f: Int, _ c: Int) -> Int {
        format.interleaved ? f * format.channels + c : c * frames + f
    }

    private static func build(format: PCMFormat, start: CMTime, frames: Int, values: [Float]) throws -> CMSampleBuffer {
        guard frames > 0, !values.isEmpty else { throw PCMError.empty }
        var asbd = format.streamDescription
        var desc: CMAudioFormatDescription?
        var st = CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &asbd, layoutSize: 0, layout: nil,
                                                magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &desc)
        guard st == noErr, let desc else { throw PCMError.status(st) }
        let bytes = values.count * MemoryLayout<Float>.size
        var block: CMBlockBuffer?
        st = CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: bytes,
                                                blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
                                                dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard st == kCMBlockBufferNoErr, let block else { throw PCMError.status(st) }
        st = values.withUnsafeBytes { raw in
            CMBlockBufferReplaceDataBytes(with: raw.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes)
        }
        guard st == kCMBlockBufferNoErr else { throw PCMError.status(st) }
        var sb: CMSampleBuffer?
        st = CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: kCFAllocatorDefault, dataBuffer: block,
                                                                  formatDescription: desc, sampleCount: frames,
                                                                  presentationTimeStamp: start, packetDescriptions: nil,
                                                                  sampleBufferOut: &sb)
        guard st == noErr, let sb else { throw PCMError.status(st) }
        return sb
    }
}

public enum AudioBufferReader {
    /// Đọc buffer Float32 thành từng kênh.
    public static func planes(_ sb: CMSampleBuffer) throws -> (format: PCMFormat, planes: [[Float]]) {
        guard let desc = CMSampleBufferGetFormatDescription(sb), let fmt = PCMFormat(desc) else { throw PCMError.unsupportedFormat }
        let frames = CMSampleBufferGetNumSamples(sb)
        var needed = 0
        var st = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sb, bufferListSizeNeededOut: &needed, bufferListOut: nil, bufferListSize: 0,
            blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, blockBufferOut: nil)
        guard st == noErr else { throw PCMError.status(st) }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: needed, alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        let listPointer = raw.bindMemory(to: AudioBufferList.self, capacity: 1)
        var block: CMBlockBuffer?
        st = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sb, bufferListSizeNeededOut: nil, bufferListOut: listPointer, bufferListSize: needed,
            blockBufferAllocator: nil, blockBufferMemoryAllocator: nil,
            flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment, blockBufferOut: &block)
        guard st == noErr else { throw PCMError.status(st) }
        return withExtendedLifetime(block) {
            let list = UnsafeMutableAudioBufferListPointer(listPointer)
            var planes = [[Float]](repeating: [], count: fmt.channels)
            if fmt.interleaved {
                guard let data = list[0].mData else { return (fmt, planes) }
                let p = data.assumingMemoryBound(to: Float.self)
                for c in 0..<fmt.channels {
                    planes[c] = (0..<frames).map { p[$0 * fmt.channels + c] }
                }
            } else {
                for c in 0..<min(fmt.channels, list.count) {
                    guard let data = list[c].mData else { continue }
                    planes[c] = Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: frames))
                }
            }
            return (fmt, planes)
        }
    }
}
