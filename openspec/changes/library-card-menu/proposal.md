## Why

A person must open a file to slice it, to print it or to put it in the trash.
The app cannot give a file a new name.
The card shows one line of the name, so files with similar names look the same.

## What Changes

- A long press on the card of a file (on the Mac, a click with the right button) opens a menu.
- The menu has "Slice" for a source, "Print" for a sliced file, "Rename" and "Move to the trash".
- The trash asks the same question as on the page of the file.
- The card shows two lines of the name.

## Capabilities

### New Capabilities

- `library-card-menu`

## Impact

- The client gets one request: `PUT library/files/{id}` with `filename`.
- A file on an external disk has no "Rename" and no "Move to the trash", as on its page.
