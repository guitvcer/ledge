// Draws the Ledge app icon and writes Resources/AppIcon.icns.
// Run with: swift scripts/make-icon.swift
import AppKit

let sizes: [(String, Int)] = [
    ("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64),
    ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512),
    ("512x512", 512), ("512x512@2x", 1024),
]

func drawIcon(pixels: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(pixels) / 1024

    // The standard macOS tile, in the blue of a clear sky.
    let tile = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let shape = NSBezierPath(roundedRect: tile, xRadius: 185 * s, yRadius: 185 * s)
    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = 24 * s
    shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
    shadow.set()
    NSColor(srgbRed: 0.1, green: 0.45, blue: 0.95, alpha: 1).setFill()
    shape.fill()
    NSGraphicsContext.current?.restoreGraphicsState()
    NSGradient(colors: [
        NSColor(srgbRed: 0.36, green: 0.72, blue: 1.0, alpha: 1),
        NSColor(srgbRed: 0.04, green: 0.40, blue: 0.94, alpha: 1),
    ])!.draw(in: shape, angle: -90)

    // A white glass card, like the panel itself, resting slightly low: on its ledge.
    let card = NSRect(x: 252 * s, y: 212 * s, width: 520 * s, height: 580 * s)
    let cardShape = NSBezierPath(roundedRect: card, xRadius: 96 * s, yRadius: 96 * s)
    NSGraphicsContext.current?.saveGraphicsState()
    let lift = NSShadow()
    lift.shadowColor = NSColor(srgbRed: 0, green: 0.15, blue: 0.45, alpha: 0.45)
    lift.shadowBlurRadius = 50 * s
    lift.shadowOffset = NSSize(width: 0, height: -22 * s)
    lift.set()
    NSColor.white.withAlphaComponent(0.96).setFill()
    cardShape.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    // Three tasks; the first one is done.
    let blue = NSColor(srgbRed: 0.05, green: 0.45, blue: 0.96, alpha: 1)
    let grey = NSColor(srgbRed: 0.78, green: 0.81, blue: 0.86, alpha: 1)
    for (row, widthOfLine) in [220.0, 250.0, 170.0].enumerated() {
        let y = (648 - CGFloat(row) * 142) * s
        let ring = NSRect(x: 318 * s, y: y - 38 * s, width: 76 * s, height: 76 * s)
        let circle = NSBezierPath(ovalIn: ring.insetBy(dx: 7 * s, dy: 7 * s))
        circle.lineWidth = 14 * s
        (row == 0 ? blue : grey).setStroke()
        circle.stroke()
        if row == 0 {
            blue.setFill()
            NSBezierPath(ovalIn: ring.insetBy(dx: 24 * s, dy: 24 * s)).fill()
        }
        let line = NSBezierPath(
            roundedRect: NSRect(x: 436 * s, y: y - 15 * s, width: CGFloat(widthOfLine) * s, height: 30 * s),
            xRadius: 15 * s, yRadius: 15 * s)
        (row == 0 ? grey : NSColor(srgbRed: 0.55, green: 0.60, blue: 0.68, alpha: 1)).setFill()
        line.fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for (name, pixels) in sizes {
    let data = drawIcon(pixels: pixels).representation(using: .png, properties: [:])!
    try data.write(to: iconset.appendingPathComponent("icon_\(name).png"))
}
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try task.run()
task.waitUntilExit()
try FileManager.default.createDirectory(
    at: root.appendingPathComponent("build"), withIntermediateDirectories: true)
try drawIcon(pixels: 512).representation(using: .png, properties: [:])!
    .write(to: root.appendingPathComponent("build/icon-preview.png"))
print("Wrote Resources/AppIcon.icns")
