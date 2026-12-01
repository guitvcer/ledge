import Foundation
import Network

/// A tiny one-shot web server on this Mac only. After the user signs in, Google sends the browser
/// to it, which is how the sign-in code reaches the app.
public final class LoopbackReceiver: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "io.abdi.ledge.loopback")
    private let page: String
    // Touched only on `queue`.
    private var waiter: CheckedContinuation<String, any Error>?
    private var arrived: String?
    private var startup: CheckedContinuation<UInt16, any Error>?
    private var stopped = false

    /// - Parameter message: the sentence shown in the browser once the code has arrived.
    public init(message: String) throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)
        page = """
            <!doctype html><meta charset="utf-8"><title>Ledge</title>
            <body style="font: 17px -apple-system, sans-serif; display: grid; place-items: center; height: 90vh; \
            color: #1d1d1f; background: #f5f5f7"><p>\(message)</p></body>
            """
    }

    /// Starts listening and returns the port to put in the redirect address.
    public func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { self.begin(continuation) }
        }
    }

    private func begin(_ continuation: CheckedContinuation<UInt16, any Error>) {
        startup = continuation
        listener.stateUpdateHandler = { [weak self] state in
            guard let self, let startup = self.startup else { return }
            switch state {
            case .ready:
                self.startup = nil
                startup.resume(returning: self.listener.port?.rawValue ?? 0)
            case .failed(let error):
                self.startup = nil
                startup.resume(throwing: error)
            case .cancelled:
                self.startup = nil
                startup.resume(throwing: CancellationError())
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
        listener.start(queue: queue)
    }

    /// Waits for the browser to arrive and returns what it asked for, e.g. `/?code=…&state=…`.
    public func callback() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                if let arrived = self.arrived {
                    continuation.resume(returning: arrived)
                } else if self.stopped {
                    continuation.resume(throwing: CancellationError())
                } else {
                    self.waiter = continuation
                }
            }
        }
    }

    public func stop() {
        queue.async {
            self.stopped = true
            self.listener.cancel()
            self.waiter?.resume(throwing: CancellationError())
            self.waiter = nil
        }
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            guard let self, let data,
                let target = GoogleOAuth.requestTarget(fromHTTP: String(decoding: data, as: UTF8.self))
            else {
                connection.cancel()
                return
            }
            // Browsers also ask for things like /favicon.ico; only the real callback carries a query.
            let isCallback = target.contains("?")
            let body = isCallback ? self.page : ""
            let head =
                "HTTP/1.1 \(isCallback ? "200 OK" : "404 Not Found")\r\nContent-Type: text/html; charset=utf-8\r\n"
                + "Content-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n"
            connection.send(
                content: Data((head + body).utf8), completion: .contentProcessed { _ in connection.cancel() })
            guard isCallback, self.arrived == nil else { return }
            self.arrived = target
            self.waiter?.resume(returning: target)
            self.waiter = nil
        }
    }
}
