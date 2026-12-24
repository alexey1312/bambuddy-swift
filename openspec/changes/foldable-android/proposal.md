## Why

A foldable phone changes the size of the window while a print runs.
On Android, the layout stays as it was when the section opened.
After a fold, the page of a printer goes off the screen, and a person cannot reach "Pause" and "Stop".

## What Changes

- On Android, each section reads the size of the window itself and selects its layout again.
- A wide screen still shows the first printer and the first print next to the list.
  After a fold, the app shows the list, because the person did not open that page.
- A page that the person opened stays open after a fold.

## Capabilities

### New Capabilities

- `window-size`

## Impact

- The core gets the actions `showPrinter` and `showPrint`. The server has no change.
- The layouts for the fold of the iPhone Duo are a different change.
