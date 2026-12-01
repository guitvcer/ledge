import AppKit
import LedgeCore
import SwiftUI

/// The frameless glass window a panel lives in. It behaves like a desktop widget: it rests on the
/// desktop on every Space, stays out of ⌘Tab, Mission Control and Stage Manager, yet can take typing.
public final class PanelWindow: NSPanel {
    public nonisolated static let defaultSize = NSSize(width: 300, height: 420)
    public nonisolated static let minimumSize = NSSize(width: 240, height: 200)

    public init(model: PanelModel) {
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.defaultSize),
            styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        isMovableByWindowBackground = false
        animationBehavior = .none
        minSize = Self.minimumSize

        let glass = NSVisualEffectView()
        glass.material = .popover
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.maskImage = Self.roundedMask(radius: Theme.cornerRadius)

        let hosting = NSHostingView(rootView: PanelView(model: model))
        // The window decides its size; the content just fills it.
        hosting.sizingOptions = []
        hosting.frame = glass.bounds
        hosting.autoresizingMask = [.width, .height]
        glass.addSubview(hosting)
        contentView = glass

        setFloating(model.config.floatsOnTop)
    }

    override public var canBecomeKey: Bool { true }
    override public var canBecomeMain: Bool { false }

    /// On top of everything, or resting on the desktop beneath ordinary windows like a system widget.
    public func setFloating(_ floating: Bool) {
        if floating {
            level = .floating
            collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        } else {
            level = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue - 1)
            collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        }
    }

    /// A stretchable rounded rectangle; the glass shows only where it is opaque.
    static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

extension PanelSize {
    public var size: NSSize {
        switch self {
        case .small: return NSSize(width: 260, height: 240)
        case .medium: return PanelWindow.defaultSize
        case .large: return NSSize(width: 360, height: 640)
        }
    }
}

extension NSRect {
    /// The same rectangle at a new size with its top-left corner staying where it is,
    /// pulled back if that would push it off the given screen area.
    public func resized(to size: NSSize, within screen: NSRect?) -> NSRect {
        var result = NSRect(x: minX, y: maxY - size.height, width: size.width, height: size.height)
        if let screen {
            result.origin.x = min(result.minX, max(screen.minX, screen.maxX - size.width))
            result.origin.y = max(result.minY, screen.minY)
        }
        return result
    }
}

extension PanelFrame {
    public init(_ rect: NSRect) {
        self.init(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height)
    }

    public var rect: NSRect { NSRect(x: x, y: y, width: width, height: height) }

    /// The saved place if it is still on a connected screen, otherwise nil.
    public func visibleRect(on screens: [NSRect]) -> NSRect? {
        let size = NSSize(
            width: max(width, PanelWindow.minimumSize.width), height: max(height, PanelWindow.minimumSize.height))
        let candidate = NSRect(origin: rect.origin, size: size)
        // Enough of the top edge must be reachable to drag the panel back.
        let grip = NSRect(x: candidate.minX, y: candidate.maxY - 40, width: candidate.width, height: 40)
        return screens.contains { $0.intersection(grip).width >= 60 && $0.intersection(grip).height >= 20 }
            ? candidate : nil
    }

    /// Where a new panel goes: top right of the screen, each further one stepping left.
    public static func initial(index: Int, in screen: NSRect) -> PanelFrame {
        let size = PanelWindow.defaultSize
        let margin: CGFloat = 24
        let step = (size.width + 16) * CGFloat(index)
        let x = max(screen.minX + margin, screen.maxX - margin - size.width - step)
        return PanelFrame(NSRect(x: x, y: screen.maxY - margin - size.height, width: size.width, height: size.height))
    }
}
