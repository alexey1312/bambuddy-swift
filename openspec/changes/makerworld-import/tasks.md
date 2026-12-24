This stage starts after `layerbay-v0-1`.

## 0. Checks before the web view

- [x] 0.0 macOS: `WKWebView.url` reports `pushState` and a new hash without a page load
- [ ] 0.1 iOS: the same check in the simulator
- [ ] 0.2 Android: a small view with `doUpdateVisitedHistory`, called from Fuse; check: `pushState` and a new hash on the emulator
- [ ] 0.3 A person goes from model to model on the real site on each system; check: each address arrives
- [ ] 0.4 A person tries the sign-in with email and with Google in the web view; check: the result is in `design.md`

## 1. API

- [x] 1.1 Read the answer of `resolve` from a real server; the repository holds the field names without personal data
- [ ] 1.1a The same for `import` and `recent-imports`. It needs a server with a sign-in to Bambu Cloud
- [x] 1.2 Link parser; check: tests with share texts, a profile link, `makerworld.com.cn` and a false host
- [x] 1.3 Requests and lenient models; check: tests with the field names of a real answer and with absent fields
- [x] 1.4 Difference between an expired Bambu Cloud sign-in and an expired Bambuddy session; check: test for each 401

## 2. Demo server

- [x] 2.1 Card, import, repeated import, no sign-in, 403, CAPTCHA; check: one test for each

## 3. Core

- [x] 3.1 `ImportModel` with its node; check: a behavior test for each scenario of the spec
- [x] 3.2 Bambu Cloud sign-in; check: tests for the email code, the authenticator code and the CAPTCHA
- [x] 3.3 Slice job and queue; check: tests for success, failure and a server without a slicer

- [x] 3.4 `BrowseModel`: address, model id, profile, button; check: a behavior test for each scenario of "The site in the app"

## 4. Design

- [ ] 4.1 Frames for the section with the site, the button, the card, the extension, the errors and the recent imports in light and dark

## 5. Apps

- [ ] 5.0 Section "MakerWorld" with the web view on iPhone, iPad, Mac and Android; check: a local test page, no script and no download
- [ ] 5.1 Link field and card on iPhone, iPad, Mac and Android; check: screenshots
- [ ] 5.2 Share extension for iPhone, iPad and Mac with the shared keychain group; check: a share from Safari in the simulator
- [ ] 5.3 Share target on Android; check: an intent on the emulator
- [x] 5.4 "Open in Bambu Studio" on the Mac
- [ ] 5.5 Recent imports on Apple TV; check: a screenshot

## 6. Handover

- [x] 6.1 Texts in English and Russian; check: the catalog script
- [ ] 6.2 Contract test for the requests that need no Bambu Cloud
