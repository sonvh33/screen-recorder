// Spike R1/R2, bỏ đi sau khi có kết quả. Chạy: swift spikes/capture-spike.swift 30
import AVFoundation
import CoreMedia
import Foundation
import ScreenCaptureKit

final class Probe: NSObject, SCStreamOutput, SCStreamDelegate {
    let start = CMClockGetTime(CMClockGetHostTimeClock()).seconds
    var first: [SCStreamOutputType: Double] = [:]
    var last: [SCStreamOutputType: Double] = [:]
    var count: [SCStreamOutputType: Int] = [:]
    var maxGap: [SCStreamOutputType: Double] = [:]
    let lock = NSLock()

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sb.isValid else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sb).seconds
        let now = CMClockGetTime(CMClockGetHostTimeClock()).seconds
        lock.lock(); defer { lock.unlock() }
        if first[type] == nil {
            first[type] = pts
            print("first \(name(type)) t=\(fmt(pts - start)) lag=\(fmt(now - pts))")
            if type != .screen, let d = CMSampleBufferGetFormatDescription(sb),
               let a = CMAudioFormatDescriptionGetStreamBasicDescription(d)?.pointee {
                let interleaved = (a.mFormatFlags & kAudioFormatFlagIsNonInterleaved) == 0
                let isFloat = (a.mFormatFlags & kAudioFormatFlagIsFloat) != 0
                print("format \(name(type)): sr=\(a.mSampleRate) ch=\(a.mChannelsPerFrame) bits=\(a.mBitsPerChannel) float=\(isFloat) interleaved=\(interleaved) frames=\(CMSampleBufferGetNumSamples(sb))")
            }
        }
        if let l = last[type] { maxGap[type] = max(maxGap[type] ?? 0, pts - l) }
        last[type] = pts
        count[type, default: 0] += 1
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        print("STOPPED: \(error)")
    }

    func name(_ t: SCStreamOutputType) -> String {
        switch t {
        case .screen: return "screen"
        case .audio: return "audio"
        case .microphone: return "mic"
        @unknown default: return "?"
        }
    }

    func fmt(_ x: Double) -> String { String(format: "%.3f", x) }

    func report() {
        lock.lock(); defer { lock.unlock() }
        for t in [SCStreamOutputType.screen, .audio, .microphone] {
            print("\(name(t)): count=\(count[t] ?? 0) first=\(first[t].map { fmt($0 - start) } ?? "-") last=\(last[t].map { fmt($0 - start) } ?? "-") maxGap=\(maxGap[t].map(fmt) ?? "-")")
        }
    }
}

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "30") ?? 30
guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
    print("Tiến trình này chưa có quyền ghi màn hình. Cấp quyền trong System Settings rồi chạy lại.")
    exit(1)
}
let micOK = await AVCaptureDevice.requestAccess(for: .audio)
print("mic permission: \(micOK)")
let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
guard let display = content.displays.first else { print("no display"); exit(1) }
let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
let cfg = SCStreamConfiguration()
cfg.width = 1920
cfg.height = Int(1920 * Double(display.height) / Double(display.width))
cfg.minimumFrameInterval = CMTime(value: 1, timescale: 30)
cfg.capturesAudio = true
cfg.excludesCurrentProcessAudio = true
cfg.sampleRate = 48_000
cfg.channelCount = 2
cfg.captureMicrophone = micOK
let devs = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices
for d in devs { print("input device: \(d.localizedName) id=\(d.uniqueID)") }
let want = ProcessInfo.processInfo.environment["SPIKE_MIC"]
if let w = want, !devs.contains(where: { $0.localizedName.range(of: w, options: .caseInsensitive) != nil }) { print("WARNING: SPIKE_MIC=\(w) không khớp thiết bị nào, dùng thiết bị mặc định") }
let chosen = want.flatMap { w in devs.first { $0.localizedName.range(of: w, options: .caseInsensitive) != nil } } ?? AVCaptureDevice.default(for: .audio)
if let dev = chosen {
    cfg.microphoneCaptureDeviceID = dev.uniqueID
    print("mic device: \(dev.localizedName)")
}
let probe = Probe()
let stream = SCStream(filter: filter, configuration: cfg, delegate: probe)
let queue = DispatchQueue(label: "spike")
try stream.addStreamOutput(probe, type: .screen, sampleHandlerQueue: queue)
try stream.addStreamOutput(probe, type: .audio, sampleHandlerQueue: queue)
if micOK { try stream.addStreamOutput(probe, type: .microphone, sampleHandlerQueue: queue) }
try await stream.startCapture()
print("Đang ghi \(Int(seconds)) giây: phát YouTube 10 giây, nói vào mic 10 giây, rồi để máy im lặng tới hết.")
try await Task.sleep(for: .seconds(seconds))
try await stream.stopCapture()
probe.report()
