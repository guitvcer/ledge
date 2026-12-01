import Foundation

/// What is remembered about the Google connection between launches.
public struct Account: Codable, Equatable, Sendable {
    public var client: OAuthClient
    /// Missing while the keys are known but nobody is signed in.
    public var credentials: Credentials?

    public init(client: OAuthClient, credentials: Credentials? = nil) {
        self.client = client
        self.credentials = credentials
    }
}

public protocol AccountStore: Sendable {
    func load() -> Account?
    func save(_ account: Account) throws
    func clear()
}

/// Keeps the account in a file only the owner of this Mac user can read.
public struct FileAccountStore: AccountStore {
    private let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// `~/Library/Application Support/Ledge/account.json`
    public static func standard() -> FileAccountStore {
        let base =
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return FileAccountStore(url: base.appendingPathComponent("Ledge/account.json"))
    }

    public func load() -> Account? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(Account.self, from: data)
    }

    public func save(_ account: Account) throws {
        let manager = FileManager.default
        try manager.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(account)
        try? manager.removeItem(at: url)
        guard manager.createFile(atPath: url.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    public func clear() {
        try? FileManager.default.removeItem(at: url)
    }
}

/// Hands out a working access token, renewing it quietly when it is about to run out.
public actor AuthSession {
    private var client: OAuthClient
    private var credentials: Credentials
    private let store: any AccountStore
    private let tokens: TokenService
    private let now: @Sendable () -> Date
    private var renewal: Task<Credentials, any Error>?

    public init(
        client: OAuthClient, credentials: Credentials, store: any AccountStore, tokens: TokenService = TokenService(),
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.client = client
        self.credentials = credentials
        self.store = store
        self.tokens = tokens
        self.now = now
    }

    public func accessToken(forceRefresh: Bool = false) async throws -> String {
        if !forceRefresh, credentials.expiresAt.timeIntervalSince(now()) > 60 {
            return credentials.accessToken
        }
        // Several panels may ask at once; they all wait for the same renewal.
        if let renewal { return try await renewal.value.accessToken }
        let task = Task { [tokens, credentials, client] in
            try await tokens.refresh(credentials, client: client)
        }
        renewal = task
        defer { renewal = nil }
        let fresh = try await task.value
        credentials = fresh
        try? store.save(Account(client: client, credentials: fresh))
        return fresh.accessToken
    }
}
