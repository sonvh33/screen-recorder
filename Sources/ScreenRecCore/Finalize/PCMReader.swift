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
                            progress report: @escaping (Double) -> Void = { _ in },
                            body: @escaping (UnsafeBufferPointer<Float>) throws -> Void) async throws {
        let progress = ProgressThrottle(report)
        progress(0)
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
        // copyNextSampleBuffer chặn luồng tới khi có dữ liệu. Không được chặn trên cooperative pool của Swift:
        // vài lần đọc song song (các mp3, I8) chiếm hết pool và AVAssetReader kẹt vĩnh viễn. Nên đọc trên luồng GCD.
        // `body` phải là @escaping thật: khối GCD còn giữ nó sau khi continuation resume, nên
        // withoutActuallyEscaping sẽ trap ở bản release (C1).
        // Task bị hủy (ví dụ một mp3 khác lỗi, Finalizer hủy cả nhóm) thì dừng đọc ngay, không chạy hết file.
        let cancelled = CancelFlag()
        try await withTaskCancellationHandler {
            try await offCooperativePool {
                var scratch: [Float] = []
                var readAny = false
                while let sb = output.copyNextSampleBuffer() {
                    if cancelled.isSet { throw CancellationError() }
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
                if cancelled.isSet { throw CancellationError() }
                if reader.status == .failed && !(lenient && readAny) { throw MediaError.read(reader.error) }
            }
        } onCancel: {
            cancelled.set()
            // Gỡ cả lúc copyNextSampleBuffer đang chặn: nó trả nil và vòng đọc kết thúc.
            reader.cancelReading()
        }
        progress(1)
    }
}

/// Chạy việc chặn luồng (đọc AVAssetReader) trên một luồng GCD rồi trả kết quả về cho tác vụ async.
func offCooperativePool<T>(_ work: @escaping () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { (cont: CheckedContinuation<T, Error>) in
        DispatchQueue.global(qos: .userInitiated).async { cont.resume(with: Result { try work() }) }
    }
}

/// Cờ hủy đọc được từ luồng GCD.
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.withLock { value } }
    func set() { lock.withLock { value = true } }
}

/// M1: báo tiến trình chỉ khi đổi từ 0,005 trở lên (luôn báo 0 và 1), để giao diện không bị gọi hàng nghìn lần.
final class ProgressThrottle: @unchecked Sendable {
    static let step = 0.005
    private let lock = NSLock()
    private let body: (Double) -> Void
    private var last: Double?

    init(_ body: @escaping (Double) -> Void) { self.body = body }

    func callAsFunction(_ value: Double) {
        lock.lock()
        let emit = value == 0 || value == 1 || last.map { abs(value - $0) >= Self.step } ?? true
        if emit { last = value }
        lock.unlock()
        if emit { body(value) }
    }
}
