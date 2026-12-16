import Foundation

/// Đồng hồ ở badge 21: chỉ đếm thời gian thực sự được ghi (BR-07), dùng cả cho BR-12.
public struct RecordingClock: Sendable {
    private var startedAt: Date?
    private var pausedAt: Date?
    private var pausedTotal: TimeInterval = 0

    public init() {}

    public var isPaused: Bool { pausedAt != nil }

    public mutating func start(at now: Date) {
        startedAt = now
        pausedAt = nil
        pausedTotal = 0
    }

    public mutating func pause(at now: Date) {
        guard startedAt != nil, pausedAt == nil else { return }
        pausedAt = now
    }

    public mutating func resume(at now: Date) {
        guard let p = pausedAt else { return }
        pausedTotal += now.timeIntervalSince(p)
        pausedAt = nil
    }

    public func elapsed(at now: Date) -> TimeInterval {
        guard let s = startedAt else { return 0 }
        let end = pausedAt ?? now
        return max(0, end.timeIntervalSince(s) - pausedTotal)
    }
}
