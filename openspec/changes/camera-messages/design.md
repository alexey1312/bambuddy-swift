## Context

- An instant message comes from the push service through Apple. The payload has the text and the number of the printer.
- With `mutable-content`, iOS starts an extension before it shows a message.
  The extension has about 30 seconds and 24 MB. When it does not end in time, iOS shows the original text.
- The session is in a shared keychain group, and it is readable after the first unlock of the phone.
- `GET /printers/{id}/camera/snapshot` gives a JPEG. The server can need some seconds for the first picture.
- On Android, the app reads the server itself, so the picture comes in the same check.

## Decisions

**The phone selects the buttons, not the push service.**
The extension reads the state of the printer and knows if a pause is possible now.
The service does not know this, and it stays without knowledge of the printers.
A phone without a way to the server has no use for the buttons.

**The buttons follow the state.**

| State of the printer | Buttons |
| --- | --- |
| Prints | Pause, Stop |
| Paused | Resume, Stop |
| Different | None |

**"Stop" opens the app with its question.**
A pause has no cost, so its button works without the app.
A stop ends the print for always, and a button in a message is easy to touch by accident.
The app has the same rule on each other screen.

**The time for the picture has a limit.**
The extension waits 20 seconds for the picture. The text is more important than the picture, so an error of the camera is no error of the message.
The state and the picture come at the same time, so a slow camera does not remove the buttons.

**An answer after a pause.**
A pause that works needs no message, because the push service sends one.
A pause that does not work replaces the message with a text about the reason.

## Risks

- The embedded Tailscale runs only in the app. An extension has too little memory for it.
  Away from home, a person with only this way gets the text. The Tailscale app works.
- The extension needs a new identifier in the account of the developer before a release.
- The first picture after a long time can need more than 20 seconds. The message is then a text with buttons.
