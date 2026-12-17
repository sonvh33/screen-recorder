import AVFoundation
import CoreMedia

/// Tạo mp4: hình lấy nguyên từ file trung gian (không mã hóa lại), tiếng là bản trộn mọi track, mã hóa AAC (D3, BR-11).
public enum Mp4Composer {
    public static func compose(input: URL, output: URL, lenient: Bool = false, progress report: @escaping (Double) -> Void) async throws {
        let progress = ProgressThrottle(report)
        progress(0)
        let asset = AVURLAsset(url: input)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else { throw MediaError.noVideo }
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        let duration = try await asset.load(.duration).seconds
        let videoFormat = try await videoTrack.load(.formatDescriptions).first

        try? FileManager.default.removeItem(at: output)
        let reader = try AVAssetReader(asset: asset)
        // Không bật shouldOptimizeForNetworkUse: nó viết lại cả file lần nữa và cần thêm một bản sao chỗ trống (I2c).
        let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)

        let videoOut = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: nil)
        videoOut.alwaysCopiesSampleData = false
        reader.add(videoOut)
        let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: videoFormat)
        videoIn.expectsMediaDataInRealTime = false
        writer.add(videoIn)

        let audioIn = AVAssetWriterInput(mediaType: .audio, outputSettings: IntermediateWriter.aacSettings())
        audioIn.expectsMediaDataInRealTime = false
        writer.add(audioIn)

        let nextAudio: () -> CMSampleBuffer?
        if audioTracks.isEmpty {
            // Phòng hờ BR-11: file trung gian không có track tiếng thì mp4 vẫn có track im lặng.
            let silence = SilenceSource(duration: duration)
            nextAudio = { silence.next() }
        } else {
            let audioOut = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: PCMReader.settings)
            audioOut.alwaysCopiesSampleData = false
            reader.add(audioOut)
            nextAudio = { audioOut.copyNextSampleBuffer() }
        }

        guard reader.startReading() else { throw MediaError.read(reader.error) }
        guard writer.startWriting() else { throw MediaError.write(writer.error) }
        writer.startSession(atSourceTime: .zero)

        async let videoDone: Void = pump(videoIn, writer: writer, next: { videoOut.copyNextSampleBuffer() },
                                         queue: DispatchQueue(label: "screenrec.mp4.video")) { _ in }
        async let audioDone: Void = pump(audioIn, writer: writer, next: nextAudio, queue: DispatchQueue(label: "screenrec.mp4.audio")) { t in
            if duration > 0 { progress(min(0.99, t / duration)) }
        }
        _ = await (videoDone, audioDone)

        if reader.status == .failed && !lenient {
            writer.cancelWriting()
            throw MediaError.read(reader.error)
        }
        await writer.finishWriting()
        guard writer.status == .completed else { throw MediaError.write(writer.error) }
        progress(1)
    }

    /// Đẩy buffer vào `input` tới khi hết dữ liệu hoặc writer hỏng. Trả về đúng một lần.
    /// requestMediaDataWhenReady không gọi lại nữa nếu writer hỏng lúc input đang chờ, nên có thêm một
    /// watchdog cùng hàng đợi hỏi `writer.status` mỗi 0,5 giây (I3).
    static func pump(_ input: AVAssetWriterInput, writer: AVAssetWriter, next: @escaping () -> CMSampleBuffer?, queue: DispatchQueue,
                     watchdogInterval: DispatchTimeInterval = .milliseconds(500),
                     onTime: @escaping (Double) -> Void) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            // Mọi biến dưới đây chỉ được đụng tới trên `queue` (cả khối cấp dữ liệu và watchdog đều chạy ở đó).
            var finished = false
            let watchdog = DispatchSource.makeTimerSource(queue: queue)
            func finish() {
                guard !finished else { return }
                finished = true
                watchdog.cancel()
                input.markAsFinished()
                cont.resume()
            }
            watchdog.schedule(deadline: .now() + watchdogInterval, repeating: watchdogInterval)
            watchdog.setEventHandler {
                if writer.status == .failed || writer.status == .cancelled { finish() }
            }
            watchdog.resume()
            input.requestMediaDataWhenReady(on: queue) {
                guard !finished else { return }
                while input.isReadyForMoreMediaData {
                    guard writer.status == .writing, let sb = next() else {
                        finish()
                        return
                    }
                    onTime(CMSampleBufferGetPresentationTimeStamp(sb).seconds)
                    if !input.append(sb) {
                        finish()
                        return
                    }
                }
            }
        }
    }
}

/// Sinh buffer im lặng 1 giây cho tới hết `duration`.
final class SilenceSource {
    private let total: Int64
    private var position: Int64 = 0

    init(duration: Double) { total = Int64(max(0, duration) * 48_000) }

    func next() -> CMSampleBuffer? {
        guard position < total else { return nil }
        let n = Int(min(48_000, total - position))
        defer { position += Int64(n) }
        return try? AudioBufferFactory.silence(format: .canonical, start: CMTime(value: position, timescale: 48_000), frames: n)
    }
}
