# BuzzMaster

A Mac app for quiz shows: slides on the beamer, up to 10 wireless buzzers, and who was first.
Runs on macOS 13 or newer.

Version 0.4 has shows, slides, buzzer blocks and Live mode with the beamer. Until the USB
receiver is built, the keys 1 to 9 and 0 stand in for buzzers 1 to 10.

## Build

    ./build.sh

Needs Apple's Command Line Tools (`xcode-select --install`). The app ends up in `dist`.
GitHub also builds it after every change and keeps the newest `BuzzMaster.zip` on the branch `build-output`.

## Use

- **Link Folder:** choose a folder with PDFs or images. Subfolders are not read.
- **Add slides:** drag files into the timeline, or double-click them. A PDF adds one slide per page.
- **Reorder:** drag a slide. Esc cancels.
- **Remove:** click a slide and press Delete. Cmd+Z brings it back.
- **Canva:** Share, Download, PDF. Animations and videos become still pictures.
- **Buzzers:** drag "Buzzers active" under a slide. Pull its ends over more slides, click it to set
  answer time and points, press Delete to remove it.
- **Lock after a wrong answer:** in the block settings, "until Reset" or for some seconds.
- **Change slide:** left and right arrow keys, or Page Up and Page Down.
- **Live:** Start shows the slides on the second display and sets all points to 0. The first team
  to buzz appears in red with its countdown: click Right or Wrong. Reset opens the buzzers again.
  Click a team's points to correct them. Stop goes back to editing.
- **Brightness:** under Devices, for all buzzers.
- **Rename a show:** click the title. **Delete it:** right-click it in the sidebar.

Shows are saved at once in `~/Library/Application Support/BuzzMaster/shows`. BuzzMaster never
changes or copies your PDFs and images, so keep them in their folder.

## Code

- `Sources/BuzzMasterCore`: shows, slides, saving. No windows, tested on any system.
- `Sources/BuzzMaster`: the Mac app.
- `docs`: status, decisions and what comes next. `CLAUDE.md`: how to work on this with Claude.
- `scripts`: waiting for GitHub builds, fetching their results, testing on Linux.
