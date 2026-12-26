## Why

The app sends only a file and a printer to the queue.
A person who prints with several colors, several plates or at night opens the site of the server for each such print.
The slicer of the server also gets one filament profile for all colors, so a print with PLA and PETG is wrong.

## What Changes

- One screen starts each print: a file of the library, an old print and a file that the server sliced.
- The screen has the printer, the plate, the slot for each color, the number of copies, the start and the print options.
- Before a slice, a person selects the plate and one filament profile for each color.

## Not included

- A change of an item that is already in the queue.
- A print for "each printer of this model", and one job with files for several models.
- The selection of a nozzle in a rack, the heating of the chamber before a print, budgets and own G-code.
- The start screen on the Apple TV, the watch and in the voice commands.

## Capabilities

### New Capabilities

- `print-start`
- `slice-filaments`

## Impact

- Tested contract: Bambuddy 1.4.1.
- `printAgain` and `addToQueue` of the API client go away. `POST /queue/` replaces them.
- Platforms: iPhone, iPad, Mac and Android.
