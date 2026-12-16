import AppKit
import ScreenRecCore
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var model: AppModel!
    private let alerts = AlertPresenter()
    private var observers: [NSObjectProtocol] = []
    private var quitPending = false

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model = AppModel(env: .live(dialogs: alerts))
        let hosting = NSHostingController(rootView: RootView(model: model))
        hosting.sizingOptions = [.preferredContentSize]
        window = NSWindow(contentViewController: hosting)
        window.title = "ScreenRec"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("ScreenRecMain")
        alerts.window = window
        buildMenu()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.refreshPermissions() }
        })
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let model = self?.model else { return }
                Task { await model.screensChanged() }
            }
        })
        Task { await model.launch() }
    }

    // BR-15: Cmd+Q khi đang ghi thì hỏi lại, lưu xong mới thoát.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitPending { return .terminateCancel }
        switch model.phase {
        case .recording, .paused:
            quitPending = true
            Task {
                let ok = await model.confirmQuit()
                quitPending = false
                NSApp.reply(toApplicationShouldTerminate: ok)
            }
            return .terminateLater
        case .starting, .finalizing:
            return .terminateCancel
        default:
            return .terminateNow
        }
    }

    // Đóng cửa sổ là thoát app. Đang ghi thì hỏi lại như Cmd+Q.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if quitPending { return false }
        switch model.phase {
        case .recording, .paused:
            quitPending = true
            Task {
                let ok = await model.confirmQuit()
                quitPending = false
                if ok { NSApp.terminate(nil) }
            }
        case .starting, .finalizing:
            break
        default:
            NSApp.terminate(nil)
        }
        return false
    }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Giới thiệu ScreenRec", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Ẩn ScreenRec", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Thoát ScreenRec", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Sửa")
        editMenu.addItem(withTitle: "Cắt", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Sao chép", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Dán", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Chọn tất cả", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Cửa sổ")
        windowMenu.addItem(withTitle: "Thu nhỏ", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.mainMenu = main
    }
}
