import Foundation

/// Vị trí ghi tiếp theo (tính bằng mẫu) của một track tiếng trong file trung gian.
/// Giữ track liền mạch, chèn im lặng khi thiếu dữ liệu, để bản trộn và mp3 luôn dài bằng video.
/// Lệch quá `tolerance` (NFR-02: 30 ms) thì chỉ sửa đúng phần lệch: tụt sau thì chèn im lặng,
/// chạy trước thì bỏ phần dư ở đầu buffer (`skip`), chỉ bỏ cả buffer khi phần dư dài bằng buffer.
public struct AudioCursor: Equatable, Sendable {
    public enum Placement: Equatable, Sendable {
        case drop
        /// `skip`: số khung đầu buffer phải bỏ trước khi ghi.
        case place(start: Int64, silence: Range<Int64>?, skip: Int = 0)
    }

    public let sampleRate: Double
    public let tolerance: Double
    public private(set) var nextFrame: Int64 = 0

    public init(sampleRate: Double, tolerance: Double = 0.03) {
        self.sampleRate = sampleRate
        self.tolerance = tolerance
    }

    public mutating func place(fileTime: Double, frames: Int) -> Placement {
        guard fileTime.isFinite else { return .drop }  // M7
        let target = Int64((fileTime * sampleRate).rounded())
        let tol = Int64(tolerance * sampleRate)
        var silence: Range<Int64>?
        var skip = 0
        if target - nextFrame > tol {
            silence = nextFrame..<target
            nextFrame = target
        } else if nextFrame - target > tol {
            let excess = nextFrame - target
            guard excess < Int64(frames) else { return .drop }
            skip = Int(excess)
        }
        let start = nextFrame
        nextFrame += Int64(frames - skip)
        return .place(start: start, silence: silence, skip: skip)
    }

    /// Lấp im lặng tới `time` nếu track đang tụt sau `time` quá `behind` giây. `behind` bằng 0 là lấp mọi khoảng hở.
    public mutating func fill(to time: Double, ifBehindBy behind: Double = 0) -> Range<Int64>? {
        guard time.isFinite else { return nil }  // M7
        let target = Int64((time * sampleRate).rounded())
        guard target > nextFrame, Double(target - nextFrame) / sampleRate > behind else { return nil }
        defer { nextFrame = target }
        return nextFrame..<target
    }
}
