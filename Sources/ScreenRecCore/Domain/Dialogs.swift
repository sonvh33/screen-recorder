import Foundation

public enum DialogKind: Equatable, Sendable {
    case noScreenPermission
    case lowDisk(freeBytes: Int64)
    case recovery(date: String, duration: String)
    case confirmDeleteRecovery
    case quitWhileRecording

    public var title: String {
        switch self {
        case .noScreenPermission: return "Chưa có quyền ghi màn hình"
        case .lowDisk: return "Ổ đĩa sắp đầy"
        case .recovery: return "Còn bản ghi dở từ lần trước"
        case .confirmDeleteRecovery: return "Xóa vĩnh viễn bản ghi dở? Không hoàn tác được."
        case .quitWhileRecording: return "Đang ghi"
        }
    }

    public var message: String {
        switch self {
        case .noScreenPermission: return "ScreenRec chưa được cấp quyền ghi màn hình. Mở System Settings để cấp quyền, sau đó mở lại app."
        case .lowDisk(let bytes): return Msg.lowDisk(freeBytes: bytes)
        case .recovery(let date, let duration): return Msg.recovery(date: date, duration: duration)
        case .confirmDeleteRecovery: return ""
        case .quitWhileRecording: return "Dừng và lưu bản ghi rồi thoát?"
        }
    }

    /// Nút mặc định, nhận phím Return.
    public var primaryButton: String {
        switch self {
        case .noScreenPermission: return "Mở Settings"
        case .lowDisk: return "Hủy"
        case .recovery: return "Khôi phục"
        case .confirmDeleteRecovery: return "Hủy"
        case .quitWhileRecording: return "Tiếp tục ghi"
        }
    }

    public var secondaryButton: String {
        switch self {
        case .noScreenPermission: return "Để sau"
        case .lowDisk: return "Vẫn ghi"
        case .recovery: return "Xóa bản ghi dở"
        case .confirmDeleteRecovery: return "Xóa"
        case .quitWhileRecording: return "Dừng và thoát"
        }
    }

    public var secondaryIsDestructive: Bool {
        switch self {
        case .recovery, .confirmDeleteRecovery: return true
        default: return false
        }
    }
}

public enum DialogChoice: Sendable { case primary, secondary }

@MainActor
public protocol DialogPresenting: AnyObject {
    func ask(_ kind: DialogKind) async -> DialogChoice
}
