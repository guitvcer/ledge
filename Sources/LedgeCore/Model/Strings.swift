import Foundation

public enum Language: String, Sendable {
    case english
    case russian

    /// Russian when the Mac prefers Russian, English otherwise.
    public static func preferred(from identifiers: [String] = Locale.preferredLanguages) -> Language {
        identifiers.first?.lowercased().hasPrefix("ru") == true ? .russian : .english
    }

    public var locale: Locale { Locale(identifier: self == .russian ? "ru_RU" : "en_US") }
}

/// Every piece of text the app shows, in both languages.
public struct Strings: Equatable, Sendable {
    public let language: Language

    public init(_ language: Language = .preferred()) {
        self.language = language
    }

    private func pick(_ english: String, _ russian: String) -> String {
        language == .russian ? russian : english
    }

    // Panel
    public var addTask: String { pick("Add a task", "Добавить задачу") }
    public var addWithDetails: String {
        pick("Add with a date, details and subtasks", "Добавить с датой, описанием и подзадачами")
    }
    public var titlePlaceholder: String { pick("Title", "Название") }
    public var notesPlaceholder: String { pick("Details", "Описание") }
    public var subtaskPlaceholder: String { pick("Subtask", "Подзадача") }
    public var addSubtask: String { pick("Add a subtask", "Добавить подзадачу") }
    public var addDate: String { pick("Add date", "Добавить дату") }
    public var noDate: String { pick("No date", "Без даты") }
    public var done: String { pick("Done", "Готово") }
    public var deleteTask: String { pick("Delete task", "Удалить задачу") }
    public var edit: String { pick("Edit", "Изменить") }
    public var completed: String { pick("Completed", "Выполненные") }
    public var emptyList: String { pick("Nothing to do here yet", "Здесь пока нет задач") }
    public var chooseList: String { pick("Choose a list", "Выберите список") }
    public var noLists: String { pick("Loading your lists…", "Загружаю ваши списки…") }
    public var today: String { pick("Today", "Сегодня") }
    public var tomorrow: String { pick("Tomorrow", "Завтра") }
    public var yesterday: String { pick("Yesterday", "Вчера") }
    public var markDone: String { pick("Mark as done", "Отметить выполненной") }
    public var markNotDone: String { pick("Mark as not done", "Вернуть в работу") }

    // Panel menu
    public var sortBy: String { pick("Sort by", "Сортировка") }
    public var show: String { pick("Show", "Показывать") }
    public var size: String { pick("Size", "Размер") }
    public var dueNowBadge: String { pick("Today", "Сегодня") }
    public var nothingDue: String { pick("Nothing due today", "На сегодня задач нет") }
    public var resizeHint: String { pick("Drag to resize", "Потяните, чтобы изменить размер") }

    public func name(of filter: TaskFilter) -> String {
        switch filter {
        case .all: return pick("All tasks", "Все задачи")
        case .dueNow: return pick("Today and overdue", "Сегодня и просроченные")
        }
    }

    public func name(of size: PanelSize) -> String {
        switch size {
        case .small: return pick("Small", "Маленький")
        case .medium: return pick("Medium", "Средний")
        case .large: return pick("Large", "Большой")
        }
    }
    public var list: String { pick("List", "Список") }
    public var color: String { pick("Colour", "Цвет") }
    public var showCompleted: String { pick("Show completed", "Показывать выполненные") }
    public var keepOnTop: String { pick("Keep above other windows", "Поверх всех окон") }
    public var removePanel: String { pick("Remove this panel", "Убрать эту панель") }
    public var panelMenu: String { pick("Panel options", "Настройки панели") }

    public func name(of sort: SortMode) -> String {
        switch sort {
        case .myOrder: return pick("My order", "Мой порядок")
        case .date: return pick("Date", "Дата")
        case .title: return pick("Title", "Название")
        }
    }

    public func name(of accent: Accent) -> String {
        switch accent {
        case .blue: return pick("Blue", "Синий")
        case .orange: return pick("Orange", "Оранжевый")
        case .green: return pick("Green", "Зелёный")
        case .purple: return pick("Purple", "Фиолетовый")
        case .red: return pick("Red", "Красный")
        case .graphite: return pick("Graphite", "Графитовый")
        }
    }

    // Problems
    public var signIn: String { pick("Sign in", "Войти") }

    public func describe(_ problem: Problem) -> String {
        switch problem {
        case .offline:
            return pick("No connection. Changes are not saved.", "Нет связи. Изменения не сохранены.")
        case .signedOut:
            return pick("Google signed you out.", "Google завершил вход.")
        case .denied:
            return pick("Google refused access to this list.", "Google не дал доступ к этому списку.")
        case .other(let detail):
            return pick("Google Tasks did not respond: \(detail)", "Google Tasks не ответил: \(detail)")
        }
    }

    // Menu bar
    public var newPanel: String { pick("New panel", "Новая панель") }
    public var launchAtLogin: String { pick("Open at login", "Запускать при входе") }
    public var signOut: String { pick("Sign out of Google", "Выйти из Google") }
    public var connectGoogle: String { pick("Connect Google Tasks…", "Подключить Google Tasks…") }
    public var quit: String { pick("Quit Ledge", "Завершить Ledge") }
    public var editMenu: String { pick("Edit", "Правка") }
    public var windowMenu: String { pick("Window", "Окно") }
    public var minimize: String { pick("Minimise", "Свернуть") }
    public var closeWindow: String { pick("Close window", "Закрыть окно") }

    // Setup window
    public var setupTitle: String { pick("Connect Google Tasks", "Подключите Google Tasks") }
    public var setupIntro: String {
        pick(
            "Google only lets registered apps read your tasks. Register Ledge once in your own Google account, "
                + "then paste the two keys Google gives you.",
            "Google пускает к задачам только зарегистрированные приложения. Один раз зарегистрируйте Ledge "
                + "в своём аккаунте Google и вставьте сюда два ключа, которые он выдаст.")
    }
    public var setupSteps: [String] {
        [
            pick(
                "Create a project and switch on Google Tasks for it.", "Создайте проект и включите в нём Google Tasks."),
            pick(
                "Fill in the app name, choose External, then publish the app.",
                "Укажите название приложения, выберите External и опубликуйте приложение."),
            pick(
                "Create a client of the type Desktop app and copy its two keys.",
                "Создайте клиент типа Desktop app и скопируйте два его ключа."),
        ]
    }
    public var openGoogleConsole: String { pick("Open the Google page", "Открыть страницу Google") }
    public var clientID: String { pick("Client ID", "Client ID") }
    public var clientSecret: String { pick("Client secret", "Client secret") }
    public var signInWithGoogle: String { pick("Sign in with Google", "Войти через Google") }
    public var waitingForBrowser: String {
        pick("Finish signing in in your browser…", "Завершите вход в браузере…")
    }
    public var cancel: String { pick("Cancel", "Отмена") }
    public var copyLink: String { pick("Copy link", "Скопировать ссылку") }
    public var linkCopied: String { pick("Link copied", "Ссылка скопирована") }
    public var wrongBrowserHint: String {
        pick(
            "Opened in the wrong browser profile? Pick \"Use another account\" on the Google page, "
                + "or copy the link into another browser.",
            "Открылся не тот профиль браузера? На странице Google выберите «Сменить аккаунт» "
                + "или скопируйте ссылку в другой браузер.")
    }
    public var signInFailed: String { pick("Sign-in did not finish", "Вход не завершён") }
    public var signedInPage: String {
        pick("Ledge is connected. You can close this tab.", "Ledge подключён. Эту вкладку можно закрыть.")
    }

    public func describe(_ error: AuthError) -> String {
        switch error {
        case .denied:
            return pick("Access was not granted in the browser.", "В браузере доступ не был разрешён.")
        case .stateMismatch, .malformedCallback:
            return pick(
                "The browser returned an unexpected answer. Try again.",
                "Браузер вернул неожиданный ответ. Попробуйте ещё раз.")
        case .expired:
            return pick("The sign-in has expired. Sign in again.", "Вход устарел. Войдите заново.")
        case .rejected(let detail):
            return pick(
                "Google did not accept the keys (\(detail)). Check that both are copied in full.",
                "Google не принял ключи (\(detail)). Проверьте, что оба скопированы целиком.")
        }
    }
}
