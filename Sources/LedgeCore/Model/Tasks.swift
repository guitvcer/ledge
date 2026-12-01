import Foundation

public struct TaskList: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public var title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

public struct TaskItem: Identifiable, Hashable, Sendable {
    public let id: String
    public var title: String
    public var notes: String
    public var due: DayDate?
    public var isCompleted: Bool
    public var completedAt: Date?
    /// The task this one is a subtask of, if any.
    public var parentID: String?
    /// Google's ordering key: siblings sort by comparing these strings.
    public var position: String

    public init(
        id: String, title: String, notes: String = "", due: DayDate? = nil, isCompleted: Bool = false,
        completedAt: Date? = nil, parentID: String? = nil, position: String = ""
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.due = due
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.parentID = parentID
        self.position = position
    }

    /// True while the task exists only on this Mac and Google has not confirmed it yet.
    public var isLocalOnly: Bool { id.hasPrefix(TaskItem.localPrefix) }

    static let localPrefix = "local-"
}

/// The editable part of a task.
public struct TaskFields: Equatable, Sendable {
    public var title: String
    public var notes: String
    public var due: DayDate?

    public init(title: String, notes: String = "", due: DayDate? = nil) {
        self.title = title
        self.notes = notes
        self.due = due
    }
}

/// A new task as the user typed it, with optional subtasks.
public struct TaskDraft: Equatable, Sendable {
    public var fields: TaskFields
    public var subtasks: [String]

    public init(fields: TaskFields, subtasks: [String] = []) {
        self.fields = fields
        self.subtasks = subtasks
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
