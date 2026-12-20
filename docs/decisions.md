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
- Lockout per block, next to answer time and points: "locked until Reset" or "locked for X seconds" (20 Dec).

**Buzzer lights** (20 Dec, ring of 10 LEDs)

| When | Ring |
|---|---|
| Searching for the receiver, or connection lost | White, blinking |
| Connected, no team yet | White circle, lit share = battery % |
| Team assigned, before the game | Blue, first N LEDs = team number |
| Live, buzzers off (no block, or closed) | Whole ring dim blue |
| May buzz | Whole ring white |
| This team first | Green, the circle runs down with the answer time |
| Another team first | Red |
| Wrong, "until Reset" | Red until Reset |
| Wrong, "for X seconds" | Red fading to black over X s, then white if the round is open |
| After "right", until the next slide | Unchanged: winner green (full), others red |

- Low battery: nothing on the buzzer. A press while dim blue: nothing.
- Brightness: one setting in the app for all buzzers.

**Devices**
- Receiver left, at the middle height of the buzzers, which branch off to the right.
- All buzzer boxes look the same: no team colors, no online or battery display.
- An option icon on the right of each box opens a pop-up: edit team name, disconnect.
- A dashed + box below, without a line to the receiver, searches for new buzzers. No separate search button.

**Later:** sounds, team names on the beamer.

## Suggested by Claude, accepted with a general yes

- Right, Wrong and Reset are buttons in the Live panel, without keys.
- Points can be corrected: click a team's points and type the new number.
- Starting a show sets all points to 0. Wrong costs nothing.

## Suggested by Claude, not confirmed

- New blocks start with 15 seconds and 10 points. Allowed: 1 to 600 seconds, 0 to 1000 points.
- A slide has one block at most. A block with one slide moves along with it; a slide dropped inside a block joins it.
- One buzzer belongs to one team.
- ESP-NOW buzzers, one extra XIAO as USB receiver.
- Lights: searching blinks about once a second, dim blue is about 15 % of the brightness, circles start at LED 1
  and run in chain order, no ring display while charging, after Stop the ring goes back to the team number.
- After "right", the next slide shows dim blue until Reset (the round stays closed).
- Ten teams, "Team 1" to "Team 10", kept for all shows with their points, so a crash loses nothing.
  The Live panel lists all ten until real buzzers are paired. Renaming comes with the Devices view.
- Brightness 10 to 100 %, starting at 60 %. A timed lock offers 5 seconds first, allowed 1 to 600.
- Page Up and Page Down change slides as well, because presenter remotes send them.
