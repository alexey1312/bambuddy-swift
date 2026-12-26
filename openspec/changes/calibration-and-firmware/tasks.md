## 1. Checks of the printer

- [x] 1.1 Checks and sensitivity in the status and the API; check: API tests, the sensitivity is in each request
- [x] 1.2 Command that asks the printer after 4 seconds; check: behavior tests with a printer that goes back
- [x] 1.3 Page and the link to "Watch"; check: `ScreenTests` in three languages

## 2. Calibration

- [x] 2.1 Table of the models with the source of each line; check: a test for each known model and an unknown one
- [x] 2.2 `CalibrationModel` with its node; check: a behavior test for each scenario
- [x] 2.3 Calibration with steps in the demo server
- [x] 2.4 Page and progress; check: `ScreenTests`, `scripts/check_sources.py`

## 3. Firmware

- [x] 3.1 Versions and notes in the API; check: API tests with the slow session
- [x] 3.2 `FirmwareModel` with its node; check: a behavior test for each scenario
- [x] 3.3 Row, notes and next step; check: `ScreenTests`

## 4. End

- [x] 4.1 Texts, site and documents; check: `mise run lint`, `mise run site:check`
- [ ] 4.2 Android on an emulator with a release build
- [ ] 4.3 Real printer, with the permission of its owner: each check on and off, then one calibration
