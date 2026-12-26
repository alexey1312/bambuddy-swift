## Why

The app shows the spools and the slots of a printer, but it does not connect them.
Without this connection, the server cannot subtract the used filament from the correct spool.
A model on the phone also needs a computer before it is in the library.

This is stage 2 of 4. It needs `account-rights` from `add-printer-and-answers`.

## What Changes

- A person selects a spool for a slot, moves a spool to a different slot and removes the connection.
- A person sends a file from the device to the library and then slices or prints it with the functions of today.

## Not included

- Spoolman. With Spoolman on, the server uses different requests and different spools. The app explains this.
- Tags (NFC), scales and labels.
- Presets and calibration values of a slot. The server selects them for the spool.
- ZIP archives, photos, more than one file at a time and an upload that continues after the app closes.
- An upload on the Apple TV and the watch.

## Capabilities

### New Capabilities

- `slot-assignment`
- `file-upload`

## Impact

- Tested contract: Bambuddy 1.4.1.
- `BambuddyTransport` gets one new function: an upload from a file with progress.
- The Android app gets one new package, SkipKit, for the selection of a file.
- An API key needs the scope for the inventory or for the library.
- Platforms: iPhone, iPad, Mac and Android.
