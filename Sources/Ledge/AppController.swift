import AppKit
import LedgeCore
import LedgeUI

/// Ties everything together: the Google connection, the panels and the menus.
@MainActor
final class AppController {
    private let strings = Strings()
    private let accounts: any AccountStore = FileAccountStore.standard()
    private let preferences = PreferencesStore()

    private var service: (any TasksService)?
    private var lists: [TaskList] = []
    private var panels: [PanelController] = []
    private var appMenu: AppMenu?
    private var signIn: SignInFlow?
    private var refreshTimer: Timer?

    /// Builds the menu bar item and one panel without showing anything or contacting Google,
    /// so a broken build is caught before it reaches the Applications folder.
    func selfCheck() {
        let menu = AppMenu(strings: strings, controller: self)
        NSApp.mainMenu = menu.menu
        let panel = PanelController(config: PanelConfig(), strings: strings, index: 0)
        panel.model.lists = [TaskList(id: "check", title: "Check")]
        panel.model.select(TaskList(id: "check", title: "Check"))
        panel.close()
    }

    func start() {
        let menu = AppMenu(strings: strings, controller: self)
        appMenu = menu
        NSApp.mainMenu = menu.menu
        signIn = SignInFlow(strings: strings, accounts: accounts) { [weak self] account in
            self?.connect(account)
        }

        if let account = accounts.load(), account.credentials != nil {
            connect(account)
        } else {
            signIn?.show(prefilledWith: accounts.load()?.client)
        }

        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshAll() }
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshAll() }
        }
    }

    var isConnected: Bool { service != nil }

    // MARK: Google connection

    private func connect(_ account: Account) {
        guard let credentials = account.credentials else { return }
        let session = AuthSession(client: account.client, credentials: credentials, store: accounts)
        service = GoogleTasksAPI { force in try await session.accessToken(forceRefresh: force) }

        if panels.isEmpty {
            var saved = preferences.panels
            if saved.isEmpty { saved = [PanelConfig()] }
            for config in saved { open(config) }
            savePanels()
        } else {
            // Signed in again after Google ended the session: give every panel a fresh connection.
            for panel in panels { attachStore(to: panel) }
        }
        refreshAll()
    }

    func signOut() {
        let client = accounts.load()?.client
        accounts.clear()
        if let client { try? accounts.save(Account(client: client)) }
        service = nil
        lists = []
        for panel in panels { panel.close() }
        panels = []
        signIn?.show(prefilledWith: client)
    }

    func showSignIn() {
        signIn?.show(prefilledWith: accounts.load()?.client)
    }

    // MARK: Panels

    /// Brings every panel back on screen, including closed and minimised ones.
    func showAllPanels() {
        guard isConnected else { return showSignIn() }
        if panels.isEmpty { return addPanel() }
        for panel in panels { panel.show() }
    }

    func addPanel() {
        guard isConnected else { return showSignIn() }
        let config = PanelConfig(accent: PreferencesStore.nextAccent(after: panels.map(\.model.config)))
        open(config)
        savePanels()
        refreshAll()
    }

    private func open(_ config: PanelConfig) {
        let panel = PanelController(config: config, strings: strings, index: panels.count)
        panel.model.lists = lists
        panel.model.actions.refresh = { [weak self] in self?.refreshAll() }
        panel.model.actions.signIn = { [weak self] in self?.showSignIn() }
        panel.model.actions.resize = { [weak panel] size in panel?.resize(to: size) }
        panel.model.actions.remove = { [weak self, weak panel] in
            guard let self, let panel else { return }
            panel.close()
            self.panels.removeAll { $0 === panel }
            self.savePanels()
        }
        panel.onChange = { [weak self, weak panel] old, new in
            guard let self, let panel else { return }
            if old.listID != new.listID {
                self.attachStore(to: panel)
                self.refresh(panel)
            }
            self.savePanels()
        }
        panels.append(panel)
        attachStore(to: panel)
        panel.show()
    }

    private func attachStore(to panel: PanelController) {
        guard let service, let listID = panel.model.config.listID else {
            panel.model.store = nil
            return
        }
        panel.model.store = TaskStore(listID: listID, service: service)
    }

    private func savePanels() {
        preferences.panels = panels.map(\.model.config)
    }

    // MARK: Refreshing

    func refreshAll() {
        guard let service else { return }
        let today = DayDate(Date())
        for panel in panels {
            panel.model.today = today
            refresh(panel)
        }
        Task {
            guard let fresh = try? await service.lists() else { return }
            self.lists = fresh
            for panel in self.panels { self.reconcile(panel, with: fresh) }
        }
    }

    private func refresh(_ panel: PanelController) {
        guard let store = panel.model.store else { return }
        Task { await store.refresh() }
    }

    /// Keeps a panel in step with the lists that exist in Google right now.
    private func reconcile(_ panel: PanelController, with lists: [TaskList]) {
        let model = panel.model
        model.lists = lists
        if let current = lists.first(where: { $0.id == model.config.listID }) {
            model.config.listTitle = current.title
        } else if model.config.listID == nil, panels.count == 1, let first = lists.first {
            // First launch: start on the main list instead of an empty chooser.
            model.select(first)
        } else if model.config.listID != nil {
            // The list was deleted in Google; ask which one to show instead.
            model.store = nil
            model.config.listID = nil
            model.config.listTitle = ""
        }
    }
}
