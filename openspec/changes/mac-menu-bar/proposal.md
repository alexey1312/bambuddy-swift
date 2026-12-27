## Why

On a Mac, a person works in other apps while a print runs.
Now the person must open the window of Layerbay to see the progress.

## What Changes

- The Mac app can show an item in the menu bar with the progress of the print that ends first.
- Its panel has all printers, with "Pause" or "Resume" for each print.
- A switch in the settings adds and removes the item.

## Capabilities

### New Capabilities

- `mac-menu-bar`: the item in the menu bar and its panel.

### Modified Capabilities

None.

## Impact

- `BambuddyCore`: `MenuBarModel`, and one switch in the settings.
- `LayerbayUI`: the panel and the icon. The other platforms do not change.
- `Apps/Layerbay`: the scene for the menu bar, and the app stays open without its window.
