## 1. Spool in a slot

- [x] 1.1 Assignments in the API, with the numbers of each kind of unit; check: API tests for AMS, AMS HT, rack and external
- [x] 1.2 Demo server with assignments and the three results
- [x] 1.3 `SlotModel` and the actions; check: a behavior test for each scenario, introspection nodes
- [x] 1.4 Selection from a slot and from a spool; check: `ScreenTests`, fold layouts

## 2. File from the device

- [x] 2.1 Test build with SkipKit on an emulator: select a file and read its bytes; check: written result in this file.
  Result of 2026-12-26, SkipKit 1.1.7, release build: files of 3 MB and 300 MB came complete, with the correct names.
  SkipKit copies the file on the main thread, so a large file stops the interface for some seconds.
- [x] 2.2 Upload in the transport with progress and cancel; check: API tests, a 300 MB file with a constant memory use (measured on a Mac: 11 MB more)
- [x] 2.3 Checks of type and name, lost answer, temporary copy; check: a behavior test for each scenario
- [ ] 2.4 Button, "Open with" and drag and drop; check: `ScreenTests` and a run in a simulator.
  Done on an iPhone simulator: the button, "Open with", and a file that waits for the sign-in.
  Open: drag and drop in the Mac app. It builds, but nobody dropped a file yet.
- [x] 2.5 Contract test: upload, same content, plain G-code, damaged 3MF, unknown folder

## 3. End

- [ ] 3.1 Texts, `PRIVACY.md`, site and documents; check: `mise run lint`, `mise run site:check`
- [x] 3.2 Android on an emulator with a release build
- [ ] 3.3 Real printer, with the permission of its owner: a spool for a full slot and for an empty slot
