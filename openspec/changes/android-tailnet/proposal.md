## Why

The iPhone, iPad and Mac app can reach a server through Tailscale without the VPN of the system.
The Android app cannot, so a person must keep the VPN of Tailscale on, and Android permits only one VPN.

## What Changes

- The Android app can be a device in the Tailscale or Headscale network of the person.
- The connection screen and the settings show the same controls as on the iPhone.
- The code that operates the device moves from the Apple app to the core, and both platforms use it.

## Capabilities

### New Capabilities

- `android-tailnet`: the Android app as a device in the network of the person.

### Modified Capabilities

None.

## Impact

- `BambuddyCore`: `TailnetNode`, `TailnetTransport` and the protocol `TailnetLibrary`.
- `Apps/Tailnet` and `LayerbayUI`: only the calls of the library.
- The APK grows by about 7 MB. The build of the app needs Go and the NDK for this function only.
