import Foundation

/// Giữ cho macOS không cho app ngủ (App Nap) hay máy tự ngủ khi đang ghi và tạo file.
public protocol ActivityProviding {
    func begin(reason: String) -> NSObjectProtocol
    func end(_ token: NSObjectProtocol)
}

public struct SystemActivity: ActivityProviding {
    public init() {}

    public func begin(reason: String) -> NSObjectProtocol {
        ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: reason)
    }

    public func end(_ token: NSObjectProtocol) { ProcessInfo.processInfo.endActivity(token) }
}
