import AppKit
import LedgeCore
import ServiceManagement

/// Ledge's commands. They sit in a small menu bar item (always there) and in the app's own menu
/// (visible only while the setup window makes Ledge an ordinary app), next to Edit and Window.
@MainActor
final class AppMenu: NSObject, NSMenuDelegate {
    let menu = NSMenu()
    private let appMenu = NSMenu()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let strings: Strings
    private weak var controller: AppController?

    init(strings: Strings, controller: AppController) {
        self.strings = strings
        self.controller = controller
        super.init()

        appMenu.delegate = self
        statusItem.button?.image = NSImage(systemSymbolName: "checklist", accessibilityDescription: "Ledge")
        let statusMenu = NSMenu()
        statusMenu.delegate = self
        statusItem.menu = statusMenu
        attach(appMenu)
        attach(editMenu())
        let window = windowMenu()
        attach(window)
        NSApp.windowsMenu = window
        rebuild()
    }

    /// The first menu changes with the state of the app, so it is rebuilt each time it opens.
    func menuNeedsUpdate(_ menu: NSMenu) {
        fill(menu)
    }

    func rebuild() {
        fill(appMenu)
        if let statusMenu = statusItem.menu { fill(statusMenu) }
    }

    private func fill(_ appMenu: NSMenu) {
        appMenu.removeAllItems()
        let connected = controller?.isConnected == true
        if connected {
            add(strings.newPanel, #selector(newPanel), to: appMenu)
        } else {
            add(strings.connectGoogle, #selector(connect), to: appMenu)
        }
        appMenu.addItem(.separator())
        let login = add(strings.launchAtLogin, #selector(toggleLogin), to: appMenu)
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        if connected {
            add(strings.signOut, #selector(signOut), to: appMenu)
        }
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: strings.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func attach(_ submenu: NSMenu) {
        let item = NSMenuItem()
        item.submenu = submenu
        menu.addItem(item)
    }

    /// Without these, ⌘C, ⌘V, ⌘X, ⌘A and ⌘Z would not work inside text fields.
    private func editMenu() -> NSMenu {
        let edit = NSMenu(title: strings.editMenu)
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        return edit
    }

    /// No shortcuts here on purpose: a panel takes the keyboard without Ledge becoming the front app,
    /// so ⌘W or ⌘M would hit the panel when the user meant the app they are working in.
    private func windowMenu() -> NSMenu {
        let window = NSMenu(title: strings.windowMenu)
        window.addItem(withTitle: strings.minimize, action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "")
        window.addItem(withTitle: strings.closeWindow, action: #selector(NSWindow.close), keyEquivalent: "")
        return window
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector, to menu: NSMenu, key: String = "") -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func newPanel() { controller?.addPanel() }
    @objc private func connect() { controller?.showSignIn() }
    @objc private func signOut() { controller?.signOut() }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            NSLog("Ledge: could not change the login item: \(error.localizedDescription)")
        }
    }
}
