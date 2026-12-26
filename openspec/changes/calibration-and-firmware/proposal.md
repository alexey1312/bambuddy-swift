## Why

The calibration, the checks of the first layer and of "spaghetti", and the firmware need a slicer or the display of the printer.
The server has requests for them, so a person can do them from the page of a printer.

This is stage 4 of 4. It is the last one, because it moves and heats a printer and depends most on its model.
It needs no account: an API key is sufficient.

## What Changes

- A person starts a calibration with the parts that they select.
- A person switches the check of the first layer and the "spaghetti" check on or off, and sets the sensitivity.
- The app shows a new firmware version with its notes and tells where to install it: on the display of the printer.

## Not included

- The copy of a firmware to the card of the printer, although the server can do it. The owner decided this.
- The installation of a firmware. The server has no request for it.
- Pressure advance, flow and other values of a filament.
- Other detectors of the printer, for example for the plate or the nozzle.
- The failure detection of the server. The app has it since `watch-and-search`.
- A calibration by Siri, from a widget, on the Apple TV or on the watch.

## Capabilities

### New Capabilities

- `calibration`
- `print-checks`
- `firmware`

## Impact

- Tested contract: Bambuddy 1.4.1.
- An API key can calibrate and change the checks with the scope for printer control. It can read the firmware version.
- The three parts are separate pull requests: checks, calibration, firmware.
- Platforms: iPhone, iPad, Mac and Android.
