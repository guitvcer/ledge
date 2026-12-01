# Ledge

A free desktop widget for Google Tasks on macOS. Each panel is a glass, widget-styled window that shows one
task list and rests on your desktop.

- Type a title and press Return to add a task; open the full form for a date, details and subtasks.
- Tick tasks off, edit them in place, sort by your own order, date or title.
- Show everything, or only what is due today and overdue.
- Several panels, each with its own list, colour and size.
- Syncs with Google Tasks every minute, so the same tasks are on your phone.

## Install

```
make install
```

On first launch Ledge asks for a Google client ID and secret. Create them once in the Google Cloud console:
enable the Google Tasks API, set up the consent screen as External (add yourself as a test user, or publish
it), then create an OAuth client of the type "Desktop app".

## Develop

`make check` runs the linter and the tests. `make preview` renders the panel to `build/preview.png`.
