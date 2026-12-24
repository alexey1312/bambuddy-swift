## Why

A foldable phone changes the size of the window while a print runs.
Today the app does not use the open iPhone Duo well,
and on Android the layout does not change with the window.
After a fold on Android, a person cannot reach "Pause" and "Stop".

## What Changes

- Android selects the layout again when the size of the window changes.
- The iPhone keeps one root container, so a fold keeps the scroll position, the open panel and the web page.
- The open iPhone Duo shows the list and the printer, one on each side of the fold.
- With one printer, the camera is on the first side and the settings of the printer are on the second side.
- In the tabletop pose, the camera is above the fold and the controls are below it.
- A low window shows the camera next to the progress and the controls.
- A wide layout that selects a printer by itself does not open its page after a fold.

## Capabilities

### New Capabilities

- `foldable-phones`

## Impact

- The deployment target stays at iOS 18. The fold data needs iOS 27.1, and older systems have no fold.
- `PrinterListModel`, `ArchiveModel` and the list views change. The server API does not change.
- Android gets one small Kotlin part. It needs no new library: Skip already includes `material3.adaptive`.

This change does not include:

- a command that starts when a person closes or folds the phone;
- content on the outer display while the phone is open;
- a second window of the app;
- a change of the Live Activity or the widgets.
