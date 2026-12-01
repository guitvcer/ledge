import LedgeCore
import SwiftUI

/// One task in the list: tick box, title, details and due date.
struct TaskRowView: View {
    var task: TaskItem
    var isSubtask: Bool
    var model: PanelModel

    // Declared without the `@State` shorthand: the Command Line Tools lack the plug-in it needs.
    private let hovering = State(initialValue: false)

    private var strings: Strings { model.strings }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.checkGap) {
            Button {
                model.toggle(task)
            } label: {
                CheckCircle(look: task.isCompleted ? .done : .open)
            }
            .buttonStyle(.plain)
            .padding(.top, 1)
            .accessibilityLabel(task.isCompleted ? strings.markNotDone : strings.markDone)

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(Theme.task)
                    .strikethrough(task.isCompleted)
                    .foregroundStyle(task.isCompleted ? .secondary : .primary)
                    .lineLimit(3)
                if !task.notes.isEmpty && !task.isCompleted {
                    Text(task.notes)
                        .font(Theme.notes)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if let due = task.due, !task.isCompleted {
                    dueLine(model.dueLabel(for: due))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.rowInset)
        .padding(.vertical, 5)
        .opacity(task.isLocalOnly ? 0.55 : 1)
        .background(
            .primary.opacity(hovering.wrappedValue && !task.isCompleted ? 0.06 : 0),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .contentShape(Rectangle())
        .onHover { hovering.wrappedValue = $0 }
        .onTapGesture { model.startEditing(task) }
        .contextMenu { menu }
    }

    private func dueLine(_ label: DueLabel) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "calendar").font(.system(size: 9.5, weight: .semibold))
            Text(label.text).font(Theme.chip)
        }
        .foregroundStyle(
            label.isOverdue ? AnyShapeStyle(.red) : label.isToday ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)
        )
        .padding(.top, 1)
    }

    @ViewBuilder private var menu: some View {
        if task.isCompleted {
            Button(strings.markNotDone) { model.toggle(task) }
        } else {
            Button(strings.edit) { model.startEditing(task) }
            if !isSubtask {
                Button(strings.addSubtask) { model.startSubtask(of: task) }
            }
            Divider()
            Button(strings.today) { model.setDue(model.today, for: task) }
            Button(strings.tomorrow) { model.setDue(model.today.adding(days: 1), for: task) }
            if task.due != nil {
                Button(strings.noDate) { model.setDue(nil, for: task) }
            }
        }
        Divider()
        Button(strings.deleteTask, role: .destructive) { model.delete(task) }
    }
}
