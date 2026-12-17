import Foundation
import Testing
@testable import ScreenRecCore

@Suite struct RecordingClockTests {
    let t0 = Date(timeIntervalSince1970: 1_000)

    @Test func countsOnlyRecordedTime() {
        var clock = RecordingClock()
        clock.start(at: t0)
        #expect(clock.elapsed(at: t0.addingTimeInterval(5)) == 5)
        clock.pause(at: t0.addingTimeInterval(5))
        #expect(clock.isPaused)
        #expect(clock.elapsed(at: t0.addingTimeInterval(30)) == 5)
        clock.resume(at: t0.addingTimeInterval(30))
        #expect(clock.elapsed(at: t0.addingTimeInterval(32)) == 7)
    }

    @Test func notStartedIsZero() {
        #expect(RecordingClock().elapsed(at: t0) == 0)
    }
}

@Suite struct TimelineMapperTests {
    func time(_ d: MapDecision) -> Double? {
        if case let .write(t, _) = d { return t }
        return nil
    }

    @Test func firstVideoFrameIsTimeZero() {
        let m = TimelineMapper(hasMic: false)
        #expect(time(m.map(.video, hostTime: 100)) == 0)
        #expect(approx(time(m.map(.system, hostTime: 100.5))!, 0.5))
    }

    @Test func audioBeforeFirstVideoIsDropped() {
        let m = TimelineMapper(hasMic: true)
        #expect(m.map(.system, hostTime: 99.9) == .drop)
        #expect(m.map(.mic, hostTime: 99.9) == .drop)
    }

    @Test func pauseOnceRemovesTheGap() {
        let m = TimelineMapper(hasMic: false)
        _ = m.map(.video, hostTime: 100)
        m.pause(at: 102)
        #expect(m.isPaused)
        #expect(m.map(.video, hostTime: 102.5) == .drop)
        #expect(m.map(.system, hostTime: 103) == .drop)
        m.resume(at: 105)
        #expect(approx(time(m.map(.video, hostTime: 105.2))!, 2.2))
    }

    @Test func manyPausesAddUp() {
        let m = TimelineMapper(hasMic: false)
        _ = m.map(.video, hostTime: 100)
        m.pause(at: 102); m.resume(at: 105)
        m.pause(at: 110); m.resume(at: 111)
        #expect(approx(time(m.map(.video, hostTime: 112))!, 8))
    }

    @Test func lateBufferFromBeforePauseKeepsItsTime() {
        let m = TimelineMapper(hasMic: false)
        _ = m.map(.video, hostTime: 100)
        m.pause(at: 102); m.resume(at: 105)
        #expect(approx(time(m.map(.system, hostTime: 101.9))!, 1.9))
        #expect(m.map(.system, hostTime: 104) == .drop)
    }

    @Test func pauseRightAfterStartBeforeAnyFrame() {
        let m = TimelineMapper(hasMic: false)
        m.pause(at: 99)
        #expect(m.map(.video, hostTime: 99.5) == .drop)
        m.resume(at: 100)
        #expect(time(m.map(.video, hostTime: 100.2)) == 0)
    }

    @Test func sameOffsetForEveryTrack() {
        let m = TimelineMapper(hasMic: true)
        _ = m.map(.video, hostTime: 100)
        m.pause(at: 101); m.resume(at: 104)
        let v = time(m.map(.video, hostTime: 106))!
        let s = time(m.map(.system, hostTime: 106))!
        let k = time(m.map(.mic, hostTime: 106))!
        #expect(approx(v, 3) && approx(s, 3) && approx(k, 3))
    }

    @Test func mutedMicBecomesSilenceOnlyOnMicTrack() {
        let m = TimelineMapper(hasMic: true)
        _ = m.map(.video, hostTime: 100)
        m.setMicMuted(true)
        if case let .write(_, silence) = m.map(.mic, hostTime: 100.2) { #expect(silence) } else { Issue.record("mic dropped") }
        if case let .write(_, silence) = m.map(.system, hostTime: 100.2) { #expect(!silence) } else { Issue.record("system dropped") }
        m.setMicMuted(false)
        if case let .write(_, silence) = m.map(.mic, hostTime: 100.3) { #expect(!silence) } else { Issue.record("mic dropped") }
    }

    @Test func micIgnoredWhenNotRecordingMic() {
        let m = TimelineMapper(hasMic: false)
        _ = m.map(.video, hostTime: 100)
        #expect(m.map(.mic, hostTime: 100.1) == .drop)
        #expect(m.audioTracks == [.system])
    }

    @Test func videoMustMoveForward() {
        let m = TimelineMapper(hasMic: false)
        _ = m.map(.video, hostTime: 100)
        _ = m.map(.video, hostTime: 100.1)
        #expect(m.map(.video, hostTime: 100.05) == .drop)
    }
}

/// M7: host time không hữu hạn (buffer có PTS không hợp lệ) bị bỏ và không làm hỏng gốc thời gian.
@Suite struct TimelineNonFiniteTests {
    @Test func nonFiniteHostTimesAreDropped() {
        let m = TimelineMapper(hasMic: true)
        #expect(m.map(.video, hostTime: .nan) == .drop)
        #expect(m.map(.system, hostTime: .infinity) == .drop)
        #expect(m.map(.video, hostTime: 100) == .write(fileTime: 0, silence: false))
        #expect(m.map(.mic, hostTime: .nan) == .drop)
        #expect(m.map(.video, hostTime: -.infinity) == .drop)
        #expect(m.map(.system, hostTime: 100.5) == .write(fileTime: 0.5, silence: false))
    }
}
