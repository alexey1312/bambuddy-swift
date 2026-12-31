## Why

The server can slice a model, but a person cannot see the result on the phone.
A bad first layer or a missing support is visible only after the print starts, or in a slicer on a computer.
The app also slices only with the values of a profile.
A small change, such as two more walls, needs a computer too.

## What Changes

- A new screen shows the layers of a sliced file: all layers up to the selected one, or one layer from above.
- The lines have the color of their type or of their filament. A person can hide a type.
- Before a slice, a person changes the layer height, the walls, the infill, the supports and the speed.
- After a slice, the way to the layers is next to the print.
- The app says when the server sliced with the settings of the file and not with the selected ones.

## Not included

- A change of the sliced file: pauses, filament changes at a layer, painted supports. Bambu Studio is for this.
- Travel moves, seams, speed and temperature colors.
- The layers of an old print in the history.
- The layer screen on Android, the Apple TV and the watch. The reason is in `design.md`.
- All other settings of the slicer.

## Capabilities

### New Capabilities

- `layer-view`
- `slice-settings`

## Impact

- Tested contract: Bambuddy 1.4.1.
- `BambuddyTransport.download` gets a progress.
- New: a reader for G-code in `BambuddyCore` and a Metal view in `LayerbayUI`.
- Platforms: the layers are on the iPhone, iPad and Mac. The settings are also on Android.
