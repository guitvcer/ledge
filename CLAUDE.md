# Ledge — notes for Claude

A free desktop panel for Google Tasks on macOS: a glass, widget-styled window per task list. Panels behave like system widgets (desktop level, every Space, not in the Dock or ⌘Tab); only the setup window turns Ledge into an ordinary app while it is open, so it cannot get lost behind other windows. The owner asked for exactly this split — do not make the panels ordinary windows.

- Run `make check` after every change; it must stay green with no warnings.
- `swift test`/`swift build` need `--build-system native` and the Testing framework paths from the Makefile — use the make targets.
- Verify visual changes with `make preview` and look at `build/preview.png` (screen capture is not permitted on this Mac). Do not launch the app or open images on the owner's screen unless asked.
- `make app` builds `build/Ledge.app` and runs its `--self-check`; `make install` replaces /Applications/Ledge.app and relaunches it (`scripts/install.sh --no-launch` installs quietly).
- The toolchain is Command Line Tools only (no Xcode). Its SwiftUI lacks the `@State` macro plug-in: declare view state as `private let x = State(initialValue: …)` and use `.wrappedValue` / `.projectedValue`. `@Bindable`, `@FocusState` and `@Observable` work normally.

## Layout

- `Sources/LedgeCore` — no UI: task model and sorting (`Model/`), Google Tasks client (`Google/`), sign-in (`Auth/`), the per-list store with optimistic changes (`Store/`). Every user-facing string lives in `Model/Strings.swift`, in English and Russian.
- `Sources/LedgeUI` — the panel's SwiftUI views, `PanelModel` (what the user is doing in a panel), `PanelWindow` (the glass window), the setup window's view.
- `Sources/Ledge` — the app: `AppController` wires Google, panels and the menus (menu bar item + app menu) together.
- `Sources/LedgePreview` — renders sample panels to a PNG.

## Facts about Google Tasks worth knowing

- The owner registers his own Google client (Desktop app type) and pastes its ID and secret into the setup window; they and the tokens are stored in `~/Library/Application Support/Ledge/account.json` (mode 600).
- The API has dates but no time of day, no starred flag and no repeat rules — those cannot be shown or set.
- Subtasks go one level deep only.
