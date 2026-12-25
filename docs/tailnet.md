# Tailscale inside the app

The iPhone, iPad and Mac app can be a device in the Tailscale network of the user.
The VPN of the system can then stay off.

`mise run tailnet` makes `.artifacts/Tailnet.xcframework` from the official library
[libtailscale](https://github.com/tailscale/libtailscale) at a pinned commit.
Run it before `mise run project`. Without the library, the app builds too, but it has no Tailscale inside.

## How it works

- `TailnetNode` in `Apps/Tailnet` operates the device. It keeps its key in the storage of the app.
- `TailnetTransport` sends only the requests to an address of Tailscale through the device.
- The library opens a proxy on the device itself, with a password that is new at each start.
  iOS closes this port when the app sleeps. The next request starts the device again.
- `scripts/build_tailnet.sh` switches the logs to Tailscale off.

## Limits

- The watch app, the widgets, the Apple TV app and the Android app do not have this connection.
- The files of other companies in the library: [licences](licences-tailscale.md).
  After an update of the library, run `scripts/tailnet_licences.sh`.
