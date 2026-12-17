import AVFoundation
import Foundation

public struct MicItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let isDefault: Bool

    public init(id: String, name: String, isDefault: Bool) {
        self.id = id
        self.name = name
        self.isDefault = isDefault
    }

    public var label: String { isDefault ? "\(name) (mặc định)" : name }
}

public enum MicSelection {
    /// Micro đã chọn còn cắm thì giữ, không thì về micro mặc định của macOS (badge 15).
    public static func resolve(selected: String?, available: [MicItem]) -> MicItem? {
        if let selected, let hit = available.first(where: { $0.id == selected }) { return hit }
        return available.first(where: \.isDefault) ?? available.first
    }
}

@MainActor
public protocol MicCatalogProviding: AnyObject {
    func microphones() -> [MicItem]
    var onChange: (() -> Void)? { get set }
}

@MainActor
public final class SystemMicCatalog: MicCatalogProviding {
    public var onChange: (() -> Void)?
    private var tokens: [NSObjectProtocol] = []

    public init() {
        let center = NotificationCenter.default
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.onChange?() }
            })
        }
    }

    public func microphones() -> [MicItem] {
        let session = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified)
        let defaultID = AVCaptureDevice.default(for: .audio)?.uniqueID
        return session.devices
            .map { MicItem(id: $0.uniqueID, name: $0.localizedName, isDefault: $0.uniqueID == defaultID) }
            .sorted { $0.isDefault && !$1.isDefault }
    }
}
