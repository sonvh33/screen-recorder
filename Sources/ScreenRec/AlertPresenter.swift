import AppKit
import ScreenRecCore

/// Hiện hộp thoại 30 đến 33 bằng NSAlert dạng sheet. Nút thêm vào đầu tiên là nút mặc định (phím Return).
@MainActor
final class AlertPresenter: DialogPresenting {
    weak var window: NSWindow?

    func ask(_ kind: DialogKind) async -> DialogChoice {
        let alert = NSAlert()
        alert.messageText = kind.title
        alert.informativeText = kind.message
        alert.alertStyle = .warning
        alert.addButton(withTitle: kind.primaryButton)
        let secondary = alert.addButton(withTitle: kind.secondaryButton)
        secondary.hasDestructiveAction = kind.secondaryIsDestructive
        guard let window, window.isVisible else {
            return alert.runModal() == .alertFirstButtonReturn ? .primary : .secondary
        }
        return await withCheckedContinuation { cont in
            alert.beginSheetModal(for: window) { response in
                cont.resume(returning: response == .alertFirstButtonReturn ? .primary : .secondary)
            }
        }
    }
}
