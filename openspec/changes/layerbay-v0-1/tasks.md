## 1. Repository

- [ ] 1.1 Tools, hooks, licence, NOTICE, README, AGENTS.md; check: `mise run lint` passes
- [ ] 1.2 Package with all targets; check: `swift build` passes without Skip

## 2. Reflex base

- [ ] 2.1 `ScreenModel`, effects, cancellation; check: unit tests for one publication for each action
- [ ] 2.2 Node, session, wire protocol; check: unit tests for focus, lent actions and errors
- [ ] 2.3 Debug server and the `reflex` tool; check: `reflex serve`, `reflex do`, `reflex ls`

## 3. API client

- [ ] 3.1 Address parser, transport, errors, authentication; check: unit tests for each scenario of `server-connection`
- [ ] 3.2 Models with lenient decoding; check: tests with recorded answers and unknown values
- [ ] 3.3 WebSocket events and the MJPEG parser; check: unit tests with parts of frames

## 4. Demo server

- [ ] 4.1 Simulated server behind the transport; check: tests for pause, queue, favorite and errors

## 5. Core screens (each with a node and a behavior test)

- [ ] 5.1 App, connection, session
- [ ] 5.2 Hub, printer list, live updates, old data
- [ ] 5.3 Printer detail and commands
- [ ] 5.4 Queue
- [ ] 5.5 Archive
- [ ] 5.6 Filament and settings
- [ ] 5.7 Contract test with a local Bambuddy 1.4.1 and a simulated printer

## 6. Design

- [ ] 6.1 Tokens in Swift; check: the contrast test
- [ ] 6.2 String catalog in English and Russian; check: the catalog script

## 7. Apps

- [ ] 7.1 iPhone and iPad; check: build and screenshots in light, dark and large text
- [ ] 7.2 Mac; check: build and a screenshot
- [ ] 7.3 Apple TV; check: build and screenshots
- [ ] 7.4 Apple Watch with the connection from the iPhone; check: build and screenshots
- [ ] 7.5 Android; check: APK build and a start on an emulator in CI

## 8. CI and handover

- [ ] 8.1 Workflows for Linux, Apple and Android; check: green runs
- [ ] 8.2 Release build has no introspection server; check: `nm` finds no symbol
- [ ] 8.3 README with the status of each platform
