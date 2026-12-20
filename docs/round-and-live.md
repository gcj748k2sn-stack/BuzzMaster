# Round and Live mode (steps 4 and 5, built in 0.4)

## Round

| State | Meaning | Leaves it |
|---|---|---|
| Open | waiting for a press | a press: First team answers |
| First team answers | others locked, timer runs | right: Closed, points added |
| | | wrong or time up: Open for the teams that have not been wrong |
| Closed | nobody can buzz | Reset: Open for all |

- A press counts only while the current slide has a block and the round is open.
- A team that was wrong is locked as its block says: until Reset, or for X seconds counted from "wrong".
  If every team is locked until Reset, the round is Closed.
- Changing slides does not reset the round. After "right", Reset is needed even on the next question.
- Time and points come from the block that was active at the press, even if the slide changes before judging.
- Reset works at any time and never changes points.
- First is decided by press time, not arrival: collect about 30 ms after the first message, then take the earliest.

Put this into `BuzzMasterCore` as a plain value type that gets the time passed in, so tests need no waiting.
Simulated buzzers: keys 1 to 9 and 0 are buzzers 1 to 10, only in Live mode.

## Live mode

- Start opens the beamer window and turns panel C into the teams. Start becomes Stop. Nothing can be edited while live.
- Panel: the first team in a red card with the countdown, Right and Wrong; below it all teams with points; Reset at the bottom.
- The beamer window is borderless and covers the second display. Do not use macOS full screen: it can black out or switch
  the other display. It must never take the keyboard.
- With one display only: say so and show the slides in a normal window.
- Handle a display that is plugged in or out during the show.
- Keep the Mac awake while live (`ProcessInfo.beginActivity`).
- Teams and buzzers are stored once for all shows, not inside a show.
