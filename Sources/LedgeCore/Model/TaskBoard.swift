import Foundation

/// How the open tasks of a list are ordered.
public enum SortMode: String, CaseIterable, Codable, Sendable {
    /// The manual order from Google Tasks.
    case myOrder
    /// Earliest due date first; tasks without a date go last.
    case date
    case title
}

/// Which open tasks a panel shows.
public enum TaskFilter: String, CaseIterable, Codable, Sendable {
    case all
    /// Only what needs attention now: due today or already overdue.
    case dueNow
}

/// A top-level open task with its open subtasks.
public struct TaskNode: Identifiable, Equatable, Sendable {
    public var task: TaskItem
    public var subtasks: [TaskItem]
    public var id: String { task.id }
}

/// Everything a panel shows for one list, already arranged.
public struct TaskBoard: Equatable, Sendable {
    public var open: [TaskNode]
    public var completed: [TaskItem]

    public var openCount: Int { open.reduce(0) { $0 + 1 + $1.subtasks.count } }

    /// - Parameter filter: with `.dueNow`, `today` decides what is due; a task is kept when it or one of
    ///   its subtasks is due, and finished tasks are limited to those finished today.
    public init(
        tasks: [TaskItem], sort: SortMode, filter: TaskFilter, today: DayDate, calendar: Calendar = .current
    ) {
        self.init(tasks: tasks, sort: sort)
        guard filter == .dueNow else { return }
        let isDue: (TaskItem) -> Bool = { task in task.due.map { $0 <= today } ?? false }
        open = open.compactMap { node in
            // A due task keeps all its subtasks; otherwise only the due subtasks pull it in.
            if isDue(node.task) { return node }
            let due = node.subtasks.filter(isDue)
            return due.isEmpty ? nil : TaskNode(task: node.task, subtasks: due)
        }
        completed = completed.filter { task in
            task.completedAt.map { DayDate($0, calendar: calendar) == today } ?? false
        }
    }

    public init(tasks: [TaskItem], sort: SortMode) {
        let openTasks = tasks.filter { !$0.isCompleted }
        let openIDs = Set(openTasks.map(\.id))
        // A subtask whose parent is done or missing is shown as a task of its own.
        let isTopLevel: (TaskItem) -> Bool = { task in
            guard let parent = task.parentID else { return true }
            return !openIDs.contains(parent)
        }
        let children = Dictionary(grouping: openTasks.filter { !isTopLevel($0) }, by: { $0.parentID ?? "" })

        open = openTasks.filter(isTopLevel)
            .sorted(by: TaskBoard.order(for: sort))
            .map { task in
                TaskNode(task: task, subtasks: (children[task.id] ?? []).sorted(by: TaskBoard.byPosition))
            }
        completed = tasks.filter(\.isCompleted).sorted { left, right in
            switch (left.completedAt, right.completedAt) {
            case (let a?, let b?) where a != b: return a > b
            case (.some, nil): return true
            case (nil, .some): return false
            default: return TaskBoard.byTitle(left, right)
            }
        }
    }

    private static func order(for sort: SortMode) -> (TaskItem, TaskItem) -> Bool {
        switch sort {
        case .myOrder: return byPosition
        case .title: return byTitle
        case .date:
            return { left, right in
                switch (left.due, right.due) {
                case (let a?, let b?) where a != b: return a < b
                case (.some, nil): return true
                case (nil, .some): return false
                default: return byPosition(left, right)
                }
            }
        }
    }

    private static func byPosition(_ left: TaskItem, _ right: TaskItem) -> Bool {
        left.position != right.position ? left.position < right.position : left.id < right.id
    }

    private static func byTitle(_ left: TaskItem, _ right: TaskItem) -> Bool {
        let result = left.title.localizedStandardCompare(right.title)
        return result != .orderedSame ? result == .orderedAscending : byPosition(left, right)
    }
}
