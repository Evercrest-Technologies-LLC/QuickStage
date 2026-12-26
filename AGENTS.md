# QuickStage

A Mac app in Swift (AppKit window, SwiftUI content). `app.env` holds its name, version and repo.

- `scripts/build.sh` builds the app, `swift test` tests it, `scripts/shots.sh` takes a picture of every state with sample content, and `scripts/full-screen.sh` checks it over a real full screen window.
- A new `VERSION` in `app.env` becomes a release once it is on main.
- Follow `design/README.md` for anything that shows.
- Nothing the app reads (copies, file names, titles) may leave the Mac, and copies marked private by a password manager are never kept.
- Moving a file back must never replace another file.
