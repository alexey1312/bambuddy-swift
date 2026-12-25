## Why

The Android app does not tell the user that a print ended.
The user must open the app again and again.

## What Changes

- The Android app sends a message when a print ends, fails or stops for the user.
- A tap on the message opens the printer.
- The settings on Android have the switch for messages and the quiet hours, as on the iPhone.

## Capabilities

### Modified Capabilities

- `print-notifications`: the check without the app works on Android too, and it follows the end of a print.

## Impact

- The app asks for the permission `POST_NOTIFICATIONS` on Android 13 and later, and only after the user moves the switch.
- No new server, no Google service and no new library.
- A message can come late, because Android decides when an app works in the background.
