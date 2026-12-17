import Foundation

public enum Mp3Exporter {
    /// Xuất mp3 stereo 48 kHz 192 kbps từ bản trộn các track `trackIndices` của file trung gian.
    public static func export(input: URL, trackIndices: [Int], output: URL, lenient: Bool = false,
                              progress: @escaping (Double) -> Void) async throws {
        try? FileManager.default.removeItem(at: output)
        guard FileManager.default.createFile(atPath: output.path, contents: nil) else { throw MediaError.write(nil) }
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let encoder = try LameEncoder()
        try await PCMReader.read(url: input, trackIndices: trackIndices, lenient: lenient, progress: progress) { chunk in
            try handle.write(contentsOf: try encoder.encode(interleaved: chunk))
        }
        try handle.write(contentsOf: try encoder.flush())
        let tag = encoder.lameTagFrame()
        if !tag.isEmpty {
            try handle.seek(toOffset: 0)
            try handle.write(contentsOf: tag)
        }
    }
}
