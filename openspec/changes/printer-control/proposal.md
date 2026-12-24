## Why

A person still opens the web page of Bambuddy or goes to the printer to change the filament, to dry it or to move the nozzle.
Version 0.3 puts these actions into the screen of the printer.

## What Changes

- A slot of an AMS opens a panel that loads or unloads its filament.
- An AMS with a dryer dries its spools.
- The fans, the chamber heater and both nozzles of a printer with two nozzles have a control.
- A person skips one object of a print, and the other objects continue.
- A person moves the nozzle and the bed after the printer goes to its start position.

## Capabilities

### New Capabilities

- `filament-control`: load, unload and dry.
- `printer-tools`: fans, chamber, objects and movement.

## Impact

- Tested contract: Bambuddy 1.4.1.
- These commands move and heat a real printer. The demo server does the tests.
