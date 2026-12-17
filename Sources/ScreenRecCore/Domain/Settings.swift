import Foundation

/// Lựa chọn của người dùng, nhớ cho lần sau (FR-15).
public final class Settings {
    public static let defaultFolder = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        .appendingPathComponent("Movies/ScreenRec", isDirectory: true)

    enum Key {
        static let isSetUp = "isSetUp"
        static let saveFolder = "saveFolder"
        static let sourceKind = "sourceKind"
        static let quality = "quality"
        static let showsCursor = "showsCursor"
        static let micEnabled = "micEnabled"
        static let exportMp3 = "exportMp3"
        static let micDeviceID = "micDeviceID"
        static let displayID = "displayID"
        static let screenPermissionRequested = "screenPermissionRequested"
    }

    private let d: UserDefaults

    public init(defaults: UserDefaults) { d = defaults }

    public var isSetUp: Bool {
        get { d.bool(forKey: Key.isSetUp) }
        set { d.set(newValue, forKey: Key.isSetUp) }
    }

    public var saveFolder: URL {
        get {
            guard let path = d.string(forKey: Key.saveFolder), !path.isEmpty else { return Settings.defaultFolder }
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        }
        set { d.set(newValue.path, forKey: Key.saveFolder) }
    }

    public var sourceKind: SourceKind {
        get { SourceKind(rawValue: d.string(forKey: Key.sourceKind) ?? "") ?? .display }
        set { d.set(newValue.rawValue, forKey: Key.sourceKind) }
    }

    public var quality: Quality {
        get { Quality(rawValue: d.string(forKey: Key.quality) ?? "") ?? .standard }
        set { d.set(newValue.rawValue, forKey: Key.quality) }
    }

    public var showsCursor: Bool {
        get { d.object(forKey: Key.showsCursor) as? Bool ?? true }
        set { d.set(newValue, forKey: Key.showsCursor) }
    }

    public var micEnabled: Bool {
        get { d.object(forKey: Key.micEnabled) as? Bool ?? true }
        set { d.set(newValue, forKey: Key.micEnabled) }
    }

    public var exportMp3: Bool {
        get { d.object(forKey: Key.exportMp3) as? Bool ?? true }
        set { d.set(newValue, forKey: Key.exportMp3) }
    }

    public var micDeviceID: String? {
        get { d.string(forKey: Key.micDeviceID) }
        set {
            if let newValue { d.set(newValue, forKey: Key.micDeviceID) } else { d.removeObject(forKey: Key.micDeviceID) }
        }
    }

    public var displayID: UInt32? {
        get { (d.object(forKey: Key.displayID) as? NSNumber)?.uint32Value }
        set {
            if let newValue { d.set(NSNumber(value: newValue), forKey: Key.displayID) } else { d.removeObject(forKey: Key.displayID) }
        }
    }

    public var screenPermissionRequested: Bool {
        get { d.bool(forKey: Key.screenPermissionRequested) }
        set { d.set(newValue, forKey: Key.screenPermissionRequested) }
    }
}
