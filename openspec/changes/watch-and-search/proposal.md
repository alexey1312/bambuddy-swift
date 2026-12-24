## Why

A Bambuddy server can look at the camera and search for a failed print,
but the app does not show its result.
The search in the history knows only names,
and a person remembers a color, a material or a time.
The text about ended filament is in English in each language, except on the page of a printer.

## What Changes

- The app shows what the failure detection of the server says about a print, with an alarm and its history.
- An alarm offers "Pause". The app never pauses or stops a print by itself.
- The app never says that a print is good when the detection has no picture.
- The search in the history understands a sentence, for example "blue PETG under 2 hours",
  in English, Russian and Kazakh.
  It shows what it understood, and a tap removes one part.
- On a device with Apple Intelligence, the language model of the device understands a described color,
  for example "the color of the sea".
  The text does not leave the device.
- The list, the watch, the TV and the messages have the text about ended filament in the language of the app.

## Capabilities

### New Capabilities

- `failure-watch`
- `plain-search`

## Impact

- The app reads `obico/printer-status` while a print runs, and `obico/status` for the history.
- The webhook of the app takes one more event. The push service needs a new version for this message.
- The server has no change.
