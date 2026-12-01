import Foundation
import LedgeCore
import Observation

/// What is being typed in the task editor.
public struct EditorDraft: Equatable, Identifiable {
    public struct Line: Equatable, Identifiable {
        public let id: UUID
        public var text: String

        public init(id: UUID = UUID(), text: String = "") {
            self.id = id
            self.text = text
        }
    }

    /// Changes whenever the editor starts over, so the title field takes focus again.
    public var id = UUID()
    public var title = ""
    public var notes = ""
    public var due: DayDate?
    /// Subtasks typed in the editor that do not exist yet.
    public var subtasks: [Line] = []

    public init() {}

    public init(_ task: TaskItem) {
        title = task.title
        notes = task.notes
        due = task.due
    }

    public var fields: TaskFields { TaskFields(title: title, notes: notes, due: due) }
    public var subtaskTitles: [String] { subtasks.map(\.text) }
    public var isBlank: Bool { title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// One panel: which list it shows, how, and what the user is doing in it right now.
@MainActor
@Observable
public final class PanelModel: Identifiable {
    public enum Editing: Equatable {
        case newTask
        case newSubtask(parent: String)
        case task(String)
    }

    /// Things only the app can do for a panel.
    public struct Actions {
        public var refresh: () -> Void = {}
        public var remove: () -> Void = {}
        public var signIn: () -> Void = {}
        public var resize: (PanelSize) -> Void = { _ in }
        public init() {}
    }

    public nonisolated let id: UUID
    public var config: PanelConfig {
        didSet {
            if config != oldValue { onConfigChange?(config) }
        }
    }
    public var store: TaskStore?
    public var lists: [TaskList] = []
    public var today: DayDate
    public var strings: Strings
    public private(set) var editing: Editing?
    public var draft = EditorDraft()
    /// What is typed in the always-visible "add a task" field.
    public var quickTitle = ""

    @ObservationIgnored public var actions = Actions()
    @ObservationIgnored public var onConfigChange: ((PanelConfig) -> Void)?

    public init(
        config: PanelConfig, store: TaskStore? = nil, today: DayDate = DayDate(Date()), strings: Strings = Strings()
    ) {
        id = config.id
        self.config = config
        self.store = store
        self.today = today
        self.strings = strings
    }

    public var board: TaskBoard {
        TaskBoard(tasks: store?.tasks ?? [], sort: config.sort, filter: config.filter, today: today)
    }

    /// In the "today" view a new task is dated today, otherwise it would vanish the moment it is saved.
    private func newDraft() -> EditorDraft {
        var draft = EditorDraft()
        if config.filter == .dueNow { draft.due = today }
        return draft
    }

    public func dueLabel(for due: DayDate) -> DueLabel {
        DueLabel(due: due, today: today, strings: strings)
    }

    // MARK: Editing

    public func startNewTask() {
        commit()
        draft = newDraft()
        editing = .newTask
    }

    /// Adds the task typed in the quick field straight away and empties the field for the next one.
    @discardableResult
    public func quickAdd() -> Task<Void, Never>? {
        guard let store else { return nil }
        var quick = newDraft()
        quick.title = quickTitle
        guard !quick.isBlank else { return nil }
        quickTitle = ""
        return Task { await store.add(TaskDraft(fields: quick.fields)) }
    }

    /// Opens the full form, carrying over whatever was already typed in the quick field.
    public func expandQuickAdd() {
        let typed = quickTitle
        quickTitle = ""
        startNewTask()
        draft.title = typed
    }

    public func startSubtask(of parent: TaskItem) {
        guard !parent.isLocalOnly else { return }
        commit()
        draft = EditorDraft()
        editing = .newSubtask(parent: parent.id)
    }

    public func startEditing(_ task: TaskItem) {
        guard !task.isLocalOnly, !task.isCompleted, editing != .task(task.id) else { return }
        commit()
        draft = EditorDraft(task)
        editing = .task(task.id)
    }

    public func cancelEditing() {
        editing = nil
        draft = EditorDraft()
    }

    /// Saves what is in the editor. After a new task the editor stays open, empty, for the next one.
    @discardableResult
    public func commit() -> Task<Void, Never>? {
        guard let editing, let store else { return nil }
        let finished = draft
        switch editing {
        case .newTask, .newSubtask:
            guard !finished.isBlank else {
                cancelEditing()
                return nil
            }
            draft = newDraft()
            let parent: String? = if case .newSubtask(let parent) = editing { parent } else { nil }
            return Task {
                await store.add(TaskDraft(fields: finished.fields, subtasks: finished.subtaskTitles), parent: parent)
            }
        case .task(let id):
            cancelEditing()
            // An emptied title means "never mind", not "rename to nothing".
            guard !finished.isBlank else { return nil }
            return Task { await store.update(id, to: finished.fields, newSubtasks: finished.subtaskTitles) }
        }
    }

    // MARK: Direct actions

    @discardableResult
    public func toggle(_ task: TaskItem) -> Task<Void, Never>? {
        guard let store else { return nil }
        if editing == .task(task.id) { cancelEditing() }
        return Task { await store.setCompleted(!task.isCompleted, taskID: task.id) }
    }

    @discardableResult
    public func delete(_ task: TaskItem) -> Task<Void, Never>? {
        guard let store else { return nil }
        if editing == .task(task.id) || editing == .newSubtask(parent: task.id) { cancelEditing() }
        return Task { await store.delete(task.id) }
    }

    @discardableResult
    public func setDue(_ due: DayDate?, for task: TaskItem) -> Task<Void, Never>? {
        guard let store else { return nil }
        return Task { await store.update(task.id, to: TaskFields(title: task.title, notes: task.notes, due: due)) }
    }

    public func select(_ list: TaskList) {
        guard list.id != config.listID else { return }
        cancelEditing()
        config.listID = list.id
        config.listTitle = list.title
    }
}
