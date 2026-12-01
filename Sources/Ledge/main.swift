import AppKit

let app = NSApplication.shared
// In everyday use Ledge is widgets on the desktop plus a menu bar item: no Dock icon, not in ⌘Tab.
// Only the setup window turns it into an ordinary app for as long as it is open (see SignInFlow).
app.setActivationPolicy(.accessory)

if CommandLine.arguments.contains("--self-check") {
    AppController().selfCheck()
    print("Ledge self-check passed")
    exit(0)
}

let delegate = AppDelegate()
app.delegate = delegate
app.run()
