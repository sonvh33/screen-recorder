import Foundation

public struct SavedFile: Equatable, Sendable {
    public let kind: OutputKind
    public let url: URL
    public let bytes: Int64

    public init(kind: OutputKind, url: URL, bytes: Int64) {
        self.kind = kind
        self.url = url
        self.bytes = bytes
    }
}

public struct FinalizeError: Error {
    public let underlying: Error
}

public protocol Finalizing {
    /// `progress(stepIndex, fraction)` được gọi từ luồng nền.
    func run(input: URL, plan: [OutputFile], lenient: Bool, progress: @escaping (Int, Double) -> Void) async throws -> [SavedFile]
}

/// Từ file trung gian tạo các file trong `plan` (FR-10): mp4 trước, rồi các mp3 chạy song song (NFR-06, I8).
/// Mỗi bước tự báo tiến trình của mình `(chỉ số bước, phần đã xong)`; các lời gọi `progress` được xếp hàng, không chồng nhau.
public struct Finalizer: Finalizing {
    public init() {}

    public func run(input: URL, plan: [OutputFile], lenient: Bool, progress: @escaping (Int, Double) -> Void) async throws -> [SavedFile] {
        let report = SerialProgress(progress)
        do {
            var saved = [SavedFile?](repeating: nil, count: plan.count)
            for (i, file) in plan.enumerated() where file.kind == .mp4 {
                saved[i] = try await Self.make(file, index: i, input: input, lenient: lenient, report: report)
            }
            let mp3s = plan.enumerated().filter { $0.element.kind != .mp4 }
            try await withThrowingTaskGroup(of: (Int, SavedFile).self) { group in
                for (i, file) in mp3s {
                    group.addTask { (i, try await Self.make(file, index: i, input: input, lenient: lenient, report: report)) }
                }
                for try await (i, file) in group { saved[i] = file }
            }
            return saved.compactMap { $0 }
        } catch {
            // BR-16: không để lại file dở. File trung gian vẫn còn để thử lại bằng khôi phục.
            for f in plan { try? FileManager.default.removeItem(at: f.url) }
            throw FinalizeError(underlying: error)
        }
    }

    static func make(_ file: OutputFile, index i: Int, input: URL, lenient: Bool, report: SerialProgress) async throws -> SavedFile {
        let step = ProgressThrottle { report(i, $0) }
        step(0)
        switch file.kind {
        case .mp4:
            try await Mp4Composer.compose(input: input, output: file.url, lenient: lenient) { step(min($0, 0.999)) }
        case .mp3Mix, .mp3System, .mp3Mic:
            try await Mp3Exporter.export(input: input, trackIndices: file.kind.audioTracks ?? [0],
                                         output: file.url, lenient: lenient) { step(min($0, 0.999)) }
        }
        let size = (try? FileManager.default.attributesOfItem(atPath: file.url.path)[.size] as? NSNumber)?.int64Value ?? 0
        step(1)
        return SavedFile(kind: file.kind, url: file.url, bytes: size)
    }
}

/// Xếp hàng các lời gọi tiến trình đến từ nhiều tác vụ song song.
final class SerialProgress: @unchecked Sendable {
    private let lock = NSLock()
    private let body: (Int, Double) -> Void

    init(_ body: @escaping (Int, Double) -> Void) { self.body = body }

    func callAsFunction(_ step: Int, _ fraction: Double) {
        lock.lock()
        defer { lock.unlock() }
        body(step, fraction)
    }
}
