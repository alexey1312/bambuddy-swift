## Why

A message says that a print has a problem, but it does not show the problem.
A person must unlock the phone, open the app and wait for the camera before a decision.
A failed print uses filament during this time.

## What Changes

- A message about a print has a picture of the camera, on the iPhone, the iPad and Android.
- The phone reads the picture from the Bambuddy server of the person.
  The push service sends only the number of the printer, as before. No picture goes to it.
- A message has the buttons "Pause" or "Resume", and "Stop".
- "Stop" opens the printer with the question of the app, because a stopped print cannot continue.
- Without an answer of the server, the message comes as a text, without a picture and without buttons.
- The notification of a print that runs on Android gets the same buttons.

## Capabilities

### New Capabilities

- `camera-messages`: the picture and the buttons of a message about a print.

### Modified Capabilities

None.

## Impact

- `BambuddyCore`: `PrintNotice` reads the picture and the state, and selects the buttons. `PrinterRemote` does the command.
- `Apps/LayerbayNotice`: a new extension for the iPhone and the iPad. It has its own identifier and needs its own profile.
- `push/`: one more field in the message. The service needs a new deployment before the picture comes with an instant message.
- `Android/app`: `Messages.kt` and `Progress.kt`.
