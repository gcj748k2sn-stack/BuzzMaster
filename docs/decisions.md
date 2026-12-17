# Decisions

## By the user

**App**
- Swift, because other Mac users should be able to install it.
- Sidebar with Devices and Slides. The lines under Slides are saved shows.
- Logo: top view of the buzzer, ten corners, pastel red `#E9776E`, LED openings in the background color.

**Slides, Edit mode**
- Slides come from PDF or images.
- Top bar: title left, start/stop right. Preview with a Current/Next dropdown.
- Strip between preview and timeline, full width: only Previous slide and Next slide, each arrow in its own box.
- Right panel with two tabs: Sources (linked folder) and Buzzer settings (block to drag down).
- Only one kind of block, "Buzzers active", with answer time and points. There is no "not active" block.

**Slides, Live mode**
- The right panel shows the teams with their points, the first team highlighted. No "locked" or "wrong" labels.
- The beamer shows only the slide. The main window stays on the Mac's own screen.

**Round**
- The first buzz locks the other teams and starts the answer timer.
- Right, wrong or time up end it. Time up counts as wrong. Wrong opens it again for the other teams.
- After "right", buzzers open again only by Reset.

**Devices**
- Receiver left, at the middle height of the buzzers, which branch off to the right.
- All buzzer boxes look the same: no team colors, no online or battery display.
- An option icon on the right of each box opens a pop-up: edit team name, disconnect.
- A dashed + box below, without a line to the receiver, searches for new buzzers. No separate search button.

**Later:** LEDs.

## Suggested by Claude, accepted with a general yes

- Right, Wrong and Reset are buttons in the Live panel, without keys.
- Points can be corrected: click a team's points and type the new number.
- Starting a show sets all points to 0. Wrong costs nothing.

## Suggested by Claude, not confirmed

- New blocks start with 15 seconds and 10 points. Allowed: 1 to 600 seconds, 0 to 1000 points.
- A slide has one block at most. A block with one slide moves along with it; a slide dropped inside a block joins it.
- One buzzer belongs to one team.
- ESP-NOW buzzers, one extra XIAO as USB receiver.
