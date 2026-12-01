import AppKit
import LedgeCore
import SwiftUI

/// Sizes and fonts shared by every part of the panel. Chosen to sit next to Apple's own widgets.
enum Theme {
    static let cornerRadius: CGFloat = 22
    static let edge: CGFloat = 16
    /// Rows are inset less than text so their hover highlight has room around it.
    static let rowInset: CGFloat = 8
    static let checkSize: CGFloat = 16
    static let checkGap: CGFloat = 10

    static let listTitle = Font.system(size: 16, weight: .bold, design: .rounded)
    static let task = Font.system(size: 13)
    static let notes = Font.system(size: 11.5)
    static let chip = Font.system(size: 11, weight: .medium)
    static let section = Font.system(size: 12, weight: .semibold)
}

extension Accent {
    public var color: Color {
        switch self {
        case .blue: return Color(nsColor: .systemBlue)
        case .orange: return Color(nsColor: .systemOrange)
        case .green: return Color(nsColor: .systemGreen)
        case .purple: return Color(nsColor: .systemPurple)
        case .red: return Color(nsColor: .systemRed)
        case .graphite: return Color(nsColor: .systemGray)
        }
    }
}

/// The round tick box, drawn the way Reminders draws it: a ring that fills when done.
struct CheckCircle: View {
    enum Look {
        case open, done
        /// A task that does not exist yet.
        case placeholder
    }

    var look: Look
    var size: CGFloat = Theme.checkSize

    var body: some View {
        ZStack {
            switch look {
            case .open:
                Circle().strokeBorder(.secondary.opacity(0.7), lineWidth: 1.5)
            case .done:
                Circle().strokeBorder(.tint, lineWidth: 1.5)
                Circle().fill(.tint).padding(3.5)
            case .placeholder:
                Circle().strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1.5, dash: [2.5, 2.5]))
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
    }
}

/// The corner you drag to make the panel any size you like.
struct ResizeGrip: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { GripView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class GripView: NSView {
        private var startFrame = NSRect.zero
        private var startMouse = NSPoint.zero

        override func draw(_ dirtyRect: NSRect) {
            // Two short diagonal strokes, the classic resize mark, kept faint.
            NSColor.tertiaryLabelColor.setStroke()
            for inset in [5.0, 9.0] {
                let line = NSBezierPath()
                line.move(to: NSPoint(x: bounds.maxX - inset, y: bounds.minY + 4))
                line.line(to: NSPoint(x: bounds.maxX - 4, y: bounds.minY + inset))
                line.lineWidth = 1.2
                line.lineCapStyle = .round
                line.stroke()
            }
        }

        override func resetCursorRects() {
            if #available(macOS 15.0, *) {
                addCursorRect(bounds, cursor: .frameResize(position: .bottomRight, directions: .all))
            }
        }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            startFrame = window.frame
            startMouse = NSEvent.mouseLocation
        }

        override func mouseDragged(with event: NSEvent) {
            guard let window else { return }
            let now = NSEvent.mouseLocation
            let width = max(window.minSize.width, startFrame.width + now.x - startMouse.x)
            let height = max(window.minSize.height, startFrame.height - (now.y - startMouse.y))
            // The top-left corner stays put while the bottom-right follows the pointer.
            window.setFrame(
                NSRect(x: startFrame.minX, y: startFrame.maxY - height, width: width, height: height), display: true)
        }
    }
}

/// Lets the panel be dragged by the area this view sits behind.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}
