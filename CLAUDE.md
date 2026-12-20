# BuzzMaster

A Mac app (Swift, macOS 13+) for quiz shows: slides on the beamer, up to 10 wireless buzzers, who was first.

Read `docs/status.md` first: what is done and what comes next. Then, as needed:

- `docs/decisions.md`: what the user decided. Do not change these without asking.
- `docs/round-and-live.md`: how a round and Live mode must behave (steps 4 and 5). The rules are in `Round.swift`.
- `docs/protocol.md`: messages between receiver and app, also lights and battery (steps 6 and 7).

## Code

- `Sources/BuzzMasterCore`: shows, slides, blocks, timeline geometry. Foundation only, no windows.
  New rules go here first, with tests in `Tests/BuzzMasterCoreTests`.
- `Sources/BuzzMaster`: the app. SwiftUI, with AppKit where the mouse matters.
  - `AppModel.swift`: all state and every user action, with undo and saving
  - `Timeline.swift`: the timeline (AppKit drawing and dragging)
  - `SlidesView.swift`: top bar, preview, strip, panel C
  - `ContentView.swift`: window, sidebar, Devices, window-wide keys
  - `Renderer.swift`: PDF pages and images to pictures, in the background
  - `LivePanel.swift`: panel C while live: first team, teams with points, Reset
  - `Beamer.swift`: the slide on the second display, a window that never takes the keyboard
- `Tests/BuzzMasterTests`: real mouse and key events on a real window; also takes pictures of it.

## Build and test

- On a Mac: `swift test`, `./build.sh` (Command Line Tools are enough; app in `dist/`).
- Without a Mac: `scripts/linux-swift.sh` tests the core on Linux (root, about 5 minutes the first time).
  The app itself only compiles on a Mac, so push and let GitHub build it:
  1. Commit on the branch `swift-app` and push.
  2. `scripts/ci.sh` waits for the build and prints errors. Run it again if it says "still".
  3. `scripts/results.sh` fetches `BuzzMaster.zip` and the window pictures into `build-output/`. Look at the pictures.
  4. When everything passes: `git push origin swift-app:main`.

## Conventions

- Plain, short code and comments. No extra libraries.
- Text in the app is English, short and friendly, for people who are not technical.
- A change to the saved file: raise `Show.currentFormat` and keep reading older formats.
- New version: both version numbers in `Support/Info.plist`, and `README.md`.
- At the end of a session, update `docs/status.md`, and `docs/decisions.md` if something was decided.
- This repository is public: no private details, no hardware files without asking.

## Learned the hard way

- macOS puts the cursor into the first text field at start, which swallows the arrow keys. `WindowEvents` clears it.
- A SwiftUI `TextField(value:format:)` loses its number on a click elsewhere. Save while typing, see `NumberRow`.
- AppKit does not keep tooltip owners alive; `Timeline.swift` holds them in `tips`.
- `NSImage.draw` ignores the context's alpha; pass `fraction`.
- During a drag, use the event's position, not the real mouse: there is none in tests.
- `Picture` clashes with an old Apple type.
- GitHub's Apple chip machines were full for hours, so the build uses `macos-26-intel`.
- GitHub's artifact storage may be blocked for Claude. That is why results go to the branch `build-output`.
