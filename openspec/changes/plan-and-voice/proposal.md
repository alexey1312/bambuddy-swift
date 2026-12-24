## Why

The app shows what a print did, but not what it cost or which filament ends soon.
A message can wake a person at night, and Siri does not know the printers.

## What Changes

- The statistics and the page of a print show the cost. A spool has a price.
- The section "Filament" shows which filament ends within 30 days, and it has the shopping list of the server.
- A person can start the drying later.
- During the quiet hours, a message comes without a sound.
- Siri and the Shortcuts app tell the progress, pause and continue a print and switch the light.
  The Control Center has a switch for the light and a button for a pause.

## Capabilities

### New Capabilities

- `plan-and-voice`

## Impact

- The push service gets one optional field, `quiet`. An old app works without it.
- The cost, the prices and the shopping list are data of the server. The app calculates only the forecast.
- Android has no quiet hours, no Siri and no controls.
