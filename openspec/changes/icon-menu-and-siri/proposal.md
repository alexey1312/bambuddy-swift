## Why

A long press on the icon of the app shows only the items of the system.
Siri AI can use the actions of the app,
but it does not know which printer is on the screen and it shows no picture of a print.
On an open iPhone Duo, four details of the screens are wrong.

## What Changes

- The icon gets a menu with four items at most:
  the current print, scan a spool, the queue and send a file.
  An item only opens a screen.
- The search of the iPhone finds the printers and the sliced models. A tap opens the item in the app.
- Siri AI knows the printer or the model on the screen, so "this printer" is a clear request.
- The answer about a print has a card with the progress.
- Siri can open a printer, a model, the queue, the scanner and the choice of a file.
- On an open phone, the controls do not cover a problem, the words stay in one line,
  and the title names the section.

## Capabilities

### New Capabilities

- `icon-menu`
- `siri-context`
- `open-phone`

## Impact

- The menu and the search are only on the iPhone and the iPad.
- Siri AI is a developer preview of Apple.
  It works for a build from Xcode and for internal testers of TestFlight,
  on a device with Apple Intelligence and iOS 27.3.
- There is still no action that starts or stops a print, or changes a temperature.
- The names of the printers and the models go to the search index of the device.
  The app deletes them after a sign-out and after a change of the server.
- The server has no change.
