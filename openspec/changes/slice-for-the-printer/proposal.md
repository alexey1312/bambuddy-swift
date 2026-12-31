## Why

A person selects the profiles of an H3C for a library file and gets a file for an A1.
The app turns on "Use the settings of the file" for each library file,
and with these settings the server ignores the selected profiles.
Without a printer in Bambuddy, the app also selects the first profile of the list, often a nozzle of 0.2 mm.

## What Changes

- The app uses the settings of the file only when the file is for the selected printer and its nozzle.
- The app decides this again after each selection of a printer.
- The switch is off and locked for a file for a different printer or nozzle, and its caption says why.
- When the printer or the nozzle of the file is not known, the switch is off and the person can turn it on.
- The first choice of a printer has a nozzle of 0.4 mm, also without a printer in Bambuddy.

## Capabilities

### New Capabilities

- `slice-for-the-printer`

## Impact

- The slice form reads the details of the file (`GET library/files/{id}`).
  They have the printer model and the nozzle, also for a source.
- The server has no change.
