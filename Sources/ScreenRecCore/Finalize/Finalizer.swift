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

/// Từ file trung gian tạo các file trong `plan`, lần lượt: mp4 trước, rồi từng mp3 (FR-10).
public struct Finalizer: Finalizing {
    public init() {}

    public func run(input: URL, plan: [OutputFile], lenient: Bool, progress: @escaping (Int, Double) -> Void) async throws -> [SavedFile] {
        var saved: [SavedFile] = []
        do {
            for (i, file) in plan.enumerated() {
                progress(i, 0)
                switch file.kind {
                case .mp4:
                    try await Mp4Composer.compose(input: input, output: file.url, lenient: lenient) { progress(i, min($0, 0.999)) }
                case .mp3Mix, .mp3System, .mp3Mic:
                    try await Mp3Exporter.export(input: input, trackIndices: file.kind.audioTracks ?? [0],
                                                 output: file.url, lenient: lenient) { progress(i, min($0, 0.999)) }
                }
                let size = (try? FileManager.default.attributesOfItem(atPath: file.url.path)[.size] as? NSNumber)?.int64Value ?? 0
                saved.append(SavedFile(kind: file.kind, url: file.url, bytes: size))
                progress(i, 1)
            }
            return saved
        } catch {
            // BR-16: không để lại file dở. File trung gian vẫn còn để thử lại bằng khôi phục.
            for f in plan { try? FileManager.default.removeItem(at: f.url) }
            throw FinalizeError(underlying: error)
        }
    }
}
