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
        // Đường ghi thật của RecordingSession: thời gian thực, wait: true để không bao giờ rơi buffer, bộ lấp im lặng như bản chạy thật.
        let writer = try IntermediateWriter(config: WriterConfig(url: url, width: 320, height: 240, fps: 30, videoBitrate: 500_000,
                                                                 hasMic: hasMic, fragmentSeconds: 1, realTime: true))
        try writer.start()
        let chunk = 1_600 // 48000 / 30
        for i in 0..<Int(seconds * 30) {
            let t = Double(i) / 30
            writer.appendVideo(videoFrame(pts: CMTime(value: CMTimeValue(i), timescale: 30), shade: UInt8(i % 255)), at: t, wait: true)
            writer.fillAudio(to: t - 0.5, ifBehindBy: 0.5, wait: true)
            if systemUntil.map({ t < $0 }) ?? true {
                writer.appendAudio(sine(440, startFrame: i * chunk, frames: chunk), track: .system, at: t, wait: true)
            }
            if hasMic {
                writer.appendAudio(sine(880, startFrame: i * chunk, frames: chunk), track: .mic, at: t,
                                   silence: micMuted?.contains(t) ?? false, wait: true)
            }
            if let s = snapshot, i == Int(s.at * 30) {
                try await Task.sleep(for: .milliseconds(800))
                try FileManager.default.copyItem(at: url, to: s.url)
            }
        }
        try await writer.finish()
        if writer.droppedBuffers > 0 { throw SyntheticError.droppedBuffers(writer.droppedBuffers) }
    }

    enum SyntheticError: Error { case droppedBuffers(Int) }

    static func tempURL(_ ext: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("screenrec-\(UUID().uuidString).\(ext)")
    }

    /// Kênh trái của bản trộn các track `tracks` (nil = mọi track), 48 kHz.
    static func readLeft(_ url: URL, tracks: [Int]? = nil) async throws -> [Float] {
        var left: [Float] = []
        try await PCMReader.read(url: url, trackIndices: tracks) { chunk in
            var i = 0
            while i < chunk.count {
                left.append(chunk[i])
                i += 2
            }
        }
        return left
    }

    /// Năng lượng tại một tần số (thuật toán Goertzel).
    static func power(_ x: ArraySlice<Float>, freq: Double, sampleRate: Double = 48_000) -> Double {
        let k = 2 * cos(2 * Double.pi * freq / sampleRate)
        var s1 = 0.0
        var s2 = 0.0
        for v in x {
            let s0 = Double(v) + k * s1 - s2
            s2 = s1
            s1 = s0
        }
        return s1 * s1 + s2 * s2 - k * s1 * s2
    }

    static func rms(_ x: ArraySlice<Float>) -> Double {
        guard !x.isEmpty else { return 0 }
        return sqrt(x.reduce(0) { $0 + Double($1) * Double($1) } / Double(x.count))
    }
}
