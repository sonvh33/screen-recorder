import AVFoundation
import CoreMedia

public struct WriterConfig: Sendable {
    public var url: URL
    public var width: Int
    public var height: Int
    public var fps: Int
    public var videoBitrate: Int
    public var hasMic: Bool
    public var fragmentSeconds: Double
    public var realTime: Bool

    public init(url: URL, width: Int, height: Int, fps: Int, videoBitrate: Int, hasMic: Bool,
                fragmentSeconds: Double = 5, realTime: Bool = true) {
        self.url = url
        self.width = width
        self.height = height
        self.fps = fps
        self.videoBitrate = videoBitrate
        self.hasMic = hasMic
        self.fragmentSeconds = fragmentSeconds
        self.realTime = realTime
    }
}

public enum WriterError: Error {
    case cannotCreate(Error)
    case cannotAddInput
    case cannotStart(Error?)
    case finishFailed(Error?)
}

/// Ghi file .mov phân mảnh trong lúc ghi (D7, NFR-05): video H.264, track 0 tiếng hệ thống, track 1 tiếng mic.
/// Không thread-safe: mọi lời gọi phải từ cùng một hàng đợi nối tiếp.
public final class IntermediateWriter {
    public let config: WriterConfig
    public private(set) var droppedBuffers = 0
    public private(set) var lastVideoTime: Double?

    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let audioTracks: [MediaTrack]
    private var audioInputs: [MediaTrack: AVAssetWriterInput] = [:]
    private var normalizers: [MediaTrack: AudioNormalizer] = [:]
    private var cursors: [MediaTrack: AudioCursor] = [:]
    private var sessionEnd = CMTime.zero
    private var lastVideoPTS: CMTime?

    /// Khác nil khi AVAssetWriter đã hỏng giữa chừng (ổ đĩa đầy, mất thư mục...). RecordingSession dùng để phát hiện writer chết.
    public var failure: Error? { writer.status == .failed ? (writer.error ?? WriterError.finishFailed(nil)) : nil }

    public static func aacSettings(channels: Int = 2, bitrate: Int = 192_000) -> [String: Any] {
        [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: channels, AVEncoderBitRateKey: bitrate]
    }

    public init(config: WriterConfig) throws {
        self.config = config
        do {
            writer = try AVAssetWriter(outputURL: config.url, fileType: .mov)
        } catch {
            throw WriterError.cannotCreate(error)
        }
        writer.movieFragmentInterval = CMTime(seconds: config.fragmentSeconds, preferredTimescale: 600)
        video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: config.width,
            AVVideoHeightKey: config.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: config.videoBitrate,
                AVVideoExpectedSourceFrameRateKey: config.fps,
                AVVideoMaxKeyFrameIntervalKey: config.fps * 2,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ] as [String: Any],
            // M9: gắn nhãn BT.709 khớp với colorMatrix của ScreenCaptureKit, để màu không lệch khi phát.
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ])
        video.expectsMediaDataInRealTime = config.realTime
        guard writer.canAdd(video) else { throw WriterError.cannotAddInput }
        writer.add(video)
        audioTracks = config.hasMic ? [.system, .mic] : [.system]
        for track in audioTracks {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: Self.aacSettings())
            input.expectsMediaDataInRealTime = config.realTime
            guard writer.canAdd(input) else { throw WriterError.cannotAddInput }
            writer.add(input)
            audioInputs[track] = input
            normalizers[track] = AudioNormalizer()
            cursors[track] = AudioCursor(sampleRate: AudioNormalizer.sampleRate)
        }
    }

    public func start() throws {
        guard writer.startWriting() else { throw WriterError.cannotStart(writer.error) }
        writer.startSession(atSourceTime: .zero)
    }

    @discardableResult
    public func appendVideo(_ sb: CMSampleBuffer, at fileTime: Double, wait: Bool = false) -> Bool {
        let pts = CMTime(seconds: fileTime, preferredTimescale: 600)
        // PTS lặp hoặc lùi làm writer hỏng hẳn, nên bỏ khung đó.
        if let last = lastVideoPTS, pts <= last {
            droppedBuffers += 1
            return false
        }
        guard let copy = SampleRetimer.retime(sb, to: pts) else {
            droppedBuffers += 1
            return false
        }
        let ok = append(copy, to: video, wait: wait)
        if ok {
            lastVideoPTS = pts
            lastVideoTime = fileTime
            extendEnd(pts + CMTime(value: 1, timescale: CMTimeScale(config.fps)))
        }
        return ok
    }

    @discardableResult
    public func appendAudio(_ sb: CMSampleBuffer, track: MediaTrack, at fileTime: Double, silence: Bool = false, wait: Bool = false) -> Bool {
        guard let input = audioInputs[track], let normalizer = normalizers[track], var cursor = cursors[track] else { return false }
        guard var samples = try? normalizer.normalize(sb), !samples.isEmpty else {
            droppedBuffers += 1
            return false
        }
        if silence { samples = [Float](repeating: 0, count: samples.count) }
        // Con trỏ chỉ được ghi lại khi buffer đã vào writer, để lần sau đặt tiếp liền mạch.
        let placement = cursor.place(fileTime: fileTime, frames: samples.count / 2)
        guard case let .place(start, gap, skip) = placement else {
            droppedBuffers += 1
            return false
        }
        // Chạy trước quá dung sai: bỏ phần dư ở đầu buffer (I4).
        if skip > 0 { samples = Array(samples[(skip * 2)...]) }
        guard let buffer = try? AudioBufferFactory.make(format: .canonical, start: CMTime(value: start, timescale: 48_000), interleaved: samples)
        else {
            droppedBuffers += 1
            return false
        }
        if let gap { appendSilence(gap, to: input, wait: wait) }
        guard append(buffer, to: input, wait: wait) else { return false }
        cursors[track] = cursor
        return true
    }

    /// Lấp im lặng cho mọi track tiếng tới `time` nếu track tụt sau quá `behind` giây.
    /// Gọi sau mỗi khung hình (behind 0,5, time = video - 0,5) để AVAssetWriter không nghẽn khi một track ngừng gửi dữ liệu.
    public func fillAudio(to time: Double, ifBehindBy behind: Double, wait: Bool = false) {
        for track in audioTracks {
            guard let input = audioInputs[track], var cursor = cursors[track] else { continue }
            if let gap = cursor.fill(to: time, ifBehindBy: behind) { appendSilence(gap, to: input, wait: wait) }
            cursors[track] = cursor
        }
    }

    /// Hủy ghi và xóa file đầu ra (start() của engine lỗi). Gọi một lần, không gọi sau finish().
    public func cancel() {
        guard writer.status == .writing || writer.status == .unknown else {
            if writer.status == .failed { try? FileManager.default.removeItem(at: config.url) }
            return
        }
        writer.cancelWriting()
    }

    public func finish() async throws {
        guard writer.status == .writing else { throw WriterError.finishFailed(writer.error) }
        // BR-11: mọi track tiếng dài tới hết phiên (khung hình cuối hoặc track tiếng dài nhất), kể cả khi máy im lặng suốt buổi (M5).
        let videoEnd = lastVideoTime.map { $0 + 1 / Double(config.fps) } ?? 0
        let audioEnd = cursors.values.map { Double($0.nextFrame) / AudioNormalizer.sampleRate }.max() ?? 0
        let end = max(videoEnd, audioEnd)
        if end > 0 { fillAudio(to: end, ifBehindBy: 0, wait: true) }
        video.markAsFinished()
        audioInputs.values.forEach { $0.markAsFinished() }
        writer.endSession(atSourceTime: sessionEnd)
        await writer.finishWriting()
        guard writer.status == .completed else { throw WriterError.finishFailed(writer.error) }
    }

    private func appendSilence(_ frames: Range<Int64>, to input: AVAssetWriterInput, wait: Bool) {
        do {
            try AudioBufferFactory.forEachSilenceChunk(format: .canonical, frames: frames) { chunk in
                _ = append(chunk, to: input, wait: wait)
            }
        } catch {
            droppedBuffers += 1
        }
    }

    private func append(_ sb: CMSampleBuffer, to input: AVAssetWriterInput, wait: Bool) -> Bool {
        if wait {
            let deadline = Date().addingTimeInterval(5)
            while !input.isReadyForMoreMediaData && writer.status == .writing && Date() < deadline {
                Thread.sleep(forTimeInterval: 0.002)
            }
        }
        guard writer.status == .writing, input.isReadyForMoreMediaData, input.append(sb) else {
            droppedBuffers += 1
            return false
        }
        let end = CMSampleBufferGetPresentationTimeStamp(sb) + CMSampleBufferGetDuration(sb)
        if end.isNumeric { extendEnd(end) }
        return true
    }

    private func extendEnd(_ t: CMTime) {
        if t > sessionEnd { sessionEnd = t }
    }
}

enum SampleRetimer {
    /// Bản sao của buffer với PTS mới, giữ nguyên dữ liệu và attachment.
    static func retime(_ sb: CMSampleBuffer, to pts: CMTime) -> CMSampleBuffer? {
        var count: CMItemCount = 0
        guard CMSampleBufferGetSampleTimingInfoArray(sb, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count) == noErr, count > 0
        else { return nil }
        var infos = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: count)
        guard CMSampleBufferGetSampleTimingInfoArray(sb, entryCount: count, arrayToFill: &infos, entriesNeededOut: &count) == noErr
        else { return nil }
        let delta = CMTimeSubtract(pts, infos[0].presentationTimeStamp)
        for i in infos.indices {
            infos[i].presentationTimeStamp = CMTimeAdd(infos[i].presentationTimeStamp, delta)
            if infos[i].decodeTimeStamp.isValid { infos[i].decodeTimeStamp = CMTimeAdd(infos[i].decodeTimeStamp, delta) }
        }
        var out: CMSampleBuffer?
        guard CMSampleBufferCreateCopyWithNewTiming(allocator: kCFAllocatorDefault, sampleBuffer: sb, sampleTimingEntryCount: count,
                                                    sampleTimingArray: &infos, sampleBufferOut: &out) == noErr
        else { return nil }
        return out
    }
}
