import AVFoundation
import CoreMedia

public enum MediaError: Error {
    case noVideo
    case noAudio
    case read(Error?)
    case write(Error?)
}

public enum PCMReader {
    public static let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: 48_000,
        AVNumberOfChannelsKey: 2,
        AVLinearPCMBitDepthKey: 32,
        AVLinearPCMIsFloatKey: true,
        AVLinearPCMIsNonInterleaved: false,
        AVLinearPCMIsBigEndianKey: false,
    ]

    /// Đọc bản trộn các track tiếng `trackIndices` (theo thứ tự track trong file; nil là mọi track),
    /// gọi `body` với từng khối Float32 stereo xen kẽ 48 kHz.
    public static func read(url: URL, trackIndices: [Int]?, lenient: Bool = false,
                            progress: (Double) -> Void = { _ in },
                            body: (UnsafeBufferPointer<Float>) throws -> Void) async throws {
        let asset = AVURLAsset(url: url)
        let all = try await asset.loadTracks(withMediaType: .audio)
        let tracks = trackIndices.map { $0.compactMap { all.indices.contains($0) ? all[$0] : nil } } ?? all
        guard !tracks.isEmpty else { throw MediaError.noAudio }
        let duration = try await asset.load(.duration).seconds
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw MediaError.read(nil) }
        reader.add(output)
        guard reader.startReading() else { throw MediaError.read(reader.error) }
        var scratch: [Float] = []
        var readAny = false
        while let sb = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(sb) else { continue }
            let bytes = CMBlockBufferGetDataLength(block)
            let count = bytes / MemoryLayout<Float>.size
            if scratch.count < count { scratch = [Float](repeating: 0, count: count) }
            let st = scratch.withUnsafeMutableBytes { raw in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: bytes, destination: raw.baseAddress!)
            }
            guard st == kCMBlockBufferNoErr else { throw MediaError.read(nil) }
            try scratch.withUnsafeBufferPointer { try body(UnsafeBufferPointer(rebasing: $0[0..<count])) }
            readAny = true
            if duration > 0 { progress(min(1, CMSampleBufferGetPresentationTimeStamp(sb).seconds / duration)) }
        }
        if reader.status == .failed && !(lenient && readAny) { throw MediaError.read(reader.error) }
        progress(1)
    }
}
