## Why

A home server is often a device in a Tailscale network.
When the Tailscale VPN of the phone is off, the app does not find the server.

## What Changes

- The iPhone, iPad and Mac app can be a device in the Tailscale network of the user.
- The user signs in to Tailscale on the connection screen or in the settings.
- Only the requests to an address of Tailscale use this connection.

## Capabilities

### New Capabilities

- `tailnet`: the sign-in to Tailscale inside the app and the connection to a server through it.

## Impact

- New library: `libtailscale` of Tailscale, with the licence BSD-3-Clause. It adds about 8 MB to the download.
- The library sends no logs to Tailscale.
- The watch app, the widgets, the Apple TV app and the Android app do not have this connection.
