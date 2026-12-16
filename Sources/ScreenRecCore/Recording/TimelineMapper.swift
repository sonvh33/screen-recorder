import Foundation

public enum MediaTrack: Hashable, Sendable {
    case video, system, mic
}

public enum MapDecision: Equatable, Sendable {
    case drop
    case write(fileTime: Double, silence: Bool)
}

/// Ánh xạ thời gian gốc (host time của ScreenCaptureKit) sang thời gian trong file.
/// Khung hình đầu tiên là 0. Đoạn tạm dừng bị cắt bỏ, cùng một độ lệch cho mọi track.
/// Không đụng tới framework nào nên test được trực tiếp.
public final class TimelineMapper {
    public let audioTracks: [MediaTrack]
    public private(set) var isMicMuted = false

    private var origin: Double?
    private var lastVideoTime: Double?
    private var closedPauses: [(start: Double, end: Double)] = []
    private var openPause: Double?
    private var pausedBeforeOrigin = false

    public init(hasMic: Bool) {
        audioTracks = hasMic ? [.system, .mic] : [.system]
    }

    public var isPaused: Bool { openPause != nil || pausedBeforeOrigin }

    public func pause(at host: Double) {
        guard !isPaused else { return }
        if origin == nil { pausedBeforeOrigin = true } else { openPause = host }
    }

    public func resume(at host: Double) {
        if pausedBeforeOrigin {
            pausedBeforeOrigin = false
            return
        }
        guard let start = openPause else { return }
        closedPauses.append((start, host))
        openPause = nil
    }

    public func setMicMuted(_ muted: Bool) { isMicMuted = muted }

    public func map(_ track: MediaTrack, hostTime: Double) -> MapDecision {
        // M7: buffer có PTS không hợp lệ (NaN, vô cực) bị bỏ, không được thành gốc thời gian.
        guard hostTime.isFinite else { return .drop }
        if pausedBeforeOrigin || isInsidePause(hostTime) { return .drop }
        if track == .video {
            if origin == nil { origin = hostTime }
            guard let t = fileTime(hostTime), t >= 0 else { return .drop }
            if let last = lastVideoTime, t <= last { return .drop }
            lastVideoTime = t
            return .write(fileTime: t, silence: false)
        }
        guard audioTracks.contains(track), let t = fileTime(hostTime), t >= 0 else { return .drop }
        return .write(fileTime: t, silence: track == .mic && isMicMuted)
    }

    private func isInsidePause(_ host: Double) -> Bool {
        if let s = openPause, host >= s { return true }
        return closedPauses.contains { host >= $0.start && host < $0.end }
    }

    private func fileTime(_ host: Double) -> Double? {
        guard let o = origin else { return nil }
        let paused = closedPauses.filter { $0.end <= host }.reduce(0) { $0 + ($1.end - $1.start) }
        return host - o - paused
    }
}
