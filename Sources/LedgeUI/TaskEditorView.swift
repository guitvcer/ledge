import LedgeCore
import SwiftUI

/// The inline form for a new task or for changing an existing one.
struct TaskEditorView: View {
    @Bindable var model: PanelModel
    /// Subtasks cannot have subtasks of their own in Google Tasks.
    var allowsSubtasks: Bool
    var onDelete: (() -> Void)?

    private enum Field: Hashable {
        case title, notes
        case subtask(UUID)
    }

    @FocusState private var focus: Field?
    // Declared without the `@State` shorthand: the Command Line Tools lack the plug-in it needs.
    private let choosingDate = State(initialValue: false)

    private var strings: Strings { model.strings }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.checkGap) {
            CheckCircle(look: .placeholder)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 5) {
                TextField(strings.titlePlaceholder, text: $model.draft.title)
                    .font(Theme.task)
                    .focused($focus, equals: .title)
                    .onSubmit { model.commit() }
                TextField(strings.notesPlaceholder, text: $model.draft.notes, axis: .vertical)
                    .font(Theme.notes)
                    .foregroundStyle(.secondary)
                    .lineLimit(1...4)
                    .focused($focus, equals: .notes)
                    .onSubmit { model.commit() }
                ForEach($model.draft.subtasks) { $line in
                    HStack(spacing: 7) {
                        CheckCircle(look: .placeholder, size: 12)
                        TextField(strings.subtaskPlaceholder, text: $line.text)
                            .font(Theme.task)
                            .focused($focus, equals: .subtask(line.id))
                            .onSubmit { addSubtaskLine() }
                    }
                }
                controls
                    .padding(.top, 3)
            }
            .textFieldStyle(.plain)
        }
        .padding(.horizontal, Theme.rowInset)
        .padding(.vertical, 8)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onAppear { focus = .title }
        .onExitCommand { model.cancelEditing() }
    }

    private var controls: some View {
        HStack(spacing: 6) {
            Button {
                choosingDate.wrappedValue = true
            } label: {
                chip(icon: "calendar", text: model.draft.due.map { model.dueLabel(for: $0).text } ?? strings.addDate)
                    .fixedSize()
            }
            .popover(isPresented: choosingDate.projectedValue, arrowEdge: .bottom) {
                DueDatePicker(due: $model.draft.due, today: model.today, strings: strings) {
                    choosingDate.wrappedValue = false
                }
            }
            if allowsSubtasks {
                Button(action: addSubtaskLine) {
                    // In a narrow panel the word gives way and the plus stays.
                    ViewThatFits(in: .horizontal) {
                        chip(icon: "plus", text: strings.subtaskPlaceholder).fixedSize()
                        chip(icon: "plus", text: nil)
                    }
                    .layoutPriority(1)
                }
                .help(strings.addSubtask)
            }
            Spacer(minLength: 4)
            if let onDelete {
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .help(strings.deleteTask)
            }
            Button {
                model.commit()
            } label: {
                Text(strings.done)
                    .font(Theme.chip)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(.tint, in: Capsule())
                    .fixedSize()
            }
            .layoutPriority(2)
        }
        .buttonStyle(.plain)
    }

    private func chip(icon: String, text: String?) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            if let text {
                Text(text).font(Theme.chip).lineLimit(1)
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background(.primary.opacity(0.07), in: Capsule())
        .contentShape(Capsule())
    }

    private func addSubtaskLine() {
        // Reuse a trailing empty line instead of stacking up blanks.
        if let last = model.draft.subtasks.last, last.text.trimmingCharacters(in: .whitespaces).isEmpty {
            focus = .subtask(last.id)
            return
        }
        let line = EditorDraft.Line()
        model.draft.subtasks.append(line)
        focus = .subtask(line.id)
    }
}

/// The little calendar that opens from the date button.
struct DueDatePicker: View {
    @Binding var due: DayDate?
    var today: DayDate
    var strings: Strings
    var close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                shortcut(strings.today, today)
                shortcut(strings.tomorrow, today.adding(days: 1))
                if due != nil {
                    shortcut(strings.noDate, nil)
                }
            }
            DatePicker(
                "",
                selection: Binding(
                    get: { (due ?? today).date() },
                    set: { due = DayDate($0) }),
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
        }
        .padding(12)
        .environment(\.locale, strings.language.locale)
    }

    private func shortcut(_ title: String, _ value: DayDate?) -> some View {
        Button(title) {
            due = value
            close()
        }
        .controlSize(.small)
    }
}
