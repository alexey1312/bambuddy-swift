## 1. Client

- [x] 1.1 Download with progress; the G-code of a plate. Check: `LayersTests`.
- [x] 1.2 Values of a process profile, `process_overrides`, `used_embedded_settings`. Check: `LayersTests`.

## 2. Core

- [x] 2.1 The reader for G-code. Check: `GCodeReaderTests`, and the real files of the owner on the Mac.
- [x] 2.2 `LayersModel` with its introspection node. Check: `LayersModelTests`.
- [x] 2.3 The settings in `ImportModel`. Check: `SliceSettingsTests`.
- [x] 2.4 G-code and profile values in the demo server. Check: the tests above.

## 3. Interface

- [x] 3.1 The design in OpenDesign, folder `layers`. Check: its notes agree with `docs/design/DESIGN.md`.
- [x] 3.2 The Metal view. Check: `LayerPictureTests` and the simulator.
- [x] 3.3 The screen of the layers on the iPhone, iPad and Mac. Check: the simulator.
- [x] 3.4 The settings in the slice sheet. Check: the pictures of `ScreenTests` and the simulator.
- [x] 3.5 Texts in Russian and Kazakh. Check: `mise run lint`.

## 4. Release

- [x] 4.1 Memory and time with a G-code of 163 MB. Check: the numbers are in `design.md`.
- [ ] 4.2 The Android build. Check: `android.yml`.
- [x] 4.3 The version and the site. Check: `mise run site:check`.
- [ ] 4.4 TestFlight for the iPhone and iPad. Check: the build is VALID in App Store Connect.
