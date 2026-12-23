## 1. Repository

- [x] 1.1 Tools, hooks, licence, NOTICE, README, AGENTS.md; check: `mise run lint` passes
- [x] 1.2 Package with all targets; check: `swift build` passes without Skip

## 2. Reflex base

- [x] 2.1 `ScreenModel`, effects, cancellation; check: unit tests for one publication for each action
- [x] 2.2 Node, session, wire protocol; check: unit tests for focus, lent actions and errors
- [x] 2.3 Debug server and the `reflex` tool; check: `reflex serve`, `reflex do`, `reflex ls`

## 3. API client

- [x] 3.1 Address parser, transport, errors, authentication; check: unit tests for each scenario of `server-connection`
- [x] 3.2 Models with lenient decoding; check: tests with recorded answers and unknown values
- [x] 3.3 WebSocket events and the MJPEG parser; check: unit tests with parts of frames

## 4. Demo server

- [x] 4.1 Simulated server behind the transport; check: tests for pause, queue, favorite and errors

## 5. Core screens (each with a node and a behavior test)

- [x] 5.1 App, connection, session
- [x] 5.2 Hub, printer list, live updates, old data
- [x] 5.3 Printer detail and commands
- [x] 5.4 Queue
- [x] 5.5 Archive
- [x] 5.6 Filament and settings
- [x] 5.7 Contract test with a local Bambuddy 1.4.1 and a simulated printer

## 6. Design

- [x] 6.1 Tokens in Swift; check: the contrast test
- [x] 6.2 String catalog in English and Russian; check: the catalog script
- [x] 6.3 Motion, light and floating controls (D15); check: the render test in light and dark

## 7. Apps

- [x] 7.1 iPhone and iPad; check: build and screenshots in light, dark and large text
- [x] 7.2 Mac; check: build and a screenshot
- [x] 7.3 Apple TV; check: build and screenshots
- [x] 7.4 Apple Watch; check: build and screenshots
- [ ] 7.6 Connection from the iPhone to the watch; check: a pair of simulators or devices
- [ ] 7.5 Android; check: APK build and a start on an emulator in CI

## 8. CI and handover

- [ ] 8.1 Workflows for Linux, Apple and Android; check: green runs
- [x] 8.2 Release build has no introspection server; check: `nm` finds no symbol
- [x] 8.3 README with the status of each platform
