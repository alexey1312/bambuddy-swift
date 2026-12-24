## Context

Bambuddy can show itself to a slicer as a printer. The mode decides what the server does with a file:

| Mode | The server puts the file |
| --- | --- |
| `queue` | in the queue |
| `library` | in the library |
| `review` | in a list that waits for a decision |
| `proxy` | on a real printer |

## Decisions

- **A tray, not a printer.** A virtual printer has no camera and no temperatures.
  The card shows a receiving tray with the models that came in. A new model falls into the tray.
- **The mode selects the content of the tray.** `review` shows the files that wait,
  `queue` the items that wait in the queue, `library` the newest files of its folder.
- **No message, so a timer.** The server sends no live message for a new file in a review.
  The app reads the list each 15 seconds while the section "Printers" is visible.
- **A refusal hides the tray.** The route needs the permission to read the settings.
  An account without it, and an old server, show the printers only.
- **The library loads one time.** The server has no search by name.
  The app reads all files and folders and does the search on the device.
- **The slicer flow is the one of an import.** "Slice" opens the same card at the step after the download.
- **The language is a preference, not a part of the session.** It stays after a sign-out.
  It is in the protected storage that the share extension also reads.

## Risks

- The server does not name the virtual printer of a waiting file.
  Two virtual printers in the mode `review` show the same files.
- A library with thousands of files makes one large answer. The screen shows 60 files at a time.
