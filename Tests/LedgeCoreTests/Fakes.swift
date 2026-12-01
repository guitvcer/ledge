import Foundation

@testable import LedgeCore

/// Answers requests from a script and remembers what was asked.
final class FakeTransport: HTTPTransport, @unchecked Sendable {
    struct Reply {
        var status = 200
        var json = "{}"
    }

    private let lock = NSLock()
    private var replies: [Reply]
    private var seen: [URLRequest] = []

    init(_ replies: [Reply]) {
        self.replies = replies
    }

    var requests: [URLRequest] { lock.withLock { seen } }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let reply: Reply = lock.withLock {
            seen.append(request)
            return replies.isEmpty ? Reply(status: 500) : replies.removeFirst()
        }
        let response = HTTPURLResponse(
            url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: nil)!
        return (Data(reply.json.utf8), response)
    }
}

extension URLRequest {
    var query: [String: String] {
        let items = URLComponents(url: url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    var jsonBody: [String: Any] {
        (try? JSONSerialization.jsonObject(with: httpBody ?? Data()) as? [String: Any]) ?? [:]
    }

    var formBody: [String: String] {
        let text = String(decoding: httpBody ?? Data(), as: UTF8.self)
        let pairs = text.split(separator: "&").map { $0.split(separator: "=", maxSplits: 1).map(String.init) }
        return Dictionary(
            uniqueKeysWithValues: pairs.map { ($0[0], $0.count > 1 ? $0[1].removingPercentEncoding ?? "" : "") })
    }
}

/// A pretend Google Tasks that lives in memory.
actor FakeService: TasksService {
    private(set) var stored: [TaskItem]
    private(set) var log: [String] = []
    private var failing = false
    private var holdNextFetch = false
    private var held: CheckedContinuation<Void, Never>?
    private var counter = 0

    init(_ tasks: [TaskItem] = []) {
        stored = tasks
    }

    func failFromNowOn() { failing = true }
    func holdNext() { holdNextFetch = true }
    var isHolding: Bool { held != nil }
    func release() {
        held?.resume()
        held = nil
    }

    func lists() async throws -> [TaskList] { [TaskList(id: "L", title: "List")] }

    func tasks(in listID: String) async throws -> [TaskItem] {
        let snapshot = stored
        if holdNextFetch {
            holdNextFetch = false
            await withCheckedContinuation { held = $0 }
        }
        return snapshot
    }

    func create(_ fields: TaskFields, in listID: String, parent: String?, previous: String?) async throws -> TaskItem {
        try check()
        counter += 1
        log.append("create \(fields.title) parent=\(parent ?? "-") previous=\(previous ?? "-")")
        let task = TaskItem(
            id: "g\(counter)", title: fields.title, notes: fields.notes, due: fields.due, parentID: parent,
            position: String(format: "%05d", previous == nil ? 0 : 500 + counter))
        stored.append(task)
        return task
    }

    func update(_ taskID: String, in listID: String, to fields: TaskFields) async throws -> TaskItem {
        try check()
        log.append("update \(taskID)")
        let index = stored.firstIndex { $0.id == taskID }!
        stored[index].title = fields.title
        stored[index].notes = fields.notes
        stored[index].due = fields.due
        return stored[index]
    }

    func setCompleted(_ completed: Bool, taskID: String, in listID: String) async throws -> TaskItem {
        try check()
        log.append("complete \(taskID) \(completed)")
        let index = stored.firstIndex { $0.id == taskID }!
        stored[index].isCompleted = completed
        stored[index].completedAt = completed ? Date(timeIntervalSince1970: 1000) : nil
        return stored[index]
    }

    func delete(_ taskID: String, in listID: String) async throws {
        try check()
        log.append("delete \(taskID)")
        stored.removeAll { $0.id == taskID }
    }

    private func check() throws {
        if failing { throw URLError(.notConnectedToInternet) }
    }
}

final class MemoryAccountStore: AccountStore, @unchecked Sendable {
    private let lock = NSLock()
    private var account: Account?

    func load() -> Account? { lock.withLock { account } }
    func save(_ account: Account) throws { lock.withLock { self.account = account } }
    func clear() { lock.withLock { account = nil } }
}

let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()
