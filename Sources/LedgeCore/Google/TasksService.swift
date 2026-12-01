import Foundation

/// The operations the app performs on Google Tasks.
public protocol TasksService: Sendable {
    func lists() async throws -> [TaskList]
    func tasks(in listID: String) async throws -> [TaskItem]
    /// Adds a task. Without `previous` it becomes the first among its siblings.
    func create(_ fields: TaskFields, in listID: String, parent: String?, previous: String?) async throws -> TaskItem
    func update(_ taskID: String, in listID: String, to fields: TaskFields) async throws -> TaskItem
    func setCompleted(_ completed: Bool, taskID: String, in listID: String) async throws -> TaskItem
    func delete(_ taskID: String, in listID: String) async throws
}

public struct GoogleTasksAPI: TasksService {
    /// Returns a valid access token; asked to force a fresh one after Google rejects the current token.
    public typealias TokenProvider = @Sendable (_ forceRefresh: Bool) async throws -> String

    private let transport: any HTTPTransport
    private let token: TokenProvider
    private static let base = "https://tasks.googleapis.com/tasks/v1"

    public init(transport: any HTTPTransport = URLSessionTransport(), token: @escaping TokenProvider) {
        self.transport = transport
        self.token = token
    }

    public func lists() async throws -> [TaskList] {
        try await pages(of: ListDTO.self, path: "/users/@me/lists", query: [])
            .map { TaskList(id: $0.id, title: $0.title ?? "") }
    }

    public func tasks(in listID: String) async throws -> [TaskItem] {
        // Tasks ticked off in Google's own apps are "hidden"; ask for them too.
        let query = [
            URLQueryItem(name: "showCompleted", value: "true"),
            URLQueryItem(name: "showHidden", value: "true"),
        ]
        return try await pages(of: TaskDTO.self, path: "/lists/\(Self.escape(listID))/tasks", query: query)
            .filter { $0.deleted != true }
            .map(\.item)
    }

    public func create(
        _ fields: TaskFields, in listID: String, parent: String?, previous: String?
    ) async throws -> TaskItem {
        var query: [URLQueryItem] = []
        if let parent { query.append(URLQueryItem(name: "parent", value: parent)) }
        if let previous { query.append(URLQueryItem(name: "previous", value: previous)) }
        let data = try await call(
            "POST", "/lists/\(Self.escape(listID))/tasks", query: query, body: Self.body(for: fields))
        return try Self.decode(TaskDTO.self, from: data).item
    }

    public func update(_ taskID: String, in listID: String, to fields: TaskFields) async throws -> TaskItem {
        let data = try await call("PATCH", Self.path(listID, taskID), body: Self.body(for: fields))
        return try Self.decode(TaskDTO.self, from: data).item
    }

    public func setCompleted(_ completed: Bool, taskID: String, in listID: String) async throws -> TaskItem {
        let json: [String: Any] =
            completed ? ["status": "completed"] : ["status": "needsAction", "completed": NSNull()]
        let body = try JSONSerialization.data(withJSONObject: json)
        let data = try await call("PATCH", Self.path(listID, taskID), body: body)
        return try Self.decode(TaskDTO.self, from: data).item
    }

    public func delete(_ taskID: String, in listID: String) async throws {
        _ = try await call("DELETE", Self.path(listID, taskID))
    }

    // MARK: Requests

    private func pages<Item: Decodable>(of: Item.Type, path: String, query: [URLQueryItem]) async throws -> [Item] {
        var items: [Item] = []
        var pageToken: String?
        repeat {
            var pageQuery = query + [URLQueryItem(name: "maxResults", value: "100")]
            if let pageToken { pageQuery.append(URLQueryItem(name: "pageToken", value: pageToken)) }
            let page = try Self.decode(Page<Item>.self, from: try await call("GET", path, query: pageQuery))
            items += page.items ?? []
            pageToken = page.nextPageToken
        } while pageToken != nil
        return items
    }

    private func call(_ method: String, _ path: String, query: [URLQueryItem] = [], body: Data? = nil) async throws
        -> Data
    {
        guard var components = URLComponents(string: Self.base + path) else { throw APIError.invalidResponse }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw APIError.invalidResponse }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        for attempt in 0..<2 {
            let accessToken = try await token(attempt > 0)
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await transport.send(request)
            switch response.statusCode {
            case 200..<300: return data
            case 401: continue
            case 403: throw APIError.forbidden(googleErrorMessage(data))
            default: throw APIError.http(response.statusCode, googleErrorMessage(data))
            }
        }
        throw APIError.unauthorized
    }

    private static func path(_ listID: String, _ taskID: String) -> String {
        "/lists/\(escape(listID))/tasks/\(escape(taskID))"
    }

    private static func escape(_ id: String) -> String {
        id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? id
    }

    private static func body(for fields: TaskFields) throws -> Data {
        // An explicit null is how Google is told to clear the date.
        let json: [String: Any] = [
            "title": fields.title,
            "notes": fields.notes,
            "due": fields.due.map { $0.rfc3339 as Any } ?? NSNull(),
        ]
        return try JSONSerialization.data(withJSONObject: json)
    }

    private static func decode<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> Value {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw APIError.invalidResponse
        }
    }
}

// MARK: Wire format

private struct Page<Item: Decodable>: Decodable {
    var items: [Item]?
    var nextPageToken: String?
}

private struct ListDTO: Decodable {
    var id: String
    var title: String?
}

private struct TaskDTO: Decodable {
    var id: String
    var title: String?
    var notes: String?
    var status: String?
    var due: String?
    var completed: String?
    var parent: String?
    var position: String?
    var deleted: Bool?

    var item: TaskItem {
        TaskItem(
            id: id, title: title ?? "", notes: notes ?? "", due: due.flatMap(DayDate.init(rfc3339:)),
            isCompleted: status == "completed", completedAt: completed.flatMap(TaskDTO.timestamp),
            parentID: parent, position: position ?? "")
    }

    private static func timestamp(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}
