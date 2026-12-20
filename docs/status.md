# Status

Updated 20 Dec 2026. Version 0.4.

| Step | What | State |
|---|---|---|
| 1 | Window, sidebar, logo | done |
| 2 | Sources, slides, timeline, saving | done |
| 3 | Blocks with answer time and points | done |
| 4 | Round rules, simulated buzzers on keys 1 to 0 | done |
| 5 | Live mode and beamer window | done |
| 6 | Devices view and USB link, XIAO as first buzzer | **next** |
| 7 | Receiver and buzzer firmware, search and pairing | |
| 8 | Sharing with other Macs, full rehearsal | |

## In 0.4

- Start opens the beamer (borderless on the second display, a window if there is only one), sets points to 0,
  keeps the Mac awake. Stop or closing the main window ends it. Nothing can be edited while live.
- Live panel: first team in a red card with countdown, Right and Wrong; the ten teams with points
  (click to correct); Reset. Keys 1 to 9 and 0 are buzzers 1 to 10.
- Blocks have a lock after a wrong answer: until Reset, or for some seconds.
- Devices has the brightness for all buzzers (stored, not sent anywhere yet).
- `Round.light` works out each buzzer's light; it is used once the receiver is there (step 6).

## Placeholders in the app

- Devices shows only a receiver that is not connected. Team names cannot be changed yet.

## Waiting for the user

- How 0.4 feels on their own Mac with a real PDF and, if possible, a beamer.
- After "right" the next slide stays dim blue until Reset. The lights list says the next slide shows
  "passive or open"; confirm that Reset is still needed.

## Next

- Light-test sketch for the XIAO with every state from the lights table.
- Step 6 and 7: receiver and buzzer firmware over ESP-NOW, the USB link, the Devices view with pairing.

## Ideas, not planned

- Video slides (Canva and Keynote export animations as MP4)
- LED effects, sounds, timer or team name on the beamer, battery and online display
- Apple Developer account, so other Macs open the app without a warning
