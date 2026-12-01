import AppKit
import Foundation
import Testing

@testable import LedgeCore
@testable import LedgeUI

/// A pretend Google Tasks that lives in memory.
actor MemoryService: TasksService {
    private(set) var stored: [TaskItem]
    private var counter = 0

    init(_ tasks: [TaskItem]) {
        stored = tasks
    }

    func seed(_ task: TaskItem) { stored.append(task) }

    func lists() async throws -> [TaskList] { [] }
    func tasks(in listID: String) async throws -> [TaskItem] { stored }

    func create(_ fields: TaskFields, in listID: String, parent: String?, previous: String?) async throws -> TaskItem {
        counter += 1
        let task = TaskItem(
            id: "g\(counter)", title: fields.title, notes: fields.notes, due: fields.due, parentID: parent,
            position: previous == nil ? "0" : "9\(counter)")
        stored.append(task)
        return task
    }

    func update(_ taskID: String, in listID: String, to fields: TaskFields) async throws -> TaskItem {
        let index = stored.firstIndex { $0.id == taskID }!
        stored[index].title = fields.title
        stored[index].notes = fields.notes
        stored[index].due = fields.due
        return stored[index]
    }

    func setCompleted(_ completed: Bool, taskID: String, in listID: String) async throws -> TaskItem {
        let index = stored.firstIndex { $0.id == taskID }!
        stored[index].isCompleted = completed
        return stored[index]
    }

    func delete(_ taskID: String, in listID: String) async throws {
        stored.removeAll { $0.id == taskID }
    }
}

@MainActor
@Suite struct PanelModelTests {
    private let seed = [
        TaskItem(id: "a", title: "Report", position: "1"),
        TaskItem(id: "b", title: "Call", notes: "evening", due: DayDate(year: 2026, month: 12, day: 2), position: "2"),
    ]

    private func panel() -> (PanelModel, MemoryService) {
        let service = MemoryService(seed)
        let store = TaskStore(listID: "L", service: service, tasks: seed)
        let config = PanelConfig(listID: "L", listTitle: "Personal")
        return (PanelModel(config: config, store: store, today: DayDate(year: 2026, month: 11, day: 30)), service)
    }

    @Test func savingANewTaskLeavesTheEditorReadyForTheNext() async {
        let (model, service) = panel()
        model.startNewTask()
        let firstDraft = model.draft.id
        model.draft.title = "Trip"
        model.draft.subtasks = [.init(text: "Tickets")]
        await model.commit()?.value

        #expect(model.editing == .newTask)
        #expect(model.draft.isBlank)
        #expect(model.draft.id != firstDraft)
        #expect(await service.stored.map(\.title) == ["Report", "Call", "Trip", "Tickets"])
        #expect(model.board.open.first?.task.title == "Trip")
        #expect(model.board.openCount == 4)
    }

    @Test func typingATitleAndPressingReturnAddsTheTaskAtOnce() async {
        let (model, service) = panel()
        model.quickTitle = "  Buy milk "
        await model.quickAdd()?.value

        #expect(model.quickTitle.isEmpty)
        #expect(model.editing == nil)
        #expect(await service.stored.last?.title == "Buy milk")
        #expect(await service.stored.last?.due == nil)
        #expect(model.board.open.first?.task.title == "Buy milk")

        model.quickTitle = "   "
        #expect(model.quickAdd() == nil)
        #expect(await service.stored.count == 3)

        // In the "today" view the quick task is dated today so it stays visible.
        model.config.filter = .dueNow
        model.quickTitle = "Pay rent"
        await model.quickAdd()?.value
        #expect(await service.stored.last?.due == model.today)
    }

    @Test func theFullFormContinuesFromWhatWasTyped() {
        let (model, _) = panel()
        model.quickTitle = "Trip"
        model.expandQuickAdd()
        #expect(model.editing == .newTask)
        #expect(model.draft.title == "Trip")
        #expect(model.quickTitle.isEmpty)
    }

    @Test func savingAnEmptyNewTaskJustClosesTheEditor() {
        let (model, _) = panel()
        model.startNewTask()
        #expect(model.commit() == nil)
        #expect(model.editing == nil)
    }

    @Test func editingATaskStartsFromItsCurrentValues() async {
        let (model, service) = panel()
        model.startEditing(seed[1])
        #expect(model.editing == .task("b"))
        #expect(model.draft.title == "Call")
        #expect(model.draft.notes == "evening")
        #expect(model.draft.due == seed[1].due)

        model.draft.title = "Call mum"
        model.draft.due = nil
        await model.commit()?.value
        #expect(model.editing == nil)
        #expect(await service.stored[1].title == "Call mum")
        #expect(await service.stored[1].due == nil)
    }

    @Test func clearingTheTitleWhileEditingKeepsTheTask() async {
        let (model, service) = panel()
        model.startEditing(seed[0])
        model.draft.title = "  "
        #expect(model.commit() == nil)
        #expect(await service.stored[0].title == "Report")
    }

    @Test func openingAnotherTaskSavesTheOneBeingEdited() async {
        let (model, service) = panel()
        model.startEditing(seed[0])
        model.draft.title = "Annual report"
        model.startEditing(seed[1])
        #expect(model.editing == .task("b"))
        while await service.stored[0].title == "Report" { await Task.yield() }
        #expect(await service.stored[0].title == "Annual report")
    }

    @Test func aSubtaskIsAddedUnderItsParent() async {
        let (model, service) = panel()
        model.startSubtask(of: seed[0])
        model.draft.title = "Numbers"
        await model.commit()?.value
        #expect(model.editing == .newSubtask(parent: "a"))
        #expect(await service.stored.last?.parentID == "a")
        #expect(model.board.open.first?.subtasks.map(\.title) == ["Numbers"])
    }

    @Test func tickingAndDeleting() async {
        let (model, service) = panel()
        await model.toggle(seed[0])?.value
        #expect(model.board.open.map(\.id) == ["b"])
        #expect(model.board.completed.map(\.id) == ["a"])

        model.startEditing(seed[1])
        await model.delete(seed[1])?.value
        #expect(model.editing == nil)
        #expect(await service.stored.map(\.id) == ["a"])
    }

    @Test func quickDateFromTheMenu() async {
        let (model, service) = panel()
        await model.setDue(model.today, for: seed[0])?.value
        #expect(await service.stored[0].due == DayDate(year: 2026, month: 11, day: 30))
        #expect(model.dueLabel(for: model.today).isToday)
    }

    @Test func theTodayViewShowsOnlyDueTasksAndDatesNewOnesToday() async {
        let (model, service) = panel()
        let overdue = TaskItem(
            id: "o", title: "Overdue", due: DayDate(year: 2026, month: 11, day: 20), position: "0")
        await service.seed(overdue)
        await model.store?.refresh()
        #expect(model.board.open.map(\.id) == ["o", "a", "b"])

        model.config.filter = .dueNow
        #expect(model.board.open.map(\.id) == ["o"])

        model.startNewTask()
        #expect(model.draft.due == model.today)
        model.draft.title = "Pay rent"
        await model.commit()?.value
        #expect(model.draft.due == model.today)
        #expect(model.board.open.map(\.task.title) == ["Pay rent", "Overdue"])

        model.config.filter = .all
        model.startNewTask()
        #expect(model.draft.due == nil)
    }

    @Test func finishedTasksCannotBeOpenedForEditing() {
        let (model, _) = panel()
        model.startEditing(TaskItem(id: "x", title: "Done", isCompleted: true))
        #expect(model.editing == nil)
    }

    @Test func choosingAListIsReportedOnce() {
        let (model, _) = panel()
        var changes: [PanelConfig] = []
        model.onConfigChange = { changes.append($0) }
        model.startNewTask()

        model.select(TaskList(id: "W", title: "Work"))
        #expect(model.config.listID == "W")
        #expect(model.config.listTitle == "Work")
        #expect(model.editing == nil)
        #expect(changes.last?.listTitle == "Work")

        let count = changes.count
        model.select(TaskList(id: "W", title: "Work"))
        model.config.sort = model.config.sort
        #expect(changes.count == count)
    }
}

@MainActor
@Suite struct PanelWindowTests {
    @Test func restsOnTheDesktopLikeAWidgetOrFloatsAboveEverything() {
        let model = PanelModel(config: PanelConfig())
        let window = PanelWindow(model: model)
        #expect(window.canBecomeKey)
        // Beneath ordinary windows, on every Space, and left alone by Stage Manager and Mission Control.
        #expect(window.level.rawValue < NSWindow.Level.normal.rawValue)
        #expect(window.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(window.collectionBehavior.contains(.stationary))
        #expect(window.styleMask.contains(.nonactivatingPanel))

        window.setFloating(true)
        #expect(window.level == .floating)
        #expect(window.collectionBehavior.contains(.canJoinAllSpaces))
        window.close()
    }

    @Test func aSavedPlaceIsUsedOnlyIfStillOnAScreen() {
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let onScreen = PanelFrame(x: 1000, y: 300, width: 300, height: 420)
        #expect(onScreen.visibleRect(on: [screen]) == onScreen.rect)

        // Left behind on a monitor that is no longer connected.
        #expect(PanelFrame(x: 2000, y: 300, width: 300, height: 420).visibleRect(on: [screen]) == nil)
        // Too small to be usable: grown back to the minimum.
        #expect(
            PanelFrame(x: 100, y: 300, width: 50, height: 50).visibleRect(on: [screen])?.size == PanelWindow.minimumSize
        )
    }

    @Test func presetSizesKeepTheTopLeftCornerInPlace() {
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let start = NSRect(x: 500, y: 300, width: 300, height: 420)
        for preset in PanelSize.allCases {
            #expect(preset.size.width >= PanelWindow.minimumSize.width)
            #expect(preset.size.height >= PanelWindow.minimumSize.height)
            let result = start.resized(to: preset.size, within: screen)
            #expect(result.size == preset.size)
            #expect(result.minX == start.minX)
            #expect(result.maxY == start.maxY)
        }
        #expect(PanelSize.small.size.height < PanelSize.medium.size.height)
        #expect(PanelSize.medium.size.height < PanelSize.large.size.height)

        // Near the bottom-right corner of the screen a bigger size is pulled back into view.
        let cornered = NSRect(x: 1200, y: 20, width: 240, height: 200).resized(to: PanelSize.large.size, within: screen)
        #expect(cornered.maxX <= screen.maxX)
        #expect(cornered.minY >= screen.minY)
    }

    @Test func newPanelsLineUpFromTheTopRight() {
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let first = PanelFrame.initial(index: 0, in: screen).rect
        let second = PanelFrame.initial(index: 1, in: screen).rect
        #expect(first.maxX == 1416)
        #expect(first.maxY == 876)
        #expect(second.maxX == first.minX - 16)
        #expect(PanelFrame.initial(index: 20, in: screen).rect.minX == 24)
    }
}

@MainActor
@Suite struct SetupModelTests {
    @Test func signInNeedsBothKeys() {
        let model = SetupModel()
        var received: OAuthClient?
        model.onSignIn = { received = $0 }

        model.clientID = " id "
        model.signIn()
        #expect(!model.canSignIn)
        #expect(received == nil)

        model.clientSecret = "secret"
        model.signIn()
        #expect(received == OAuthClient(clientID: "id", clientSecret: "secret"))

        model.status = .waiting
        #expect(!model.canSignIn)
    }

    @Test func theSignInLinkCanBeCopiedForAnotherBrowser() {
        let model = SetupModel()
        var copied: URL?
        model.onCopyLink = { copied = $0 }

        model.copyLink()
        #expect(copied == nil)

        model.signInLink = URL(string: "https://accounts.google.com/o/oauth2/v2/auth?x=1")
        model.copyLink()
        #expect(copied == model.signInLink)
        #expect(model.linkCopied)
    }
}
