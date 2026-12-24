## Why

A person opens the app only to see how much time a print needs.
The system can show this without the app.

## What Changes

- Widgets for the Home Screen, the Lock Screen and the Mac show the printers.
- A Live Activity shows each active print on the Lock Screen and in the Dynamic Island of an iPhone.
- The app tells the user when a print ends, fails or stops for the user.
- A tap on each of them opens the printer.

## Capabilities

### New Capabilities

- `widgets`: the state of the printers outside the app.
- `print-activity`: one active print on the Lock Screen.
- `print-notifications`: messages about the end of a print.

## Impact

- The app has a new extension with the identifier `dev.proteinunit.layerbay.widgets`.
- No new server. The widgets and the app ask only the Bambuddy server of the user.
- A message can come late, because iOS decides when an app works in the background.
  A person who needs each message immediately uses the notifications of Bambuddy.
