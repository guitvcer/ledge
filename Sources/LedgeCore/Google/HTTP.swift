import Foundation

/// The one thing the app needs from the network; tests swap in a scripted fake.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        return (data, http)
    }
}

public enum APIError: Error, Equatable {
    case unauthorized
    case forbidden(String)
    case http(Int, String)
    case invalidResponse
}

/// What went wrong, in terms the panel can explain to its owner.
public enum Problem: Equatable, Sendable {
    case offline
    case signedOut
    case denied
    case other(String)

    public init(_ error: any Error) {
        switch error {
        case is URLError: self = .offline
        case APIError.unauthorized, AuthError.expired: self = .signedOut
        case APIError.forbidden: self = .denied
        case APIError.http(let status, let message): self = .other(message.isEmpty ? "\(status)" : message)
        default: self = .other(error.localizedDescription)
        }
    }
}

enum Form {
    private static let allowed = CharacterSet(charactersIn: "-._~").union(.alphanumerics)

    /// Encodes fields the way a web form does.
    static func encode(_ fields: KeyValuePairs<String, String>) -> Data {
        let pairs = fields.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }
        return Data(pairs.joined(separator: "&").utf8)
    }
}

/// Pulls the human-readable message out of a Google error response.
func googleErrorMessage(_ data: Data) -> String {
    guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "" }
    if let error = object["error"] as? [String: Any], let message = error["message"] as? String { return message }
    if let description = object["error_description"] as? String { return description }
    return object["error"] as? String ?? ""
}
