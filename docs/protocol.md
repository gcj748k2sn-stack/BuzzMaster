# Messages between receiver and app (steps 6 and 7)

One short JSON line per message over USB, 115200 baud. Planned, not built yet.

| Direction | Message | Meaning |
|---|---|---|
| App to receiver | `{"t":"hello"}` | Are you the BuzzMaster receiver? |
| Receiver to app | `{"t":"hello","fw":"0.1"}` | Yes, with firmware version |
| App to receiver | `{"t":"pair","on":true}` | Search for new buzzers |
| Receiver to app | `{"t":"found","id":"A1B2C3"}` | New buzzer found |
| App to receiver | `{"t":"accept","id":"A1B2C3"}` | Add this buzzer |
| App to receiver | `{"t":"remove","id":"A1B2C3"}` | Forget this buzzer |
| Receiver to app | `{"t":"press","id":"A1B2C3","seq":17,"ms":483920}` | Pressed: press number and press time |
| Receiver to app | `{"t":"lost","id":"A1B2C3"}` | Buzzer no longer answers (logged, not shown) |

- A buzzer repeats a press until the receiver confirms it, and says how long ago it happened. The receiver works out the
  real press time `ms`, so a lost radio message does not make a team slower.
- The app ignores press numbers it has already seen.

## Lights and battery (decided 20 Dec, see the lights in `decisions.md`)

| Direction | Message | Meaning |
|---|---|---|
| App to receiver | `{"t":"team","id":"A1B2C3","n":3}` | This buzzer is team 3; 0 means no team |
| App to receiver | `{"t":"light","id":"A1B2C3","s":"open"}` | What the ring shows, see below |
| App to receiver | `{"t":"bright","v":60}` | Brightness of all buzzers in percent |
| Receiver to app | `{"t":"battery","id":"A1B2C3","pct":82}` | Battery level, about once a minute and after connecting |

Light states `s`, from `Round.light` in the app:

| `s` | Ring | Extra |
|---|---|---|
| `team` | Blue, team number | not live |
| `passive` | Dim blue | |
| `open` | White | |
| `first` | Green, runs down | `"ms"`: answer time left; without it the circle is full |
| `other` | Red | |
| `locked` | Red until the next message | |
| `fade` | Red fading to black | `"ms"`: time until it is black |

- The buzzer shows blinking white by itself while it has no connection, and the battery circle while it has no team.
  These need no message.
- The app sends a light message only when the state changes, and all of them again after a buzzer reconnects.
- A buzzer runs the countdown and the fading by itself from `ms`, so a late radio message does not make it jump.
- Radio: ESP-NOW on one fixed channel, so no venue Wi-Fi is needed.
