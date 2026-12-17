import AppKit
import ScreenCaptureKit

public struct DisplayItem: Identifiable, Hashable, Sendable {
    public let id: UInt32
    public let name: String
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let isMain: Bool

    public init(id: UInt32, name: String, pixelWidth: Int, pixelHeight: Int, isMain: Bool) {
        self.id = id
        self.name = name
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.isMain = isMain
    }

    public var label: String { "\(name) · \(pixelWidth) × \(pixelHeight)" }
}

public struct WindowItem: Identifiable, Hashable, Sendable {
    public let id: UInt32
    public let appName: String
    public let title: String
    public let bundleID: String?

    public init(id: UInt32, appName: String, title: String, bundleID: String?) {
        self.id = id
        self.appName = appName
        self.title = title
        self.bundleID = bundleID
    }

    public var label: String { "\(appName) · \(title)" }
}

public enum WindowFilter {
    /// BR-05: bỏ cửa sổ của ScreenRec, cửa sổ không tiêu đề và cửa sổ không ở lớp thường (menu, Dock).
    public static func eligible(title: String?, layer: Int, bundleID: String?, ownBundleID: String?) -> Bool {
        guard layer == 0 else { return false }
        guard let t = title, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if let bundleID, let ownBundleID, bundleID == ownBundleID { return false }
        return true
    }

    /// Badge 11: lọc theo tên app và tiêu đề, không phân biệt hoa thường và dấu.
    public static func matches(_ item: WindowItem, query: String) -> Bool {
        let q = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return q.isEmpty || fold(item.label).contains(q)
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
    }
}

public enum DisplaySelection {
    /// Màn hình đang chọn bị rút thì quay về màn hình chính (badge 10).
    public static func resolve(selected: UInt32?, available: [DisplayItem]) -> DisplayItem? {
        if let selected, let hit = available.first(where: { $0.id == selected }) { return hit }
        return available.first(where: \.isMain) ?? available.first
    }
}

@MainActor
public protocol SourceCatalogProviding: AnyObject {
    func displays() async throws -> [DisplayItem]
    func windows() async throws -> [WindowItem]
    func windowExists(_ id: UInt32) async -> Bool
}

@MainActor
public final class SystemSourceCatalog: SourceCatalogProviding {
    public init() {}

    public func displays() async throws -> [DisplayItem] {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let mainID = CGMainDisplayID()
        return content.displays.map { d in
            let mode = CGDisplayCopyDisplayMode(d.displayID)
            return DisplayItem(id: d.displayID, name: Self.name(of: d.displayID),
                               pixelWidth: mode?.pixelWidth ?? d.width, pixelHeight: mode?.pixelHeight ?? d.height,
                               isMain: d.displayID == mainID)
        }
        .sorted { $0.isMain && !$1.isMain }
    }

    public func windows() async throws -> [WindowItem] {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let own = Bundle.main.bundleIdentifier
        return content.windows
            .filter { WindowFilter.eligible(title: $0.title, layer: $0.windowLayer,
                                            bundleID: $0.owningApplication?.bundleIdentifier, ownBundleID: own) }
            .map { WindowItem(id: $0.windowID, appName: $0.owningApplication?.applicationName ?? "",
                              title: $0.title ?? "", bundleID: $0.owningApplication?.bundleIdentifier) }
            .sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    public func windowExists(_ id: UInt32) async -> Bool {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) else { return true }
        return content.windows.contains { $0.windowID == id }
    }

    private static func name(of id: CGDirectDisplayID) -> String {
        if CGDisplayIsBuiltin(id) != 0 { return "Màn hình tích hợp" }
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        let screen = NSScreen.screens.first { ($0.deviceDescription[key] as? NSNumber)?.uint32Value == id }
        return screen?.localizedName ?? "Màn hình \(id)"
    }
}
