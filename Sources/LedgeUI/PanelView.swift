import LedgeCore
import SwiftUI

/// The whole face of a panel: list name, tasks, and the editor.
public struct PanelView: View {
    @Bindable var model: PanelModel

    public init(model: PanelModel) {
        self.model = model
    }

    private var strings: Strings { model.strings }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            content
            if let problem = model.store?.problem {
                problemBar(problem)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                .strokeBorder(.primary.opacity(0.1), lineWidth: 0.5)
                .allowsHitTesting(false)
        )
        .overlay(alignment: .bottomTrailing) {
            ResizeGrip()
                .frame(width: 18, height: 18)
                .padding(4)
                .help(strings.resizeHint)
        }
        .tint(model.config.accent.color)
        .environment(\.locale, strings.language.locale)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Menu {
                listChoices
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(model.config.listID == nil ? strings.chooseList : model.config.listTitle)
                        .font(Theme.listTitle)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .opacity(0.7)
                }
                .foregroundStyle(.tint)
                .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize(horizontal: false, vertical: true)

            if model.config.filter == .dueNow && model.store != nil {
                Text(strings.dueNowBadge)
                    .font(Theme.chip)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .frame(height: 18)
                    .background(.primary.opacity(0.07), in: Capsule())
                    .fixedSize()
            }

            Spacer(minLength: 4)

            if model.store != nil {
                Text("\(model.board.openCount)")
                    .font(Theme.listTitle)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            Menu {
                options
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(strings.panelMenu)
        }
        .padding(.horizontal, Theme.edge)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(WindowDragArea())
    }

    @ViewBuilder private var listChoices: some View {
        if model.lists.isEmpty {
            Text(strings.noLists)
        }
        ForEach(model.lists) { list in
            Toggle(
                list.title,
                isOn: Binding(get: { list.id == model.config.listID }, set: { _ in model.select(list) }))
        }
    }

    @ViewBuilder private var options: some View {
        Picker(strings.sortBy, selection: $model.config.sort) {
            ForEach(SortMode.allCases, id: \.self) { Text(strings.name(of: $0)).tag($0) }
        }
        Picker(strings.color, selection: $model.config.accent) {
            ForEach(Accent.allCases, id: \.self) { Text(strings.name(of: $0)).tag($0) }
        }
        Picker(strings.show, selection: $model.config.filter) {
            ForEach(TaskFilter.allCases, id: \.self) { Text(strings.name(of: $0)).tag($0) }
        }
        Menu(strings.size) {
            ForEach(PanelSize.allCases, id: \.self) { size in
                Button(strings.name(of: size)) { model.actions.resize(size) }
            }
        }
        Divider()
        Toggle(strings.showCompleted, isOn: $model.config.showsCompleted)
        Toggle(strings.keepOnTop, isOn: $model.config.floatsOnTop)
        Divider()
        Button(strings.removePanel) { model.actions.remove() }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if let store = model.store {
            if store.phase != .ready && store.tasks.isEmpty {
                centered { ProgressView().controlSize(.small) }
            } else {
                taskList
            }
        } else if model.lists.isEmpty {
            centered { ProgressView().controlSize(.small) }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(model.lists) { list in
                        Button {
                            model.select(list)
                        } label: {
                            Text(list.title)
                                .font(Theme.task)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, Theme.rowInset)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Theme.edge - Theme.rowInset)
            }
        }
    }

    private var taskList: some View {
        let board = model.board
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if model.editing == .newTask {
                    TaskEditorView(model: model, allowsSubtasks: true)
                        .id(model.draft.id)
                        .padding(.bottom, 4)
                } else {
                    addRow
                }
                ForEach(board.open) { node in
                    group(node)
                }
                if board.open.isEmpty && model.editing == nil {
                    Text(model.config.filter == .dueNow ? strings.nothingDue : strings.emptyList)
                        .font(Theme.notes)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Theme.rowInset)
                        .padding(.top, 6)
                }
                if model.config.showsCompleted && !board.completed.isEmpty {
                    completedSection(board.completed)
                }
            }
            .padding(.horizontal, Theme.edge - Theme.rowInset)
            .padding(.bottom, 12)
            .animation(.snappy(duration: 0.25), value: board)
            .animation(.snappy(duration: 0.2), value: model.editing)
        }
        .scrollIndicators(.never)
    }

    /// Always there: type a title, press Return, and the task exists. The button at the end opens
    /// the full form for a date, details and subtasks.
    private var addRow: some View {
        HStack(spacing: Theme.checkGap) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: Theme.checkSize))
                .frame(width: Theme.checkSize, height: Theme.checkSize)
                .foregroundStyle(.tint)
            TextField("", text: $model.quickTitle, prompt: Text(strings.addTask).foregroundStyle(.secondary))
                .textFieldStyle(.plain)
                .font(Theme.task)
                .onSubmit { model.quickAdd() }
            Button {
                model.expandQuickAdd()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(strings.addWithDetails)
        }
        .padding(.horizontal, Theme.rowInset)
        .padding(.vertical, 4)
    }

    @ViewBuilder private func group(_ node: TaskNode) -> some View {
        row(node.task, isSubtask: false)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(node.subtasks) { subtask in
                row(subtask, isSubtask: true)
            }
            if model.editing == .newSubtask(parent: node.id) {
                TaskEditorView(model: model, allowsSubtasks: false)
                    .id(model.draft.id)
            }
        }
        .padding(.leading, Theme.checkSize + Theme.checkGap)
    }

    @ViewBuilder private func row(_ task: TaskItem, isSubtask: Bool) -> some View {
        if model.editing == .task(task.id) {
            TaskEditorView(model: model, allowsSubtasks: !isSubtask) { model.delete(task) }
                .id(model.draft.id)
        } else {
            TaskRowView(task: task, isSubtask: isSubtask, model: model)
        }
    }

    private func completedSection(_ tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                model.config.completedExpanded.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .rotationEffect(.degrees(model.config.completedExpanded ? 90 : 0))
                        .frame(width: Theme.checkSize)
                    Text(strings.completed).font(Theme.section)
                    Text("\(tasks.count)").font(Theme.section).monospacedDigit().opacity(0.7)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.rowInset)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if model.config.completedExpanded {
                // Long histories are common; the newest fifty are what anyone looks for.
                ForEach(tasks.prefix(50)) { task in
                    TaskRowView(task: task, isSubtask: task.parentID != nil, model: model)
                }
            }
        }
        .padding(.top, 8)
    }

    private func centered(@ViewBuilder _ view: () -> some View) -> some View {
        view().frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func problemBar(_ problem: Problem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10))
                .foregroundStyle(.orange)
            Text(strings.describe(problem))
                .font(Theme.notes)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 4)
            if problem == .signedOut {
                Button(strings.signIn) { model.actions.signIn() }
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, Theme.edge)
        .padding(.vertical, 8)
        .background(.primary.opacity(0.05))
    }
}
