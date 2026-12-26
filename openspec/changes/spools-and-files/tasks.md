## 1. Spool in a slot

- [ ] 1.1 Assignments in the API, with the numbers of each kind of unit; check: API tests for AMS, AMS HT, rack and external
- [ ] 1.2 Demo server with assignments and the three results
- [ ] 1.3 `AssignmentHub` and the actions; check: a behavior test for each scenario, introspection nodes
- [ ] 1.4 Selection from a slot and from a spool; check: `ScreenTests`, fold layouts

## 2. File from the device

- [ ] 2.1 Test build with SkipKit on an emulator: select a file and read its bytes; check: written result in this file
- [ ] 2.2 Upload in the transport with progress and cancel; check: API tests, a 300 MB file with a constant memory use
- [ ] 2.3 Checks of type and name, lost answer, temporary copy; check: a behavior test for each scenario
- [ ] 2.4 Button, "Open with" and drag and drop; check: `ScreenTests` and a run in a simulator
- [ ] 2.5 Contract test: upload, same content, plain G-code, read-only folder

## 3. End

- [ ] 3.1 Texts, `PRIVACY.md`, site and documents; check: `mise run lint`, `mise run site:check`
- [ ] 3.2 Android on an emulator with a release build
- [ ] 3.3 Real printer, with the permission of its owner: a spool for a full slot and for an empty slot
