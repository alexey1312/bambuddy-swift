# Tailscale inside the app

The iPhone, iPad and Mac app and the Android app can be a device in the Tailscale network of the user.
The VPN of the system can then stay off.

`mise run tailnet` makes `.artifacts/Tailnet.xcframework` from the official library
[libtailscale](https://github.com/tailscale/libtailscale) at a pinned commit.
Run it before `mise run project`. Without the library, the app builds too, but it has no Tailscale inside.

`mise run tailnet:android` makes `libtailnet.so` from the same commit for the Android app.
It needs the NDK. Run it before `mise run android:build`. The workflow "Android" does this too.

## How it works

- `TailnetNode` in the core operates the device. It keeps its key in the storage of the app.
- `TailnetLibrary` is the protocol for the library: `AppleTailnet` in `Apps/Tailnet`, `AndroidTailnet` in `LayerbayUI`.
- `TailnetTransport` sends only the requests to an address of Tailscale through the device.
- A server with a different name, for example in a network of Headscale, uses the device after the user connects
  to it through Tailscale. `TailnetNetwork` keeps these names and the address of the control server.
- One device belongs to one network. A different control server ends the sign-in from before.
- The library opens a proxy on the device itself, with a password that is new at each start.
  iOS closes this port when the app sleeps. The next request starts the device again.
- `scripts/lib_tailnet.sh` switches the logs to Tailscale off.
- Foundation on Android has no setting for a proxy. The app sets the variable `ALL_PROXY` of its own process,
  and curl reads it. The proxy sends a request to an address outside the network directly.
- Android forbids an app to read the list of networks. The module `androidbin` of Tailscale finds the address.

## Limits

- The watch app, the widgets of Apple and the Apple TV app do not have this connection.
- On Android, the device can need some seconds more after a change of the network.
- The files of other companies in the library: [licences](licences-tailscale.md).
  After an update of the library, run `scripts/tailnet_licences.sh`.

## Check with a test network

On 27 December 2026, the Mac app and the Android app on an emulator passed with the test control server of Tailscale:
the sign-in, the requests and the live data of a local Bambuddy 1.4.1, and a new start of the app.
The Android app also passed the change to a server outside the network and the end of the sign-in.
A browser asks for `/favicon.ico`, and this test server stops when it gets an unknown request.

## Check with Headscale

Headscale 0.29.9 passed on 25 December 2026, on a Mac with the code of `Apps/Tailnet`:
the sign-in, a request to a server by its own name, a new start of the app, and the end of the sign-in.
Headscale keeps the device in its list with an expired key after the end of the sign-in.
