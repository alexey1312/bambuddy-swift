## 1. Rights

- [x] 1.1 `AccountRights` from `auth/status` and `auth/me`; check: API tests for an account, an API key and no sign-in
- [x] 1.2 Page about a missing right and the remembered account, with an authenticator code; check: behavior tests, introspection node
- [x] 1.3 Check that the password is in no store and that no log or introspection has the session
- [x] 1.4 Switch for Face ID and "Forget this account"; check: behavior tests with a simulated question, a run in a simulator

## 2. Answers to a problem (separate pull request, works with an API key)

- [x] 2.1 `answers`, `job` and `hasFullCode` in `PrinterProblem`; check: API tests with the field names of the server
- [x] 2.2 Command, questions and the answer 502; check: a behavior test for each scenario, introspection actions
- [x] 2.3 Problems with answers in the demo server
- [x] 2.4 Buttons on the page of a printer; check: `ScreenTests` in light and dark, in three languages

## 3. New printer

- [x] 3.1 Requests for search, check and creation; check: API tests with the slow session
- [x] 3.2 `PrinterSetupModel` and its node; check: a behavior test for each scenario
- [x] 3.3 Access code; check: a test looks for the code in the introspection, the errors, the stores and the descriptions
- [x] 3.4 Screens, empty list and help for the display; check: `ScreenTests`, large text, fold layouts
- [x] 3.5 Contract test with the simulated printer: creation, incorrect code, same serial number

## 4. End

- [x] 4.1 Texts in Russian and Kazakh, `PRIVACY.md`, site and `docs/data.md`; check: `mise run lint`, `mise run site:check`
- [x] 4.2 Android: the screens on an emulator with a release build
- [ ] 4.3 Real printer, with the permission of its owner: add a printer, and one answer of each group that occurs
