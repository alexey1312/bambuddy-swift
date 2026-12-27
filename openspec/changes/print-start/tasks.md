## 1. Client

- [x] 1.1 Read plates, filaments and default options; send a complete order. Check: `PrintStartAPITests`.
- [x] 1.2 Send a list of filament profiles and colors with a slice. Check: `PrintStartAPITests`.
- [x] 1.3 Add both to the contract test. Check: the test against a local Bambuddy 1.4.1.

## 2. Core

- [x] 2.1 `PrintStartModel` with its introspection node. Check: `PrintStartTests`.
- [x] 2.2 Open it from the library, the history and the import. Check: `LibraryTests`, `SectionTests`, `MakerWorldTests`.
- [x] 2.3 Plate and filament profiles in `ImportModel`. Check: `MakerWorldTests`.
- [x] 2.4 Plates, colors and queue fields in the demo server. Check: the tests above.

## 3. Interface

- [x] 3.1 The start screen on the iPhone, iPad, Mac and Android. Check: the pictures of `PrintStartScreenTests`.
- [x] 3.2 The time and the copies in the queue. Check: the picture `queue`.
- [x] 3.3 Texts in Russian and Kazakh. Check: `mise run lint`.
- [x] 3.4 The Android build. Check: `scripts/android_build.sh` and the emulator.
