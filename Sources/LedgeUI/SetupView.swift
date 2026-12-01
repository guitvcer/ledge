import LedgeCore
import Observation
import SwiftUI

/// State of the one-time "connect Google" window.
@MainActor
@Observable
public final class SetupModel {
    public enum Status: Equatable {
        case idle, waiting
        case failed(String)
    }

    public var clientID: String
    public var clientSecret: String
    public var status: Status = .idle
    /// The Google page of the sign-in in progress, for opening in another browser or profile.
    public var signInLink: URL?
    public var linkCopied = false
    public var strings: Strings

    @ObservationIgnored public var onSignIn: (OAuthClient) -> Void = { _ in }
    @ObservationIgnored public var onCancel: () -> Void = {}
    @ObservationIgnored public var onOpenConsole: () -> Void = {}
    @ObservationIgnored public var onCopyLink: (URL) -> Void = { _ in }

    public init(client: OAuthClient? = nil, strings: Strings = Strings()) {
        clientID = client?.clientID ?? ""
        clientSecret = client?.clientSecret ?? ""
        self.strings = strings
    }

    public var client: OAuthClient { OAuthClient(clientID: clientID, clientSecret: clientSecret) }
    public var canSignIn: Bool { client.isComplete && status != .waiting }

    public func signIn() {
        guard canSignIn else { return }
        linkCopied = false
        onSignIn(client)
    }

    public func copyLink() {
        guard let signInLink else { return }
        onCopyLink(signInLink)
        linkCopied = true
    }
}

public struct SetupView: View {
    @Bindable var model: SetupModel

    public init(model: SetupModel) {
        self.model = model
    }

    private var strings: Strings { model.strings }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(strings.setupTitle)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text(strings.setupIntro)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(strings.setupSteps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(index + 1)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.tint)
                            .frame(width: 14, alignment: .trailing)
                        Text(step)
                            .font(.system(size: 13))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button(strings.openGoogleConsole) { model.onOpenConsole() }
                    .buttonStyle(.link)
                    .padding(.leading, 24)
                    .padding(.top, 2)
            }

            VStack(alignment: .leading, spacing: 10) {
                field(strings.clientID, text: $model.clientID)
                field(strings.clientSecret, text: $model.clientSecret)
            }

            if model.status == .waiting, model.signInLink != nil {
                VStack(alignment: .leading, spacing: 10) {
                    Text(strings.wrongBrowserHint)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button(model.linkCopied ? strings.linkCopied : strings.copyLink) { model.copyLink() }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            HStack(spacing: 10) {
                status
                Spacer(minLength: 8)
                // While the browser step is pending there is one thing to do here: wait or cancel.
                if model.status == .waiting {
                    Button(strings.cancel) { model.onCancel() }
                } else {
                    Button(strings.signInWithGoogle) { model.signIn() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!model.canSignIn)
                }
            }
        }
        .padding(28)
        .frame(width: 460)
        .environment(\.locale, strings.language.locale)
    }

    private func field(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("", text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .disabled(model.status == .waiting)
        }
    }

    @ViewBuilder private var status: some View {
        switch model.status {
        case .idle:
            EmptyView()
        case .waiting:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(strings.waitingForBrowser).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        case .failed(let reason):
            Text(reason)
                .font(.system(size: 12))
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
