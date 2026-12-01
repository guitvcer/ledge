import AppKit
import LedgeCore
import LedgeUI

/// One panel on screen: its window, and remembering where the user put it.
@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    let model: PanelModel
    /// Called after any setting of the panel changes, with the settings before and after.
    var onChange: ((_ old: PanelConfig, _ new: PanelConfig) -> Void)?

    private let window: PanelWindow
    private var lastConfig: PanelConfig

    init(config: PanelConfig, strings: Strings, index: Int) {
        var config = config
        let screens = NSScreen.screens.map(\.visibleFrame)
        let home = NSScreen.main?.visibleFrame ?? screens.first ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = config.frame?.visibleRect(on: screens) ?? PanelFrame.initial(index: index, in: home).rect
        config.frame = PanelFrame(frame)

        model = PanelModel(config: config, strings: strings)
        lastConfig = config
        window = PanelWindow(model: model)
        super.init()

        window.setFrame(frame, display: false)
        window.delegate = self
        model.onConfigChange = { [weak self] new in
            guard let self else { return }
            let old = self.lastConfig
            self.lastConfig = new
            if old.floatsOnTop != new.floatsOnTop { self.window.setFloating(new.floatsOnTop) }
            self.onChange?(old, new)
        }
    }

    func resize(to size: PanelSize) {
        let target = window.frame.resized(to: size.size, within: window.screen?.visibleFrame)
        window.setFrame(target, display: true, animate: true)
        rememberFrame()
    }

    func show() {
        window.orderFrontRegardless()
    }

    func close() {
        model.onConfigChange = nil
        window.delegate = nil
        window.close()
    }

    func windowDidMove(_ notification: Notification) { rememberFrame() }
    func windowDidResize(_ notification: Notification) { rememberFrame() }

    /// Clicking into the panel fetches the latest from Google, on top of the once-a-minute refresh.
    func windowDidBecomeKey(_ notification: Notification) {
        model.actions.refresh()
    }

    /// Clicking away from the panel saves whatever was being typed.
    func windowDidResignKey(_ notification: Notification) {
        // A date picker or menu opened from the panel also takes the keyboard; that is not "clicking away".
        guard window.attachedSheet == nil, (window.childWindows ?? []).isEmpty else { return }
        if case .task = model.editing { model.commit() }
    }

    private func rememberFrame() {
        model.config.frame = PanelFrame(window.frame)
    }
}
