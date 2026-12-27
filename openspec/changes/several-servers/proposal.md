## Why

A person can have a Bambuddy server at home and one at work.
Now the app keeps one server, so each change needs a new sign-in.

## What Changes

- The app keeps each server with its sign-in, and a person selects one of them.
- With two servers or more, the section "Printers" and the side bar have a menu of servers.
- The settings have the list: add a server, open it, remove it.
- The connection screen offers the servers that still have a sign-in.

## Capabilities

### New Capabilities

- `several-servers`: the list of servers and the selected one.

### Modified Capabilities

None.

## Impact

- `BambuddyCore`: the list in `SessionStore`, `AppModel`, `MainModel` and `ConnectionModel`.
- `LayerbayUI` and `LayerbayTV`: the menu and the list.
- The widgets, the watch, Siri, the share sheet and the messages use the selected server, without a change in their code.
