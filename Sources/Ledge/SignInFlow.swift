import AppKit
import LedgeCore
import LedgeUI
import SwiftUI

/// The "connect Google" window and the browser round-trip behind its button.
@MainActor
final class SignInFlow: NSObject, NSWindowDelegate {
    /// Where the app is registered with Google.
    private static let console = URL(string: "https://console.cloud.google.com/apis/library/tasks.googleapis.com")!

    private let strings: Strings
    private let accounts: any AccountStore
    private let onSignedIn: (Account) -> Void
    private var window: NSWindow?
    private var model: SetupModel?
    private var attempt: Task<Void, Never>?
    private var receiver: LoopbackReceiver?

    init(strings: Strings, accounts: any AccountStore, onSignedIn: @escaping (Account) -> Void) {
        self.strings = strings
        self.accounts = accounts
        self.onSignedIn = onSignedIn
    }

    func show(prefilledWith client: OAuthClient?) {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        let model = SetupModel(client: client, strings: strings)
        model.onSignIn = { [weak self] client in self?.begin(with: client) }
        model.onCancel = { [weak self] in self?.cancel() }
        model.onOpenConsole = { NSWorkspace.shared.open(Self.console) }
        model.onCopyLink = { link in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(link.absoluteString, forType: .string)
        }
        self.model = model

        let hosting = NSHostingController(rootView: SetupView(model: model))
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.title = "Ledge"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        // While setup is open Ledge is an ordinary app, so the window cannot get lost behind others.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        cancel()
        window = nil
        model = nil
        NSApp.setActivationPolicy(.accessory)
    }

    private func cancel() {
        attempt?.cancel()
        receiver?.stop()
        receiver = nil
        model?.signInLink = nil
        model?.status = .idle
    }

    private func begin(with client: OAuthClient) {
        cancel()
        // Remember the keys even if the browser step is abandoned.
        try? accounts.save(Account(client: client))
        model?.status = .waiting
        attempt = Task { [weak self] in
            guard let self else { return }
            do {
                let account = try await self.authorize(client)
                try self.accounts.save(account)
                self.window?.close()
                self.onSignedIn(account)
            } catch is CancellationError {
                self.model?.status = .idle
            } catch let error as AuthError {
                self.model?.status = .failed(self.strings.describe(error))
            } catch {
                self.model?.status = .failed("\(self.strings.signInFailed): \(error.localizedDescription)")
            }
        }
    }

    private func authorize(_ client: OAuthClient) async throws -> Account {
        let receiver = try LoopbackReceiver(message: strings.signedInPage)
        self.receiver = receiver
        defer { receiver.stop() }

        let redirect = "http://127.0.0.1:\(try await receiver.start())"
        let pkce = PKCE()
        let state = PKCE.randomToken(bytes: 16)
        let link = GoogleOAuth.authorizationURL(client: client, redirectURI: redirect, pkce: pkce, state: state)
        // The default browser may be on the wrong profile; the window offers the same link to copy.
        model?.signInLink = link
        NSWorkspace.shared.open(link)

        let code = try GoogleOAuth.code(fromCallback: try await receiver.callback(), expectedState: state)
        let credentials = try await TokenService().exchange(
            code: code, pkce: pkce, redirectURI: redirect, client: client)
        return Account(client: client, credentials: credentials)
    }
}
