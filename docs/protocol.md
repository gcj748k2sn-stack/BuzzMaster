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
- Radio: ESP-NOW on one fixed channel, so no venue Wi-Fi is needed.
