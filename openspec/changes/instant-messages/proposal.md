## Why

The messages of version 0.4 come late, because iOS decides when the app works in the background.
Only Apple can wake the app immediately, and Apple needs a service that has the key of the app.

## What Changes

- A small service on Cloudflare Workers gives the events of Bambuddy to Apple. Its code is in `push/`.
- The settings have a switch "Without a delay". It connects the phone, the service and the Bambuddy server.
- A Live Activity starts and changes while the app is closed.

## Capabilities

### New Capabilities

- `instant-messages`: messages and activities through Apple.

## Impact

- One service works for all users of the app. The owner of the app operates it.
- The names of prints and printers go through the service and through Apple. The service stores no name and has no logs.
- Bambuddy sends the progress at 25, 50 and 75 percent only.
