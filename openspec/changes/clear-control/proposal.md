## Why

A review of all screens found that the design is good, but that some actions on a printer are not safe or not clear.
A person cannot stop a print while the app waits for a different command.
One tap starts a print from the queue, and the printer page does not show a lost connection.

## What Changes

- A pause and a stop replace a command that waits.
- The queue asks if the plate is clear before it starts a print, and it shows that the print starts.
- The page of a printer tells that its data is old. A camera without a connection has no mark "Live".
- The app asks before it disconnects from a server.
- The Live Activity and the widgets show the progress of a black or a white filament.
- For a slot without filament, the app gives the next step in the language of the app.
- The camera opens on the full screen, and a person can enlarge the picture.
- The queue and the filament page have one error with a second try.
- The last scene of the tour and the camera of the demo have no object without a support.

## Capabilities

### New Capabilities

- `clear-control`

## Impact

- The core gets new actions: `requestStart`, `confirmStart`, `confirmSignOut` and the panel `camera`.
- The server has no change.
