This stage starts after `layerbay-v0-1`.

## 1. API

- [ ] 1.1 Record the answers of `resolve`, `import` and `recent-imports` from a real server, without personal data
- [ ] 1.2 Link parser; check: tests with share texts, a profile link, `makerworld.com.cn` and a false host
- [ ] 1.3 Requests and lenient models; check: tests with recorded answers and with absent fields
- [ ] 1.4 Difference between an expired Bambu Cloud sign-in and an expired Bambuddy session; check: test for each 401

## 2. Demo server

- [ ] 2.1 Card, import, repeated import, no sign-in, 403, CAPTCHA; check: one test for each

## 3. Core

- [ ] 3.1 `ImportModel` with its node; check: a behavior test for each scenario of the spec
- [ ] 3.2 Bambu Cloud sign-in; check: tests for the email code, the authenticator code and the CAPTCHA
- [ ] 3.3 Slice job and queue; check: tests for success, failure and a server without a slicer

## 4. Design

- [ ] 4.1 Frames for the card, the extension, the errors and the recent imports in light and dark

## 5. Apps

- [ ] 5.1 Link field and card on iPhone, iPad, Mac and Android; check: screenshots
- [ ] 5.2 Share extension for iPhone, iPad and Mac with the shared keychain group; check: a share from Safari in the simulator
- [ ] 5.3 Share target on Android; check: an intent on the emulator
- [ ] 5.4 "Open in Bambu Studio" on the Mac
- [ ] 5.5 Recent imports on Apple TV; check: a screenshot

## 6. Handover

- [ ] 6.1 Texts in English and Russian; check: the catalog script
- [ ] 6.2 Contract test for the requests that need no Bambu Cloud
