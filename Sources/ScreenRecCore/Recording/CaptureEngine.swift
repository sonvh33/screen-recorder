import CoreMedia
import Foundation
import ScreenCaptureKit

public enum CaptureTarget: Equatable, Sendable {
    case display(UInt32)
    case window(UInt32)

    public var isWindow: Bool {
        if case .window = self { return true }
        return false
    }
}

public struct CaptureRequest: Equatable, Sendable {
    public var target: CaptureTarget
    public var quality: Quality
    public var showsCursor: Bool
    /// nil là không ghi mic.
    public var micDeviceID: String?

    public init(target: CaptureTarget, quality: Quality, showsCursor: Bool, micDeviceID: String?) {
        self.target = target
        self.quality = quality
        self.showsCursor = showsCursor
        self.micDeviceID = micDeviceID
    }
}

public struct VideoGeometry: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let fps: Int
}

public enum CaptureStopReason: Equatable, Sendable {
    case sourceGone
    case failed(String)
}

public enum CaptureError: Error, Equatable {
    case sourceNotFound
}

/// Nhận buffer trên hàng đợi truyền vào `CaptureEngine.start(queue:)`.
public protocol CaptureSink: AnyObject {
    func captureDidOutputVideo(_ sb: CMSampleBuffer)
    func captureDidOutputAudio(_ sb: CMSampleBuffer, track: MediaTrack)
    func captureDidStop(_ reason: CaptureStopReason)
}

public protocol CaptureEngine: AnyObject {
    var sink: CaptureSink? { get set }
    /// Dựng filter và cấu hình, chưa chạy stream. Trả kích thước video sẽ ghi.
    func prepare(_ request: CaptureRequest) async throws -> VideoGeometry
    func start(queue: DispatchQueue) async throws
    func stop() async
}

public final class ScreenCaptureEngine: NSObject, CaptureEngine, SCStreamOutput, SCStreamDelegate {
    public weak var sink: CaptureSink?
    private var filter: SCContentFilter?
    private var configuration: SCStreamConfiguration?
    private var stream: SCStream?
    private var hasMic = false
    private var stopRequested = false

    public override init() { super.init() }

    public func prepare(_ request: CaptureRequest) async throws -> VideoGeometry {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        let filter: SCContentFilter
        switch request.target {
        case .display(let id):
            guard let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.sourceNotFound }
            // BR-06: cửa sổ ScreenRec không có trong video.
            let mine = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
            filter = SCContentFilter(display: display, excludingApplications: mine, exceptingWindows: [])
        case .window(let id):
            guard let window = content.windows.first(where: { $0.windowID == id }) else { throw CaptureError.sourceNotFound }
            filter = SCContentFilter(desktopIndependentWindow: window)
        }
        let scale = CGFloat(filter.pointPixelScale)
        let size = request.quality.outputSize(sourceWidth: Int(filter.contentRect.width * scale),
                                              sourceHeight: Int(filter.contentRect.height * scale))
        let cfg = SCStreamConfiguration()
        cfg.width = size.width
        cfg.height = size.height
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(request.quality.fps))
        cfg.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        // M9: khung YUV theo BT.709 từ không gian màu sRGB, khớp nhãn màu của IntermediateWriter.
        cfg.colorMatrix = CGDisplayStream.yCbCrMatrix_ITU_R_709_2
        cfg.colorSpaceName = CGColorSpace.sRGB
        cfg.queueDepth = 6
        cfg.showsCursor = request.showsCursor
        cfg.capturesAudio = true
        cfg.excludesCurrentProcessAudio = true
        cfg.sampleRate = 48_000
        cfg.channelCount = 2
        if let mic = request.micDeviceID {
            cfg.captureMicrophone = true
            cfg.microphoneCaptureDeviceID = mic
        }
        stopRequested = false
        self.filter = filter
        self.configuration = cfg
        hasMic = request.micDeviceID != nil
        return VideoGeometry(width: size.width, height: size.height, fps: request.quality.fps)
    }

    public func start(queue: DispatchQueue) async throws {
        guard let filter, let configuration else { throw CaptureError.sourceNotFound }
        let s = SCStream(filter: filter, configuration: configuration, delegate: self)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try s.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        if hasMic { try s.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue) }
        try await s.startCapture()
        if stopRequested {
            // stop() chạy khi start còn dở: không giữ stream đang sống.
            try? await s.stopCapture()
            return
        }
        stream = s
    }

    public func stop() async {
        stopRequested = true
        try? await stream?.stopCapture()
        stream = nil
    }

    public func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sb.isValid else { return }
        switch type {
        case .screen:
            // Bỏ khung hình trống (màn hình không đổi): chỉ ghi khung có trạng thái complete.
            guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let raw = attachments.first?[.status] as? Int,
                  SCFrameStatus(rawValue: raw) == .complete else { return }
            sink?.captureDidOutputVideo(sb)
        case .audio:
            sink?.captureDidOutputAudio(sb, track: .system)
        case .microphone:
            sink?.captureDidOutputAudio(sb, track: .mic)
        @unknown default:
            break
        }
    }

    public func stream(_ stream: SCStream, didStopWithError error: Error) {
        sink?.captureDidStop(.failed(error.localizedDescription))
    }
}
