// Draws the panel with sample tasks, in light and dark, into one PNG — a way to judge the design
// without screen capture. Usage: LedgePreview <out.png>
import AppKit
import LedgeCore
import LedgeUI
import SwiftUI

/// A stand-in for Google: the preview never talks to the network.
struct NoService: TasksService {
    func lists() async throws -> [TaskList] { [] }
    func tasks(in listID: String) async throws -> [TaskItem] { [] }
    func create(_ fields: TaskFields, in listID: String, parent: String?, previous: String?) async throws -> TaskItem {
        TaskItem(id: UUID().uuidString, title: fields.title)
    }
    func update(_ taskID: String, in listID: String, to fields: TaskFields) async throws -> TaskItem {
        TaskItem(id: taskID, title: fields.title)
    }
    func setCompleted(_ completed: Bool, taskID: String, in listID: String) async throws -> TaskItem {
        TaskItem(id: taskID, title: "")
    }
    func delete(_ taskID: String, in listID: String) async throws {}
}

@MainActor
enum Sample {
    static let today = DayDate(year: 2026, month: 11, day: 30)
    static let strings = Strings(.russian)
    static let lists = [TaskList(id: "personal", title: "Личное"), TaskList(id: "work", title: "Работа")]

    static let personal = [
        TaskItem(id: "1", title: "Забрать посылку на почте", due: today, position: "1"),
        TaskItem(
            id: "2", title: "Купить билеты в Астану", notes: "Утренний рейс, место у окна",
            due: today.adding(days: 1), position: "2"),
        TaskItem(id: "3", title: "Собраться в поездку", due: today.adding(days: 4), position: "3"),
        TaskItem(id: "3a", title: "Зарядка и переходник", parentID: "3", position: "1"),
        TaskItem(id: "3b", title: "Документы", parentID: "3", position: "2"),
        TaskItem(id: "4", title: "Продлить страховку на машину", due: today.adding(days: -2), position: "4"),
        TaskItem(id: "5", title: "Позвонить бабушке", position: "5"),
        TaskItem(id: "6", title: "Оплатить интернет", isCompleted: true, completedAt: Date(), position: "6"),
        TaskItem(
            id: "7", title: "Записаться к стоматологу", isCompleted: true, completedAt: Date() - 60, position: "7"),
    ]

    static let work = [
        TaskItem(id: "w1", title: "Отчёт за ноябрь", due: today.adding(days: 2), position: "1"),
        TaskItem(id: "w1a", title: "Собрать цифры по воронке", parentID: "w1", position: "1"),
        TaskItem(id: "w2", title: "Ревью задач команды", notes: "До созвона в четверг", position: "2"),
        TaskItem(id: "w3", title: "Обновить доступы в хранилище", position: "3"),
    ]

    static func panel(
        _ list: TaskList, _ tasks: [TaskItem]?, accent: Accent, expanded: Bool = false,
        problem: Bool = false
    ) -> PanelModel {
        let store = tasks.map { TaskStore(listID: list.id, service: NoService(), tasks: $0) }
        let config = PanelConfig(
            listID: tasks == nil ? nil : list.id, listTitle: list.title, accent: accent, completedExpanded: expanded)
        let model = PanelModel(config: config, store: store, today: today, strings: strings)
        model.lists = lists
        return model
    }
}

@MainActor
func snapshot(_ view: some View, size: NSSize, dark: Bool) -> NSBitmapImageRep {
    let hosting = NSHostingView(rootView: view)
    hosting.frame = NSRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.contentView = hosting
    hosting.layoutSubtreeIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.4))

    let scale = 2
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    hosting.cacheDisplay(in: hosting.bounds, to: rep)
    return rep
}

/// A panel on imitation glass over an imitation wallpaper.
struct Stage: View {
    var dark: Bool
    var panels: [PanelModel]

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            ForEach(panels) { model in
                PanelView(model: model)
                    .frame(width: PanelWindow.defaultSize.width, height: PanelWindow.defaultSize.height)
                    .background(dark ? Color(white: 0.16).opacity(0.82) : Color.white.opacity(0.78))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
            }
        }
        .padding(36)
        .background(
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.10, green: 0.14, blue: 0.30), Color(red: 0.36, green: 0.16, blue: 0.34)]
                    : [Color(red: 0.55, green: 0.75, blue: 0.95), Color(red: 0.96, green: 0.78, blue: 0.62)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

@MainActor
func render(to url: URL) throws {
    _ = NSApplication.shared

    let editing = Sample.panel(Sample.lists[1], Sample.work, accent: .orange)
    editing.startNewTask()
    editing.draft.title = "Подготовить демо для команды"
    editing.draft.notes = "Показать новый сценарий оплаты"
    editing.draft.due = Sample.today.adding(days: 3)
    editing.draft.subtasks = [.init(text: "Собрать тестовые данные"), .init(text: "")]

    let dueNow = Sample.panel(Sample.lists[0], Sample.personal, accent: .blue)
    dueNow.config.filter = .dueNow

    let rows: [(Bool, [PanelModel])] = [
        (
            false,
            [
                Sample.panel(Sample.lists[0], Sample.personal, accent: .blue, expanded: true),
                editing,
                Sample.panel(Sample.lists[0], nil, accent: .green),
            ]
        ),
        (
            true,
            [
                dueNow,
                Sample.panel(Sample.lists[1], Sample.work, accent: .orange),
                Sample.panel(Sample.lists[1], [], accent: .purple),
            ]
        ),
    ]
    let width = PanelWindow.defaultSize.width * 3 + 28 * 2 + 72
    let height = PanelWindow.defaultSize.height + 72
    let setupSize = NSSize(width: 460, height: 560)

    let sheet = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(width) * 2, pixelsHigh: Int(height * 2 + setupSize.height) * 2,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    sheet.size = NSSize(width: width, height: height * 2 + setupSize.height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheet)
    NSColor.windowBackgroundColor.setFill()
    NSRect(origin: .zero, size: sheet.size).fill()
    for (index, row) in rows.enumerated() {
        let image = snapshot(Stage(dark: row.0, panels: row.1), size: NSSize(width: width, height: height), dark: row.0)
        image.draw(in: NSRect(x: 0, y: sheet.size.height - height * CGFloat(index + 1), width: width, height: height))
    }
    let setup = SetupModel(strings: Sample.strings)
    setup.clientID = "1234567890-abcdefg.apps.googleusercontent.com"
    setup.clientSecret = "GOCSPX-sample"
    setup.status = .waiting
    setup.signInLink = URL(string: "https://accounts.google.com")
    for (index, dark) in [false, true].enumerated() {
        let image = snapshot(
            SetupView(model: setup).background(Color(nsColor: .windowBackgroundColor)), size: setupSize, dark: dark)
        image.draw(
            in: NSRect(
                x: CGFloat(index) * (setupSize.width + 20), y: 0, width: setupSize.width, height: setupSize.height))
    }
    NSGraphicsContext.restoreGraphicsState()

    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try sheet.representation(using: .png, properties: [:])!.write(to: url)
}

let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "preview.png")
try render(to: output)
print("Wrote \(output.path)")
