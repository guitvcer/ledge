import Foundation
import Observation

/// The tasks of one list. Changes show up at once and are then sent to Google;
/// if Google refuses, the list goes back to what it was.
@MainActor
@Observable
public final class TaskStore {
    public enum Phase: Equatable, Sendable {
        case idle, loading, ready
    }

    public let listID: String
    public private(set) var tasks: [TaskItem]
    public private(set) var phase: Phase
    public private(set) var problem: Problem?

    private let service: any TasksService
    private let now: () -> Date
    /// Goes up with every local change, so a refresh that started earlier knows it is stale.
    private var generation = 0
    private var changesInFlight = 0

    public init(
        listID: String, service: any TasksService, tasks: [TaskItem]? = nil, now: @escaping () -> Date = Date.init
    ) {
        self.listID = listID
        self.service = service
        self.tasks = tasks ?? []
        self.now = now
        phase = tasks == nil ? .idle : .ready
    }

    public func refresh() async {
        if phase == .idle { phase = .loading }
        let startedAt = generation
        do {
            let fresh = try await service.tasks(in: listID)
            // Something changed locally while we were asking; the answer may predate it.
            if startedAt == generation, changesInFlight == 0 {
                tasks = fresh
            }
            problem = nil
        } catch {
            problem = Problem(error)
        }
        phase = .ready
    }

    public func add(_ draft: TaskDraft, parent: String? = nil) async {
        var fields = draft.fields
        fields.title = fields.title.trimmed
        fields.notes = fields.notes.trimmed
        guard !fields.title.isEmpty, parent?.hasPrefix(TaskItem.localPrefix) != true else { return }
        let subtasks = parent == nil ? draft.subtasks.map(\.trimmed).filter { !$0.isEmpty } : []
        let placeholder = TaskItem(
            id: Self.localID(), title: fields.title, notes: fields.notes, due: fields.due, parentID: parent,
            // A new task goes first; a new subtask goes after its siblings.
            position: parent == nil ? "" : Self.lastPosition)
        let lastSibling = parent.flatMap { parent in
            tasks.filter { $0.parentID == parent && !$0.isCompleted }.max { $0.position < $1.position }?.id
        }

        await change {
            tasks.insert(placeholder, at: 0)
        } send: {
            let created = try await service.create(fields, in: listID, parent: parent, previous: lastSibling)
            replace(placeholder.id, with: created)
            try await addSubtasks(subtasks, to: created.id, after: nil)
        }
    }

    public func update(_ taskID: String, to newFields: TaskFields, newSubtasks: [String] = []) async {
        var fields = newFields
        fields.title = fields.title.trimmed
        fields.notes = fields.notes.trimmed
        guard !fields.title.isEmpty, let index = editableIndex(of: taskID) else { return }
        let subtasks = newSubtasks.map(\.trimmed).filter { !$0.isEmpty }
        let old = tasks[index]
        let unchanged = old.title == fields.title && old.notes == fields.notes && old.due == fields.due
        if unchanged && subtasks.isEmpty { return }
        let lastSibling = tasks.filter { $0.parentID == taskID && !$0.isCompleted }
            .max { $0.position < $1.position }?.id

        await change {
            tasks[index].title = fields.title
            tasks[index].notes = fields.notes
            tasks[index].due = fields.due
        } send: {
            if !unchanged {
                replace(taskID, with: try await service.update(taskID, in: listID, to: fields))
            }
            try await addSubtasks(subtasks, to: taskID, after: lastSibling)
        }
    }

    public func setCompleted(_ completed: Bool, taskID: String) async {
        guard editableIndex(of: taskID) != nil else { return }
        // Finishing a task finishes its open subtasks too, as Google's own apps do.
        var affected = [taskID]
        if completed {
            affected += tasks.filter { $0.parentID == taskID && !$0.isCompleted && !$0.isLocalOnly }.map(\.id)
        }
        let moment = now()

        await change {
            for index in tasks.indices where affected.contains(tasks[index].id) {
                tasks[index].isCompleted = completed
                tasks[index].completedAt = completed ? moment : nil
            }
        } send: {
            for id in affected {
                replace(id, with: try await service.setCompleted(completed, taskID: id, in: listID))
            }
        }
    }

    public func delete(_ taskID: String) async {
        guard editableIndex(of: taskID) != nil else { return }
        let subtasks = tasks.filter { $0.parentID == taskID && !$0.isLocalOnly }.map(\.id)

        await change {
            tasks.removeAll { $0.id == taskID || $0.parentID == taskID }
        } send: {
            for id in subtasks + [taskID] {
                try await service.delete(id, in: listID)
            }
        }
    }

    // MARK: Internals

    private func change(_ apply: () -> Void, send: () async throws -> Void) async {
        let before = tasks
        generation += 1
        changesInFlight += 1
        apply()
        do {
            try await send()
            changesInFlight -= 1
            problem = nil
        } catch {
            changesInFlight -= 1
            // Only undo if nothing else changed meanwhile; then ask Google for the truth.
            if changesInFlight == 0 { tasks = before }
            await refresh()
            problem = Problem(error)
        }
    }

    private func addSubtasks(_ titles: [String], to parent: String, after last: String?) async throws {
        var previous = last
        for (offset, title) in titles.enumerated() {
            let placeholder = TaskItem(
                id: Self.localID(), title: title, parentID: parent, position: Self.lastPosition + "\(offset)")
            tasks.append(placeholder)
            let created = try await service.create(
                TaskFields(title: title), in: listID, parent: parent, previous: previous)
            replace(placeholder.id, with: created)
            previous = created.id
        }
    }

    private func replace(_ id: String, with task: TaskItem) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index] = task
    }

    /// Tasks still waiting for Google's confirmation cannot be changed yet.
    private func editableIndex(of taskID: String) -> Int? {
        guard !taskID.hasPrefix(TaskItem.localPrefix) else { return nil }
        return tasks.firstIndex { $0.id == taskID }
    }

    private static func localID() -> String { TaskItem.localPrefix + UUID().uuidString }

    /// Sorts after every position Google hands out (those are digits).
    private static let lastPosition = "~"
}
