## Context

The official library libtailscale compiles for Android without changes.
Skip Fuse makes native code from Swift, so the app can call the functions of the library directly.

A prototype on an emulator found two obstacles:

| Obstacle | Solution |
| --- | --- |
| Android forbids an app to read the list of networks, so the library does not start | The module `androidbin` of Tailscale asks the system for the address of the outgoing connection |
| Foundation on Android has no setting for a proxy | Its library curl reads the proxy from a variable of the process |

## Decisions

**The app loads the library at run time.**
A build without the library also works. It then has no controls for Tailscale, as on Apple platforms.

**One device in the core.**
The sign-in, the saved network and the new start of the device are the same on all platforms.
Each platform gives only the calls of its library and its transport.

**The variable for the proxy has a value only while the device runs.**
The variable is for the whole process.
The proxy sends a request to an address outside the network directly, so a different server continues to work.
The variable exists from the start of the app, because a new variable is not safe while other threads read the list.

**The proxy keeps its password.**
Other apps on the phone can reach a local port. Without the password they get no connection.

## Risks

- The module reports one network with one address.
  The library can need some seconds more to find a direct path after a change from Wi-Fi to mobile data.
- The library has the code of the Go runtime. An app without the use of Tailscale does not start it.
