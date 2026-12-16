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
        let created = CreatedFiles()
        do {
            var saved = [SavedFile?](repeating: nil, count: plan.count)
            for (i, file) in plan.enumerated() where file.kind == .mp4 {
                saved[i] = try await Self.make(file, index: i, input: input, lenient: lenient, report: report, created: created)
            }
            let mp3s = plan.enumerated().filter { $0.element.kind != .mp4 }
            try await withThrowingTaskGroup(of: (Int, SavedFile).self) { group in
                for (i, file) in mp3s {
                    group.addTask { (i, try await Self.make(file, index: i, input: input, lenient: lenient, report: report, created: created)) }
                }
                for try await (i, file) in group { saved[i] = file }
            }
            return saved.compactMap { $0 }
        } catch {
            // BR-16: không để lại file dở. File trung gian vẫn còn để thử lại bằng khôi phục.
            // Chỉ xóa file tạm và những file chính lần chạy này đã tạo, không đụng file trùng tên có sẵn.
            for f in plan { try? FileManager.default.removeItem(at: Self.partialURL(for: f.url)) }
            for url in created.urls { try? FileManager.default.removeItem(at: url) }
            throw FinalizeError(underlying: error)
        }
    }

    /// M8: tên tạm ẩn trong cùng thư mục, ví dụ ".ScreenRec 2026-12-16 09-12-00.partial.mp4".
    /// Cùng ổ nên đổi tên là tức thì, và Finder không thấy file dở.
    static func partialURL(for url: URL) -> URL {
        let name = "." + url.deletingPathExtension().lastPathComponent + ".partial"
        return url.deletingLastPathComponent().appendingPathComponent(name).appendingPathExtension(url.pathExtension)
    }

    /// Xóa file tạm ẩn còn sót của bản ghi `baseName` (ví dụ app bị tắt giữa lúc tạo file).
    /// Khôi phục có thể tạo nhóm tên "(2)" khác nên file tạm cũ không tự bị ghi đè. Chỉ gọi khi không có lần tạo file nào đang chạy.
    public static func removeStalePartials(baseName: String, folder: URL) {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { return }
        for name in names where name.hasPrefix("." + baseName) && name.contains(".partial.") {
            try? fm.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    static func make(_ file: OutputFile, index i: Int, input: URL, lenient: Bool, report: SerialProgress,
                     created: CreatedFiles) async throws -> SavedFile {
        let step = ProgressThrottle { report(i, $0) }
        step(0)
        let partial = partialURL(for: file.url)
        switch file.kind {
        case .mp4:
            try await Mp4Composer.compose(input: input, output: partial, lenient: lenient) { step(min($0, 0.999)) }
        case .mp3Mix, .mp3System, .mp3Mic:
            try await Mp3Exporter.export(input: input, trackIndices: file.kind.audioTracks ?? [0],
                                         output: partial, lenient: lenient) { step(min($0, 0.999)) }
        }
        try FileManager.default.moveItem(at: partial, to: file.url)
        created.add(file.url)
        let size = (try? FileManager.default.attributesOfItem(atPath: file.url.path)[.size] as? NSNumber)?.int64Value ?? 0
        step(1)
        return SavedFile(kind: file.kind, url: file.url, bytes: size)
    }
}

/// Các file chính đã đổi tên xong, để dọn khi một bước khác lỗi.
final class CreatedFiles: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [URL] = []

    func add(_ url: URL) {
        lock.lock()
        list.append(url)
        lock.unlock()
    }

    var urls: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return list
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
