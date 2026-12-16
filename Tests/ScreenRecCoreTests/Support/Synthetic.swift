import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
@testable import ScreenRecCore

enum Synthetic {
    static func videoFrame(width: Int = 320, height: Int = 240, pts: CMTime, shade: UInt8 = 128) -> CMSampleBuffer {
        var pb: CVPixelBuffer?
        let attrs = [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attrs, &pb)
        let buffer = pb!
        CVPixelBufferLockBaseAddress(buffer, [])
        memset(CVPixelBufferGetBaseAddress(buffer), Int32(shade), CVPixelBufferGetDataSize(buffer))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        var fmt: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: buffer, formatDescriptionOut: &fmt)
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30), presentationTimeStamp: pts, decodeTimeStamp: .invalid)
        var sb: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: buffer, formatDescription: fmt!,
                                                 sampleTiming: &timing, sampleBufferOut: &sb)
        return sb!
    }

    /// Sóng sin, mặc định không xen kẽ như buffer của ScreenCaptureKit.
    static func sine(_ freq: Double, startFrame: Int, frames: Int, pts: CMTime? = nil,
                     format: PCMFormat = PCMFormat(sampleRate: 48_000, channels: 2, interleaved: false)) -> CMSampleBuffer {
        let start = pts ?? CMTime(value: CMTimeValue(startFrame), timescale: CMTimeScale(format.sampleRate))
        return try! AudioBufferFactory.make(format: format, start: start, frames: frames) { f, _ in
            Float(0.3 * sin(2 * Double.pi * freq * Double(startFrame + f) / format.sampleRate))
        }
    }

    /// File trung gian mẫu: video 320x240 30 fps, track hệ thống sin 440 Hz, track mic sin 880 Hz.
    /// `micMuted`: khoảng giây mic bị tắt tiếng. `systemUntil`: tiếng hệ thống ngừng gửi từ giây này.
    /// `snapshot`: chép file ra chỗ khác giữa chừng, giả lập app bị tắt đột ngột.
    static func writeIntermediate(to url: URL, seconds: Double, hasMic: Bool = true, micMuted: Range<Double>? = nil,
                                  systemUntil: Double? = nil, snapshot: (at: Double, url: URL)? = nil) async throws {
        let writer = try IntermediateWriter(config: WriterConfig(url: url, width: 320, height: 240, fps: 30, videoBitrate: 500_000,
                                                                 hasMic: hasMic, fragmentSeconds: 1, realTime: false))
        try writer.start()
        let chunk = 1_600 // 48000 / 30
        let total = Int(seconds * 30)
        // Ghi không theo thời gian thực: AVAssetWriter chỉ nhận thêm video khi tiếng đã đi trước video hơn nửa giây
        // (đo được: lead 15 khung vẫn nghẽn, 30 khung thì chạy). Đẩy tiếng sớm 1 giây, nhưng không bao giờ quá `seconds`.
        let lead = 30
        func appendAudio(_ j: Int) {
            guard j < total else { return }
            let t = Double(j) / 30
            if systemUntil.map({ t < $0 }) ?? true {
                writer.appendAudio(sine(440, startFrame: j * chunk, frames: chunk), track: .system, at: t, wait: true)
            }
            if hasMic {
                writer.appendAudio(sine(880, startFrame: j * chunk, frames: chunk), track: .mic, at: t,
                                   silence: micMuted?.contains(t) ?? false, wait: true)
            }
        }
        for j in 0..<lead { appendAudio(j) }
        for i in 0..<total {
            let t = Double(i) / 30
            appendAudio(i + lead)
            writer.appendVideo(videoFrame(pts: CMTime(value: CMTimeValue(i), timescale: 30), shade: UInt8(i % 255)), at: t,
                              wait: i + lead < total) // đoạn cuối tiếng không còn đi trước nên video sẽ nghẽn: không chờ, chấp nhận rơi
            writer.fillAudio(to: min(t + Double(lead) / 30, seconds), ifBehindBy: 0, wait: true)
            if let s = snapshot, i == Int(s.at * 30) {
                try await Task.sleep(for: .milliseconds(800))
                try FileManager.default.copyItem(at: url, to: s.url)
            }
        }
        try await writer.finish()
    }

    static func tempURL(_ ext: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("screenrec-\(UUID().uuidString).\(ext)")
    }
}
