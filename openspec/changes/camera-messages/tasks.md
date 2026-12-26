## 1. Core

- [x] 1.1 `PrintNotice`: the picture, the state and the buttons, with a limit of time. Check: `PrintNoticeTests`.
- [x] 1.2 A link that opens the printer with the question about the stop. Check: `PrintNoticeTests`.

## 2. iPhone and iPad

- [x] 2.1 The extension with the picture and the buttons. Check: the simulator with a local Bambuddy 1.4.1. The simulator does not start the extension for a simulated push message, so a real iPhone must check that step.
- [x] 2.2 The commands of the buttons. Check: the simulator with a simulated printer.
- [x] 2.3 The same picture in a message without the push service. Check: the code uses the same function.

## 3. Push service

- [x] 3.1 `mutable-content` in each message about a printer. Check: the tests of `push`.

## 4. Android

- [x] 4.1 The picture and the buttons in a message, and the buttons in the progress. Check: the emulator with a simulated printer.
