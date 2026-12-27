## Why

A person with a spool in the hand must find it in a long list of similar spools.
The server already prints labels with a QR code and keeps the number of an NFC tag for each spool.

## What Changes

- The section "Filament" gets the button "Scan", on the iPhone and on Android.
- The scanner reads the QR code of a label and the number of an NFC tag.
- A known spool shows what is left and its place. The person can put the spool into an AMS slot there.
- A tag without a spool can be linked to a spool of the inventory.

## Capabilities

### New Capabilities

- `spool-scan`: a spool by its QR code or its NFC tag.

### Modified Capabilities

None.

## Impact

- `BambuddyAPI`: `Spool.tag` and the request that links a tag.
- `BambuddyCore`: `ScanModel`. The slots use `SlotModel` as it is.
- iPhone: the permission for the camera is there. Core NFC needs a new right of the identifier `dev.proteinunit.layerbay`.
- Android: the permissions for the camera and for NFC, and the library ZXing (Apache-2.0) for the QR code.
- The Mac, the iPad without NFC, the watch and the Apple TV do not change, but the iPad reads a QR code.
