## Context

The server has a REST API below `/api/v1`, a WebSocket at `/api/v1/ws` and MJPEG camera streams.
The facts below come from the OpenAPI document and the behavior of a local Bambuddy 1.4.1.
The repository holds no code of the server, because the server has the licence AGPL-3.0.

The reference for the features is the group of existing clients.
The screens, the icon and the name are our own work.
The visual direction comes from Open Design with the Astra model; see `docs/design/`.

## Goals / Non-Goals

**Goals**

- One core with tests that run in seconds, without a simulator.
- The three questions of the user get an answer on the first screen.
- Each platform gets an interface for its distance and its input.

**Non-Goals**

- Full parity with the web page. The proposal lists what is not included.
- An offline mode with writes.

## Structure

```
 ReflexKit ◄── ReflexServer (Debug only) ◄── reflex (CLI)
     ▲                                          │
     │                                          ▼
 BambuddyCore ──► BambuddyAPI        BambuddyDemo (simulated server)
     ▲
     ├── LayerbayUI     iPhone, iPad, Mac, Android (the only Skip module)
     ├── LayerbayTV     Apple TV
     └── LayerbayWatch  Apple Watch
 LayerbayDesign: tokens without a UI framework, used by the three interfaces
```

## Decisions

### D1. Reflex as in the Shopify article, with a small own base class

Each screen is a class that inherits `ScreenModel<State, Action, Message>`.
The base class owns `state`, `send`, `receive` and the tasks.
The subclass overrides `update`, which changes the state and returns effects.
`update` is synchronous, so a test sees the result immediately.

- Alternative: The Composable Architecture. It is a large dependency, and its Android support is not our choice to control.
- Alternative: free `@Observable` models. They are shorter, but a state can change at any location.
- Cost: about 200 lines of own code.

### D2. The core does not use Observation

`ScreenModel` calls one `onChange` closure after a state change.
The interface wraps a model in an `@Observable` store.
On Android, the file with the store must import SkipFuse, and the core must not know Skip.

- Alternative: `@Observable` in the core. Compose does not see changes of a type in a module without SkipFuse.

### D3. Skip Fuse, and only on request

`Package.swift` adds the Skip packages and the plugin only when `BAMBUDDY_ANDROID=1` is set.
An Apple build does not download or run Skip.

- Alternative: Kotlin and Compose above a shared core. It is a second interface to write and keep.
- Alternative: Skip Lite. It translates the source to Kotlin, and the core uses Swift features that it does not translate well.
- Cost: about 60 MB more in the APK. A SwiftUI part that Skip does not support needs `#if os(Android)`.

### D4. A transport protocol below the API client

`HTTPTransport` sends a request and returns data; `EventStream` gives the WebSocket messages.
The apps use URLSession. The demo and the tests use the simulated server behind the same protocol.
So the demo operates the same client, decoder and models as a real server.

### D5. Live data: read plus messages

The first answer and the repair of lost messages come from REST.
The WebSocket makes the update fast.
If a platform has no WebSocket, the app stays correct and is only slower.
A message has the state without the name of the printer, so the core merges it into the known printer.

### D6. Tolerant decoding by hand

The answers have more than 70 fields for a status, and they grow with each release.
We decode only the fields that a screen shows.
A lenient list decoder drops an incorrect element and keeps the others.

- Alternative: a client generated from OpenAPI. The document is 1.4 MB, and one changed type then fails the whole answer.

### D7. Camera by snapshots, MJPEG on Apple platforms

A JPEG each 2 seconds works on all platforms with the same code.
On iPhone, iPad, Mac and Apple TV, the detail screen uses the MJPEG stream and changes to snapshots when the stream fails.
The list and the watch use only snapshots.

### D8. Credentials

The core has a `SessionStore` protocol. Apple platforms use the Keychain with "after first unlock, this device only".
Android uses encrypted storage from skip-keychain.
Password sign-in keeps the token of the server; the server decides when it ends.
Cleartext HTTP is permitted, because most servers are on a home network without a certificate.
The connection screen warns when the address is public and uses HTTP.

### D13. Three secrets, three rules

| Request | Password session | API key |
| --- | --- | --- |
| Commands, data, cover and archive images | `Authorization` header | `X-API-Key` header |
| Camera image and stream | `?token=` from `printers/camera/stream-token` | `X-API-Key` header |
| WebSocket | `?token=` from `auth/ws-token` | the same |

The app asks for a new WebSocket token for each connection, because a token ends after 60 minutes.
The transport keeps no cookies. The client reads the cookie `2fa_challenge` and sends it one time.
The paths of the lists end with a slash (`printers/`, `queue/`, `archives/`); without it the server answers 404.

### D9. Errors are data

The client gives one `APIError`: `unreachable`, `unauthorized`, `forbidden`, `rejected(message)`, `badAnswer`, `cancelled`.
Only `unauthorized` on a request with the stored credential ends the session.
A refused filament check has an object as its reason; the client takes the text from it.
The text for the user comes from the string catalog, except the reason of the server in `rejected`.

### D14. Print again uses the queue

`POST /archives/{id}/reprint` answers 410 in 1.4.1.
The app uses `POST /queue/` with `archive_id` and `printer_id`, as the server recommends.

### D15. The object that prints is the hero
The first design was correct but static, so the user asked for a more modern and lively one.
One thing on each screen has life: the object that prints, with the light of its filament.
Controls float on glass on iOS 26 and macOS 26, and on a material before that.
Android has the same vase, picture, spool and light.
It has no zoom transition, no rolling digits and no glass, because Skip does not have these functions.

### D10. Apps by Tuist, modules by SwiftPM

`Apps/Project.swift` makes three apps: Layerbay (iPhone, iPad, Mac), LayerbayTV and LayerbayWatch.
The watch app is embedded in the iPhone app.
The oldest systems are iOS 18, macOS 15, tvOS 18, watchOS 11 and Android 9 (API 28, the minimum of Skip).
New system materials appear by themselves on newer systems, because we use the standard containers.

### D11. Name and licence

The name Layerbay is one constant and one build setting. The owner can change it before publication.
The licence is Apache-2.0 with a NOTICE that states that the app is independent and not official.
The API use does not make the client a derived work of the server; no server code is in the repository.

### D12. Languages without a UI dependency in the core

The core gives values and keys, not sentences: `PrinterPhase.paused`, `WaitReason.filament`.
The interface has the texts in one string catalog for the shared, TV and watch interfaces.

## Screens in the core

| Model | State (main parts) | Actions |
| --- | --- | --- |
| `AppModel` | route: starting, connection, main | `start`, `enterForeground`, `enterBackground` |
| `ConnectionModel` | address, step, method, fields, error, busy | `setAddress`, `connect`, `setUsername`, `setPassword`, `setKey`, `selectMethod`, `signIn`, `setCode`, `verifyCode`, `startDemo`, `back` |
| `MainModel` | section, server name, demo, live status | `selectSection`, `openSettings`, `closeSettings` |
| `PrinterListModel` | printers, last update, error | `refresh`, `openPrinter`, `closePrinter` |
| `PrinterDetailModel` | printer, camera, command in progress, confirmation, error | `pause`, `resume`, `requestStop`, `confirmStop`, `cancelStop`, `setLight`, `setSpeed`, `setNozzle`, `setBed`, `clearPlate`, `clearProblems`, `dismissError` |
| `QueueModel` | items, item in progress, confirmation, error | `refresh`, `start`, `move`, `requestRemoval`, `confirmRemoval`, `cancelRemoval`, `dismissError` |
| `ArchiveModel` | prints, query, page, selected print, print again | `refresh`, `loadMore`, `search`, `setFavorite`, `openPrint`, `closePrint`, `requestPrintAgain`, `selectPrinter`, `confirmPrintAgain`, `cancelPrintAgain`, `dismissError` |
| `FilamentModel` | spools, low only, query | `refresh`, `showLowOnly`, `search` |
| `SettingsModel` | server, account, version, demo | `signOut` |

`PrinterHub` is not a screen. It owns the live data for the list, the detail screen and the sections.

## Checks

| What | How |
| --- | --- |
| Behavior | Swift Testing on the focused node with the simulated server; macOS and Linux |
| Contract | The same client against a local Bambuddy 1.4.1 with a simulated printer |
| Appearance | Screenshots of each app in light, dark and large text |
| Contrast | A test on the token pairs |
| Android | APK build and a start on an emulator in CI |

## Risks / Trade-offs

- The owner has no printer now → the simulated printer talks MQTT as the server expects; a check with a real printer is still necessary.
- A Skip release changes the build → the versions are pinned, and the core does not depend on Skip.
- The camera in demo mode is a drawing, not a photo → the screen shows it as a demo.
- macOS minutes in CI cost ten times more → macOS jobs run only on demand; Linux jobs run on each push.
- A temperature limit is the same for all printers → the limits are the lower common values; the server and the firmware have their own limits.

## Open Questions

- The final name and the store identifiers. The owner decides before publication.
