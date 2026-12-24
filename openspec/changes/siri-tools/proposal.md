## Why

Siri knows four fixed sentences of the app.
A person also asks about a model, the filament or an old print, and says it in free words.
From iOS 27.3, Siri AI can select an action of an app for such a request.

## What Changes

- The Shortcuts app gets three actions: add a model to the queue, filament left, and find old prints.
- Siri AI can use these three and the four old actions as tools.
- A model that comes from Siri waits in the queue until a person starts it in the app.
- There is no action that stops a print, starts a print or changes a temperature.

## Capabilities

### New Capabilities

- `siri-tools`

## Impact

- The tools are a developer preview of Apple.
  They work for a build from Xcode and for internal testers of TestFlight,
  on a device with Apple Intelligence and iOS 27.3.
  Siri AI has no Russian and no Kazakh.
- The three actions work in the Shortcuts app from iOS 18 in each language.
- The server has no change. The app uses `manual_start` of the queue.
