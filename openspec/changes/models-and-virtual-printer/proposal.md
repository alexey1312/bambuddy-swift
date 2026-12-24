## Why

Version 0.1 connects to a server and controls the printers, but a person still opens the web page of Bambuddy for daily work.
The app does not show the virtual printer, the file library or the files that wait for a decision.
It also has only the language of the system.

## What Changes

- The virtual printers of the server are in the section "Printers", as a tray that receives models from a slicer.
  A person accepts or discards a file that waits for a review.
- The section "Models" has two pages: the file library of the server and MakerWorld.
  The library has folders, a search, pictures, "Add to the queue", "Slice" and "Move to the trash".
- The section "Archive" has the name "History".
- The settings have a language: the language of the system, English, Russian or Kazakh.

## Capabilities

### New Capabilities

- `virtual-printer`: the state of the virtual printers and the review of their files.
- `file-library`: the files on the server and their way to the queue.
- `app-language`: the language of the app.

### Modified Capabilities

- `interface-quality`: the rule "No tracking" now names the page "MakerWorld" of the section "Models".

## Impact

- Tested server: Bambuddy 1.4.1. A server without these routes shows no virtual printer.
- The app changes no setting of a virtual printer.
