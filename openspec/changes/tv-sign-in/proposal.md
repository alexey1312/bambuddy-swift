## Why

It is slow to type an address and a password with the remote of an Apple TV.
The iPhone already has the connection.

## What Changes

- The connection screen of the Apple TV shows a QR code.
- The camera of the iPhone opens Layerbay, and the app gives the sign-in to the Apple TV.
- The user can change the address for the Apple TV, because it does not have Tailscale inside.

## Capabilities

### New Capabilities

- `tv-sign-in`: the sign-in on an Apple TV with an iPhone or iPad.

## Impact

- The two devices talk directly in the home network. No other service takes part.
- The address, the name and the sign-in are encrypted with a key that only this QR code gives.
- The Apple TV uses the session of the phone. A sign-out on the phone ends it on both devices.
- The Android app cannot give the sign-in.
