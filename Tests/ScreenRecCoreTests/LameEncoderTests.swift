import AVFoundation
import Foundation
import Testing
@testable import ScreenRecCore

@Test func encodesThreeSecondsOfSineAtFortyEightKilohertz() throws {
    let encoder = try LameEncoder()
    let frames = 48_000 * 3
    var pcm = [Float](repeating: 0, count: frames * 2)
    for i in 0..<frames {
        let v = Float(sin(2 * Double.pi * 440 * Double(i) / 48_000) * 0.5)
        pcm[2 * i] = v
        pcm[2 * i + 1] = v
    }
    var data = try pcm.withUnsafeBufferPointer { try encoder.encode(interleaved: $0) }
    data += try encoder.flush()
    let tag = encoder.lameTagFrame()
    #expect(!tag.isEmpty)
    data.replaceSubrange(0..<tag.count, with: tag)

    let url = FileManager.default.temporaryDirectory.appendingPathComponent("lame-\(UUID()).mp3")
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }

    let file = try AVAudioFile(forReading: url)
    #expect(file.fileFormat.sampleRate == 48_000)
    #expect(file.fileFormat.channelCount == 2)
    let seconds = Double(file.length) / file.processingFormat.sampleRate
    #expect(abs(seconds - 3.0) < 0.05)
}

@Test func encodesOneSecondOfMonoSine() throws {
    let encoder = try LameEncoder(channels: 1)
    let frames = 48_000
    let pcm = (0..<frames).map { Float(sin(2 * Double.pi * 440 * Double($0) / 48_000) * 0.5) }
    var data = try pcm.withUnsafeBufferPointer { try encoder.encode(interleaved: $0) }
    data += try encoder.flush()
    let tag = encoder.lameTagFrame()
    #expect(!tag.isEmpty)
    data.replaceSubrange(0..<tag.count, with: tag)

    let url = FileManager.default.temporaryDirectory.appendingPathComponent("lame-mono-\(UUID()).mp3")
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }

    let file = try AVAudioFile(forReading: url)
    #expect(file.fileFormat.channelCount == 1)
    let seconds = Double(file.length) / file.processingFormat.sampleRate
    #expect(abs(seconds - 1.0) < 0.05)
}

@Test func rejectsUnsupportedChannelCount() {
    #expect(throws: LameError.initFailed) { try LameEncoder(channels: 3) }
}
