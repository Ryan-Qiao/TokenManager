import AppKit
import SwiftUI

@main
struct TokenManagerMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appState: AppState?
    private var windowManager: WindowManager?
    private var hotKeyManager: HotKeyManager?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let state = AppState()
        self.appState = state

        let manager = WindowManager(appState: state)
        self.windowManager = manager
        manager.setup()

        let hotKey = HotKeyManager { [weak manager] in
            Task { @MainActor in
                manager?.toggleMainPanel()
            }
        }
        hotKey.registerDefaultHotKey()
        self.hotKeyManager = hotKey
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyManager?.unregister()
    }
}
