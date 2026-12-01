// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Ledge",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: task model, sorting, Google Tasks client, sign-in, preferences.
        .target(name: "LedgeCore"),
        // The panel's look and behaviour (SwiftUI), independent of windows.
        .target(name: "LedgeUI", dependencies: ["LedgeCore"]),
        // The app itself: desktop panels, menu bar item, setup window.
        .executableTarget(name: "Ledge", dependencies: ["LedgeCore", "LedgeUI"]),
        // Renders the panel with sample tasks to a PNG for design review.
        .executableTarget(name: "LedgePreview", dependencies: ["LedgeCore", "LedgeUI"]),
        .testTarget(name: "LedgeCoreTests", dependencies: ["LedgeCore"]),
        .testTarget(name: "LedgeUITests", dependencies: ["LedgeUI", "LedgeCore"]),
    ]
)
