import Foundation

/// Vị trí ghi tiếp theo (tính bằng mẫu) của một track tiếng trong file trung gian.
/// Giữ track liền mạch, chèn im lặng khi thiếu dữ liệu, để bản trộn và mp3 luôn dài bằng video.
public struct AudioCursor: Equatable, Sendable {
    public enum Placement: Equatable, Sendable {
        case drop
        case place(start: Int64, silence: Range<Int64>?)
    }

    public let sampleRate: Double
    public let tolerance: Double
    public private(set) var nextFrame: Int64 = 0

    public init(sampleRate: Double, tolerance: Double = 0.1) {
        self.sampleRate = sampleRate
        self.tolerance = tolerance
    }

    public mutating func place(fileTime: Double, frames: Int) -> Placement {
        let target = Int64((fileTime * sampleRate).rounded())
        let tol = Int64(tolerance * sampleRate)
        var silence: Range<Int64>?
        if target - nextFrame > tol {
            silence = nextFrame..<target
            nextFrame = target
        } else if nextFrame - target > tol {
            return .drop
        }
        let start = nextFrame
        nextFrame += Int64(frames)
        return .place(start: start, silence: silence)
    }

    /// Lấp im lặng tới `time` nếu track đang tụt sau `time` quá `behind` giây. `behind` bằng 0 là lấp mọi khoảng hở.
    public mutating func fill(to time: Double, ifBehindBy behind: Double = 0) -> Range<Int64>? {
        let target = Int64((time * sampleRate).rounded())
        guard target > nextFrame, Double(target - nextFrame) / sampleRate > behind else { return nil }
        defer { nextFrame = target }
        return nextFrame..<target
    }
}
