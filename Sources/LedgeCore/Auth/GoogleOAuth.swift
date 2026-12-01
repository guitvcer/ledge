import CryptoKit
import Foundation

/// The two keys Google issues when the app is registered.
public struct OAuthClient: Codable, Equatable, Sendable {
    public var clientID: String
    public var clientSecret: String

    public init(clientID: String, clientSecret: String) {
        self.clientID = clientID.trimmed
        self.clientSecret = clientSecret.trimmed
    }

    public var isComplete: Bool { !clientID.isEmpty && !clientSecret.isEmpty }
}

public struct Credentials: Codable, Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String
    public var expiresAt: Date

    public init(accessToken: String, refreshToken: String, expiresAt: Date) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
    }
}

public enum AuthError: Error, Equatable {
    /// The user said no in the browser.
    case denied
    case stateMismatch
    case malformedCallback
    /// Google no longer honours the saved sign-in.
    case expired
    case rejected(String)
}

/// A one-time secret proving that the app finishing a sign-in is the one that started it.
public struct PKCE: Equatable, Sendable {
    public let verifier: String
    public let challenge: String

    public init(verifier: String = PKCE.randomToken()) {
        self.verifier = verifier
        challenge = PKCE.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    public static func randomToken(bytes: Int = 32) -> String {
        var generator = SystemRandomNumberGenerator()
        return base64URL(Data((0..<bytes).map { _ in UInt8.random(in: .min ... .max, using: &generator) }))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

public enum GoogleOAuth {
    public static let scope = "https://www.googleapis.com/auth/tasks"
    static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!

    /// The page to open in the browser to start a sign-in.
    public static func authorizationURL(client: OAuthClient, redirectURI: String, pkce: PKCE, state: String) -> URL {
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: client.clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            // Offline access plus consent make Google hand out a long-lived sign-in;
            // select_account lets the user pick which Google account to connect.
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "select_account consent"),
        ]
        return components.url!
    }

    /// Reads `/path?query` out of the first line of a browser request.
    public static func requestTarget(fromHTTP text: String) -> String? {
        let parts = text.prefix { $0 != "\r" && $0 != "\n" }.split(separator: " ")
        guard parts.count >= 2, parts[0] == "GET" else { return nil }
        return String(parts[1])
    }

    /// Extracts the sign-in code Google sent back to the app.
    public static func code(fromCallback target: String, expectedState: String) throws -> String {
        guard let items = URLComponents(string: "http://127.0.0.1" + target)?.queryItems else {
            throw AuthError.malformedCallback
        }
        let value = { (name: String) in items.first { $0.name == name }?.value }
        if value("error") != nil { throw AuthError.denied }
        guard value("state") == expectedState else { throw AuthError.stateMismatch }
        guard let code = value("code"), !code.isEmpty else { throw AuthError.malformedCallback }
        return code
    }
}

/// Trades sign-in codes and saved sign-ins for access tokens.
public struct TokenService: Sendable {
    private let transport: any HTTPTransport
    private let now: @Sendable () -> Date

    public init(transport: any HTTPTransport = URLSessionTransport(), now: @escaping @Sendable () -> Date = Date.init) {
        self.transport = transport
        self.now = now
    }

    public func exchange(code: String, pkce: PKCE, redirectURI: String, client: OAuthClient) async throws -> Credentials
    {
        let reply = try await post([
            "grant_type": "authorization_code",
            "code": code,
            "code_verifier": pkce.verifier,
            "redirect_uri": redirectURI,
            "client_id": client.clientID,
            "client_secret": client.clientSecret,
        ])
        guard let refreshToken = reply.refreshToken else { throw AuthError.rejected("no refresh token") }
        return credentials(from: reply, refreshToken: refreshToken)
    }

    public func refresh(_ credentials: Credentials, client: OAuthClient) async throws -> Credentials {
        let reply = try await post([
            "grant_type": "refresh_token",
            "refresh_token": credentials.refreshToken,
            "client_id": client.clientID,
            "client_secret": client.clientSecret,
        ])
        return self.credentials(from: reply, refreshToken: reply.refreshToken ?? credentials.refreshToken)
    }

    private func credentials(from reply: TokenReply, refreshToken: String) -> Credentials {
        Credentials(
            accessToken: reply.accessToken, refreshToken: refreshToken,
            expiresAt: now().addingTimeInterval(TimeInterval(reply.expiresIn ?? 3600)))
    }

    private func post(_ fields: KeyValuePairs<String, String>) async throws -> TokenReply {
        var request = URLRequest(url: GoogleOAuth.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Form.encode(fields)
        let (data, response) = try await transport.send(request)
        guard (200..<300).contains(response.statusCode) else {
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            if object?["error"] as? String == "invalid_grant" { throw AuthError.expired }
            let message = googleErrorMessage(data)
            throw AuthError.rejected(message.isEmpty ? "\(response.statusCode)" : message)
        }
        guard let reply = try? JSONDecoder().decode(TokenReply.self, from: data) else {
            throw AuthError.rejected("unreadable answer")
        }
        return reply
    }
}

private struct TokenReply: Decodable {
    var accessToken: String
    var refreshToken: String?
    var expiresIn: Int?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
    }
}
