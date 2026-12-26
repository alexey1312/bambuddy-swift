## Context

The owner signed in on a real Apple TV with the Tailscale VPN on, and the sign-in passed only the second time.
The app keeps no log of a sign-in, and the server has no access log. So the exact cause of that day is not known.
Tests with the real `LocalPairingHost` and `LocalPairingSender` on a Mac found three defects that each give this result:

| Event on the first try | The phone says | The Apple TV |
| --- | --- | --- |
| The scene phase changes after the scan | "does not answer" | Has a new key and a new port |
| The first request to the server fails | "does not reach this address" | Accepts the same code one moment later |
| The scene phase changes during the check | "Done" | Stays on the code |

Reading the code and Apple TN3179 gives two more:

- The limit of 30 seconds on the phone also runs while the system asks for the permission for the local network.
- Without a network at the start, the Apple TV makes no code until the scene phase changes.

## Decisions

### One code for one connection screen

`LocalPairingHost` keeps its key and its port. `inactive` changes nothing. `background` stops the listener,
and the return starts it with the same key and port. A new key comes after a sign-in.
If the port is in use, the Apple TV takes a new port and shows a new code.
The host looks at the network every two seconds, so the code appears when the network comes.

### Three tries

A tunnel that sleeps often loses its first connection. The Apple TV tries three times with 7 seconds each
and pauses of 1 and 2 seconds. The sum is 24 seconds and stays below the 30 seconds of an old phone app.
Only "no answer" gets a new try: a refused sign-in is final.

### No warning before the try

Only the Apple TV knows if it reaches the server. The phone shows the address field after the answer "unreachable".

### Screens for the TV in their own module

```text
TVRootView
├── TVConnectionView   code (always) ──"Enter the address"──> form ──> sign-in ──> code of the authenticator
└── TVWallView         one to six printers without a scroll
    ├── TVPrinterView  camera + facts + controls ──select the camera──> full screen
    └── TVSettingsView facts on the left, controls on the right
```

The alternative was `#if os(tvOS)` in the shared screens. It keeps the sizes of the phone,
and each change for the phone can break the TV.

### Layout of the wall

| Printers | Layout |
| --- | --- |
| 1 | One camera, as large as the height permits |
| 2 | Two cameras side by side |
| 3 | One large camera and two small ones on its right |
| 4 | Two rows of two |
| 5 and more | Rows of three |

The first printer of the list is the large one. The list already puts a printer that needs the user first.

## Risks

- The real VPN on an Apple TV is not testable in a simulator. The owner checks it.
- The permission for the local network does not exist in a simulator (TN3179). The owner checks it.
