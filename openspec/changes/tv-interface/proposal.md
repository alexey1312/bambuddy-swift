## Why

The Apple TV app uses screens of the phone, and the first sign-in with an iPhone can fail for no visible reason.

- The connection screen shows the form of the phone until the QR code is ready.
- The settings are the page of the phone in a sheet.
- The phone warns about Tailscale before it tries the address. The warning is wrong when the Apple TV has the VPN.
- The wall has no background of its own, starts on "Settings", and has an empty place with three printers.
- The secondary text is larger than the main text, because the text styles of tvOS have a different order.

## What Changes

- Own screens for the Apple TV: connection, settings, wall and printer. They have their own text sizes and distances.
- The connection screen has the place for the code from the first moment. The form for an address is a second page.
- The phone tries the address first. It asks for a different address only after the Apple TV did not reach the server.
- The code stays the same while the connection screen is open, also after a short interruption.
- The Apple TV tries the server three times before it says that it does not reach it.
- The phone waits for the permission for the local network, and says when the permission is missing.
- The wall fills the screen for one to six printers. The focus starts on the first printer.
- The printer screen shows the time, the layer, the temperatures and the filament next to the camera.

## Capabilities

### New Capabilities

- `tv-interface`: the screens of the Apple TV app.
- `tv-sign-in`: more requirements for the sign-in with a phone.

## Impact

- `LayerbayUI` loses its code for the Apple TV in the connection screen. The settings of the other devices do not change.
- An old app on the phone works with a new Apple TV app, and the other way round.
- The server has no change.
