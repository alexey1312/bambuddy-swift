## Why

Some people operate their own control server for Tailscale, for example Headscale.
Their servers have other names than `.ts.net`, and the app does not offer them the connection.
A long address of a server is also a bad title: it breaks into three lines.

## What Changes

- The user can enter the address of an own control server.
- The app offers the connection through Tailscale also for a different name that gives no answer.
- The user can give the server a name. Without a name, the title is the short name of the device.

## Capabilities

### New Capabilities

- `server-name`: the name of a server and its short title.

### Modified Capabilities

- `tailnet`: own control server, and servers with other names.

## Impact

- The saved session gets an optional name. A session from an earlier version stays valid.
- The privacy policy tells about the own control server.
