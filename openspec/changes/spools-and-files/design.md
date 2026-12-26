## Context

These facts come from the behavior of the API of Bambuddy 1.4.1.

- `GET /inventory/assignments` needs the right to see assignments. `POST` and `DELETE` need `inventory:update`.
- `POST` replaces the spool of the slot. With `move`, it also removes the spool from its other slots.
  Without `move`, one spool can be in two slots.
- `POST` also sends the material and the color to the printer. Its answer has three results:
  `configured` (sent), `pending_config` (the slot is empty) and `printer_offline`.
  `configured` says that the server sent the values, not that the printer accepted them.
- An external spool has the unit 255 and the slots 0 and 1. The status uses other numbers for them.
- `DELETE` answers 404 when the slot has no spool.
- `GET /settings/` contains `spoolman_enabled`.
- `POST /library/files` is a multipart request with the field `file`. The folder is a query value.
- The server refuses a plain `.gcode` file, a `.3mf` file that is not a ZIP file,
  and a name with characters that the card of a printer cannot store.
- The answer has `duplicate_of` when the library has the same content. The server saves the file nevertheless.
- The server reads the complete file into its memory. A proxy before the server can have a lower size limit.

## Decisions

**1. The app always sends `move: true`.**
A real spool is in one place. Alternative: ask each time. This adds a question with only one sensible answer.
The confirmation names the old slot, so the move is visible.

**2. Two ways to the same dialog.**
From a slot on the page of a printer, the person selects a spool.
From a spool in "Filament", the person selects a printer and a slot.
The list for a slot starts with spools that have the material and a similar color of the slot.

**3. A question only for the slot that feeds the current print.**
The assignment changes the filament values of the slot.
For other slots a question is a needless step, and the person can undo the action.

**4. The app shows the results in different words.**
"Sent to the printer", "The printer gets the values when you insert the spool" and "when it is online again".
The answer can also have none of the three values. The app then says that the printer did not get the values.

**5. The upload reads from the disk.**
The app writes the multipart body to a temporary file and uses an upload task.
Alternative: `Data` in memory, as for each request of today. A model of 300 MB can then end the app on a phone.
Cost: a new function in the protocol of the transport, in the demo server and in the test transports.
The app deletes the temporary file after success, failure and cancel, and at the next start.

**6. No automatic second try.** The server would save the file two times.
After a lost answer, the app reads the folder and looks for the name and the size.

**7. The app has no size limit of its own.** It shows the size before the start.
The answer 413 gets its own text about the proxy before the server.

**8. Ways to a file.** The button in the library on all platforms, "Open with Layerbay" for 3MF and STL files
on the iPhone, iPad and Mac, and drag and drop on the Mac.
The share extension of today accepts only links; files in it are a later step, because its memory limit is low.

## State and actions

- `SlotAssignment` and `SlotPlace` in the API. `SlotModel` in `MainModel` has the assignments, the two ways
  to the dialog and the question. The page of a printer and "Filament" share it.
  It reads the list again after `inventory_…` and `spool_…` events.
- Actions of `SlotModel`: `choose`, `selectSpool`, `selectSlot`, `remove`, `confirm`, `cancel`, `close`.
- `LibraryModel`: `selectFile`, `upload`, `cancelUpload`, `openUploaded`. State: name, size, progress, folder, result.
  The introspection shows the name and never the path.

## Screens

```text
 Slot A2                       Library / Toys          [ ^ ]
+-------------------------+   +-----------------------------+
| (o) PETG  blue          |   | benchy.3mf        12.4 MB   |
| Spool: none             |   | ########------ 58 %   [ x ] |
| [ Select a spool ]      |   +-----------------------------+
+-------------------------+   | Ready. [ Slice ]  [ Close ] |
| (o) PETG Blue  640 g  > |   +-----------------------------+
| (o) PETG Navy  120 g  > |
| (o) PLA White  900 g  > |
+-------------------------+
```

## Risks

- The numbers of the units differ for AMS HT, rack units and external spools. The tests must have each kind.
- SkipKit is new in the project. A small test build on an emulator comes before the screens.
  If it fails, the upload starts without Android, and the plan says so.
