## Why

On Android, a person must open the app to see how far a print is.
The iPhone shows this on the lock screen and on the home screen.

## What Changes

- While a print runs, the Android app shows one notification with the progress, the layer and the time to the end.
- A widget for the home screen shows the printers, the picture of the print and its progress.
- Both open the printer after a tap.

## Capabilities

### New Capabilities

- `android-progress`: the notification of a print that runs.
- `android-widget`: the printers on the home screen.

## Impact

- The notification uses the switch "Messages about prints". It has its own channel, so a person can hide only the progress.
- The app gets the permissions for a foreground service of the type "connected device".
- The iPhone, the Mac and the Apple TV do not change.
- No new library and no foreign service: the phone asks only the Bambuddy server.
