import Foundation
import Testing

@testable import LedgeCore

@Suite struct DayDateTests {
    @Test func readsTheDayFromGoogleTimestamps() {
        #expect(DayDate(rfc3339: "2026-12-01T00:00:00.000Z") == DayDate(year: 2026, month: 12, day: 1))
        #expect(DayDate(rfc3339: "nonsense") == nil)
        #expect(DayDate(rfc3339: "2026-13-01T00:00:00.000Z") == nil)
    }

    @Test func writesMidnightUTC() {
        #expect(DayDate(year: 2026, month: 3, day: 9).rfc3339 == "2026-03-09T00:00:00.000Z")
    }

    @Test func stepsAcrossMonthsAndYears() {
        let newYearsEve = DayDate(year: 2026, month: 12, day: 31)
        #expect(newYearsEve.adding(days: 1, calendar: utc) == DayDate(year: 2027, month: 1, day: 1))
        #expect(DayDate(year: 2027, month: 1, day: 1).days(since: newYearsEve, calendar: utc) == 1)
        #expect(newYearsEve < DayDate(year: 2027, month: 1, day: 1))
    }
}

@Suite struct TaskBoardTests {
    private let tasks = [
        TaskItem(id: "b", title: "Banana", due: DayDate(year: 2026, month: 12, day: 5), position: "002"),
        TaskItem(id: "a", title: "apple", position: "003"),
        TaskItem(id: "c", title: "Cherry", due: DayDate(year: 2026, month: 12, day: 2), position: "001"),
        TaskItem(id: "c2", title: "Pit", parentID: "c", position: "002"),
        TaskItem(id: "c1", title: "Stem", parentID: "c", position: "001"),
        TaskItem(
            id: "d1", title: "Old", isCompleted: true, completedAt: Date(timeIntervalSince1970: 10), position: "004"),
        TaskItem(
            id: "d2", title: "Recent", isCompleted: true, completedAt: Date(timeIntervalSince1970: 20), position: "005"),
    ]

    @Test func myOrderFollowsGooglePositions() {
        #expect(TaskBoard(tasks: tasks, sort: .myOrder).open.map(\.id) == ["c", "b", "a"])
    }

    @Test func dateOrderPutsUndatedLast() {
        #expect(TaskBoard(tasks: tasks, sort: .date).open.map(\.id) == ["c", "b", "a"])
        var later = tasks
        later[2].due = DayDate(year: 2026, month: 12, day: 9)
        #expect(TaskBoard(tasks: later, sort: .date).open.map(\.id) == ["b", "c", "a"])
    }

    @Test func titleOrderIgnoresCase() {
        #expect(TaskBoard(tasks: tasks, sort: .title).open.map(\.id) == ["a", "b", "c"])
    }

    @Test func subtasksStayUnderTheirParentInManualOrder() {
        let board = TaskBoard(tasks: tasks, sort: .title)
        #expect(board.open.last?.subtasks.map(\.id) == ["c1", "c2"])
        #expect(board.openCount == 5)
    }

    @Test func subtaskOfAFinishedParentStandsOnItsOwn() {
        var changed = tasks
        changed[2].isCompleted = true
        let board = TaskBoard(tasks: changed, sort: .myOrder)
        // Mixed in by position with the other top-level tasks.
        #expect(board.open.map(\.id) == ["c1", "b", "c2", "a"])
    }

    @Test func todayViewKeepsOnlyWhatIsDueOrOverdue() {
        let today = DayDate(year: 2026, month: 12, day: 2)
        let noon = today.date(in: utc)
        let items = [
            TaskItem(id: "over", title: "Overdue", due: today.adding(days: -3, calendar: utc), position: "1"),
            TaskItem(id: "now", title: "Today", due: today, position: "2"),
            TaskItem(id: "now-sub", title: "Undated subtask", parentID: "now", position: "1"),
            TaskItem(id: "later", title: "Later", due: today.adding(days: 1, calendar: utc), position: "3"),
            TaskItem(id: "none", title: "No date", position: "4"),
            TaskItem(id: "parent", title: "Undated parent", position: "5"),
            TaskItem(id: "due-sub", title: "Due subtask", due: today, parentID: "parent", position: "1"),
            TaskItem(id: "idle-sub", title: "Idle subtask", parentID: "parent", position: "2"),
            TaskItem(id: "done-now", title: "Done today", isCompleted: true, completedAt: noon),
            TaskItem(id: "done-old", title: "Done before", isCompleted: true, completedAt: noon - 3 * 86_400),
        ]
        let board = TaskBoard(tasks: items, sort: .myOrder, filter: .dueNow, today: today, calendar: utc)

        #expect(board.open.map(\.id) == ["over", "now", "parent"])
        // A due task brings all its subtasks; an undated one only the subtasks that are due.
        #expect(board.open[1].subtasks.map(\.id) == ["now-sub"])
        #expect(board.open[2].subtasks.map(\.id) == ["due-sub"])
        #expect(board.openCount == 5)
        #expect(board.completed.map(\.id) == ["done-now"])

        let everything = TaskBoard(tasks: items, sort: .myOrder, filter: .all, today: today, calendar: utc)
        #expect(everything.open.count == 5)
        #expect(everything.completed.count == 2)
    }

    @Test func completedTasksAreNewestFirst() {
        #expect(TaskBoard(tasks: tasks, sort: .myOrder).completed.map(\.id) == ["d2", "d1"])
    }
}

@Suite struct DueLabelTests {
    private let today = DayDate(year: 2026, month: 11, day: 30)  // a Monday

    private func label(_ offset: Int, _ language: Language = .english) -> DueLabel {
        DueLabel(
            due: today.adding(days: offset, calendar: utc), today: today, strings: Strings(language), calendar: utc)
    }

    @Test func namesNearbyDays() {
        #expect(label(0).text == "Today")
        #expect(label(0).isToday)
        #expect(label(1).text == "Tomorrow")
        #expect(label(-1).text == "Yesterday")
        #expect(label(3).text == "Thursday")
        #expect(label(3, .russian).text == "Четверг")
    }

    @Test func showsADateFurtherOut() {
        #expect(label(12).text == "Dec 12")
        #expect(label(12, .russian).text == "12 дек.")
        #expect(label(40).text.contains("2027"))
    }

    @Test func flagsOverdue() {
        #expect(label(-1).isOverdue)
        #expect(label(-9).isOverdue)
        #expect(!label(0).isOverdue)
    }
}

@Suite struct PreferencesTests {
    @Test func panelsSurviveARelaunch() {
        let name = "ledge-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }

        #expect(PreferencesStore(defaults: defaults).panels.isEmpty)
        let panel = PanelConfig(
            listID: "L1", listTitle: "Work", sort: .date, filter: .dueNow, accent: .orange, floatsOnTop: true,
            frame: PanelFrame(x: 10, y: 20, width: 300, height: 400))
        PreferencesStore(defaults: defaults).panels = [panel]
        #expect(PreferencesStore(defaults: defaults).panels == [panel])
    }

    @Test func settingsSavedByAnOlderVersionStillLoad() throws {
        let old =
            #"[{"id":"7F0E7A53-7C0B-4E0B-9C83-0E3B6B0A1F11","listID":"L1","listTitle":"Work","sort":"date","#
            + #""accent":"orange","showsCompleted":false,"completedExpanded":true,"floatsOnTop":true}]"#
        let panels = try JSONDecoder().decode([PanelConfig].self, from: Data(old.utf8))
        #expect(panels.count == 1)
        #expect(panels[0].listID == "L1")
        #expect(panels[0].sort == .date)
        #expect(panels[0].accent == .orange)
        #expect(!panels[0].showsCompleted)
        #expect(panels[0].filter == .all)
        #expect(panels[0].frame == nil)
    }

    @Test func aSecondPanelGetsADifferentColour() {
        #expect(PreferencesStore.nextAccent(after: []) == .blue)
        #expect(PreferencesStore.nextAccent(after: [PanelConfig(accent: .blue)]) == .orange)
    }
}

@Suite struct StringsTests {
    @Test func followsTheMacLanguage() {
        #expect(Language.preferred(from: ["ru-KZ", "en-US"]) == .russian)
        #expect(Language.preferred(from: ["en-GB"]) == .english)
        #expect(Language.preferred(from: []) == .english)
        #expect(Strings(.russian).addTask == "Добавить задачу")
    }
}
