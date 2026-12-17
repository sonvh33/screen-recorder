import AppKit
import AVFoundation
import CoreGraphics

public enum MicPermission: Sendable { case granted, denied, notDetermined }

@MainActor
public protocol PermissionsProviding: AnyObject {
    var screenGranted: Bool { get }
    func requestScreen() -> Bool
    var micPermission: MicPermission { get }
    func requestMic() async -> Bool
    func openScreenSettings()
    func openMicSettings()
}

@MainActor
public final class SystemPermissions: PermissionsProviding {
    public init() {}

    public var screenGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Lần đầu hiện hộp xin quyền của macOS. macOS chỉ hiện hộp này một lần.
    public func requestScreen() -> Bool { CGRequestScreenCaptureAccess() }

    public var micPermission: MicPermission {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    public func requestMic() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }

    public func openScreenSettings() { open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") }
    public func openMicSettings() { open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") }

    private func open(_ string: String) {
        if let url = URL(string: string) { NSWorkspace.shared.open(url) }
    }
}
