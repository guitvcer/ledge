import AppKit
import LedgeCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: AppController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = AppController()
        self.controller = controller
        controller.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Clicking the Dock icon brings back panels that were closed or minimised.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller?.showAllPanels()
        return false
    }

    /// Switching to Ledge with ⌘Tab when every panel is closed would otherwise show nothing.
    func applicationDidBecomeActive(_ notification: Notification) {
        if !NSApp.windows.contains(where: { $0.isVisible || $0.isMiniaturized }) {
            controller?.showAllPanels()
        }
    }
}
