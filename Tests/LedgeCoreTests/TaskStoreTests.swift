import Foundation
import Testing

@testable import LedgeCore

@MainActor
@Suite struct TaskStoreTests {
    private let seed = [
        TaskItem(id: "p", title: "Report", position: "00001"),
        TaskItem(id: "s1", title: "Numbers", parentID: "p", position: "00001"),
        TaskItem(id: "s2", title: "Summary", parentID: "p", position: "00002"),
        TaskItem(id: "q", title: "Call", position: "00002"),
    ]

    private func store(_ service: FakeService) -> TaskStore {
        TaskStore(listID: "L", service: service, now: { Date(timeIntervalSince1970: 500) })
    }

    @Test func loadsTheList() async {
        let store = store(FakeService(seed))
        #expect(store.phase == .idle)
        await store.refresh()
        #expect(store.phase == .ready)
        #expect(store.tasks == seed)
        #expect(store.problem == nil)
    }

    @Test func aNewTaskGoesFirstWithItsSubtasksInTypedOrder() async {
        let service = FakeService(seed)
        let store = store(service)
        await store.refresh()

        let fields = TaskFields(title: "  Trip  ", notes: " pack ", due: DayDate(year: 2026, month: 12, day: 4))
        await store.add(TaskDraft(fields: fields, subtasks: ["Tickets", " ", "Hotel"]))

        #expect(
            await service.log == [
                "create Trip parent=- previous=-",
                "create Tickets parent=g1 previous=-",
                "create Hotel parent=g1 previous=g2",
            ])
        let board = TaskBoard(tasks: store.tasks, sort: .myOrder)
        #expect(board.open.first?.task.title == "Trip")
        #expect(board.open.first?.task.notes == "pack")
        #expect(board.open.first?.subtasks.map(\.title) == ["Tickets", "Hotel"])
        #expect(store.tasks.filter(\.isLocalOnly).isEmpty)
    }

    @Test func aBlankTitleAddsNothing() async {
        let service = FakeService(seed)
        let store = store(service)
        await store.add(TaskDraft(fields: TaskFields(title: "   ")))
        #expect(await service.log.isEmpty)
    }

    @Test func aNewSubtaskGoesAfterExistingOnes() async {
        let service = FakeService(seed)
        let store = store(service)
        await store.refresh()
        await store.add(TaskDraft(fields: TaskFields(title: "Charts")), parent: "p")
        #expect(await service.log == ["create Charts parent=p previous=s2"])
        #expect(
            TaskBoard(tasks: store.tasks, sort: .myOrder).open.first?.subtasks.map(\.title)
                == ["Numbers", "Summary", "Charts"])
    }

    @Test func editingSavesFieldsAndAppendsNewSubtasks() async {
        let service = FakeService(seed)
        let store = store(service)
        await store.refresh()

        await store.update("q", to: TaskFields(title: "Call mum", notes: "evening"), newSubtasks: ["Find number"])
        #expect(await service.log == ["update q", "create Find number parent=q previous=-"])
        #expect(store.tasks.first { $0.id == "q" }?.title == "Call mum")

        // Nothing changed, so nothing is sent.
        await store.update("q", to: TaskFields(title: "Call mum", notes: "evening"))
        #expect(await service.log.count == 2)
    }

    @Test func finishingATaskFinishesItsSubtasks() async {
        let service = FakeService(seed)
        let store = store(service)
        await store.refresh()
        await store.setCompleted(true, taskID: "p")

        #expect(await service.log == ["complete p true", "complete s1 true", "complete s2 true"])
        let board = TaskBoard(tasks: store.tasks, sort: .myOrder)
        #expect(board.open.map(\.id) == ["q"])
        #expect(board.completed.count == 3)

        await store.setCompleted(false, taskID: "p")
        #expect(TaskBoard(tasks: store.tasks, sort: .myOrder).open.map(\.id) == ["p", "q"])
    }

    @Test func deletingATaskRemovesItsSubtasks() async {
        let service = FakeService(seed)
        let store = store(service)
        await store.refresh()
        await store.delete("p")
        #expect(await service.log == ["delete s1", "delete s2", "delete p"])
        #expect(store.tasks.map(\.id) == ["q"])
    }

    @Test func aFailedChangeIsUndoneAndExplained() async {
        let service = FakeService(seed)
        let store = store(service)
        await store.refresh()
        await service.failFromNowOn()

        await store.setCompleted(true, taskID: "q")
        #expect(store.tasks == seed)
        #expect(store.problem == .offline)

        await store.add(TaskDraft(fields: TaskFields(title: "Lost")))
        #expect(store.tasks == seed)
        #expect(store.problem == .offline)
    }

    @Test func anAnswerOlderThanALocalChangeIsIgnored() async {
        let service = FakeService(seed)
        let store = store(service)
        await store.refresh()

        await service.holdNext()
        let slowRefresh = Task { await store.refresh() }
        while await !service.isHolding { await Task.yield() }
        await store.add(TaskDraft(fields: TaskFields(title: "Fresh")))
        await service.release()
        await slowRefresh.value

        #expect(store.tasks.contains { $0.title == "Fresh" })
        await store.refresh()
        #expect(store.tasks.contains { $0.title == "Fresh" })
    }

    @Test func tasksNotYetConfirmedByGoogleCannotBeChanged() async {
        let service = FakeService()
        let store = TaskStore(
            listID: "L", service: service, tasks: [TaskItem(id: "local-1", title: "Pending")])
        await store.setCompleted(true, taskID: "local-1")
        await store.delete("local-1")
        #expect(await service.log.isEmpty)
        #expect(store.tasks.count == 1)
    }
}
