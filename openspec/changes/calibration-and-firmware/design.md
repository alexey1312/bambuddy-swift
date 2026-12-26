## Context

These facts come from the behavior of the API of Bambuddy 1.4.1.

**Calibration**

- `POST /printers/{id}/calibration` takes five switches: bed level, vibration, motor noise, nozzle offset, hot bed.
- The server does not check if a print is in progress. It also does not check if the model has the function.
- Success says that the server sent the command. The status shows the current step in `stg_cur` and the plan in `stg`.
- There is no request to cancel a calibration.
- During a calibration, the printer reports a print with the state "RUNNING".
  The job has the name `auto_cali_for_user` or `auto_cali_for_user_param`.
- The web page of this version does not use this request or the request for the checks.
  So these requests have less use than the others, and a real printer must confirm them.

**Checks**

- `POST /printers/{id}/print-options` takes the name of a check, `enabled` and `sensitivity`.
- Without `sensitivity`, the server sends "medium" and so replaces the value of the person.
- The "spaghetti" sensitivity also changes the sensitivity for a heap of filament in the waste chute.
- For 3 seconds after a change, the status shows the wish and not the answer of the printer.
- The status has no field that says if a model has a check. A missing check looks like "off".
- The messages of the WebSocket have no checks. Only the answer of `GET /printers/{id}/status` has them.
- `POST /printers/{id}/refresh-status` asks the printer for its complete status.

**Firmware**

- `GET /firmware/updates/{id}` gives the current version, the newest version and the notes.
  The server asks Bambu Lab for them, so the first answer can be slow.
- The owner of the server can switch this check off. Then `latest_version` is empty.
- The server can also copy a firmware to the card. The app does not use this.

## Decisions

**1. The app is the guard for a calibration.**
It offers a calibration only in the phases idle, finished and failed, and not while the plate waits for its clearance.
It reads the status directly before the command, and it asks if the plate is empty.
A start on the server between this read and the command stays possible. The time is less than a second.

**2. The app shows only calibrations that the model has.**
Bed level and vibration are for all models. Nozzle offset is for a printer that reports two nozzles.
Motor noise, hot bed and other nozzle systems use a table in the core.
The table comes from two public sources of Bambu Lab:
the [list of functions](https://github.com/bambulab/BambuStudio/tree/master/resources/printers) in Bambu Studio,
and, for the motor noise of X1, X1C, P1P, P1S and P2S, the guides for the display of the printer.
We read them on 2026-12-26. An unknown model gets only the first two.
Alternative: show all five. The printer then ignores a command without an error.

**3. A calibration has a page of its own while it is in progress.**
It shows the current step and tells the person not to open the door and where to stop it: on the display.
The app does not promise a remaining time, because the server gives none.

The app does not show a calibration as a print.
In the core, it is a busy printer without a job, so no message says that a print is complete.

**4. The app asks the printer before it believes a check.**
It shows "in progress" and waits 4 seconds, because the server ignores the printer for 3 seconds.
Then it asks the printer for a complete status and reads it 2 seconds later.
If the value went back, the app says that the printer did not accept it and that the model may not have this check.

**5. The app always sends the sensitivity of the status** when only the switch changes.
It offers low, medium and high. The server also accepts "never halt", but it then sends no sensitivity to the printer.

**6. Different names for two detectors.**
"Checks of the printer" are here. "Watch" is the failure detection of the server. Each page links to the other.

**7. The app only shows the firmware.**
It shows the version, the newer version and the notes, and it names the place on the display for the installation.
The notes come from Bambu Lab in English. The app says so and shows them as plain text.
Alternative: copy the file to the card. A new firmware can end the access of other apps, and there is no way back.

## State and actions

- `CalibrationModel`: `toggle(part)`, `request`, `confirm`, `cancel`. State: parts of the model, selection, step.
- `PrinterDetailModel`: `setCheck(check, on, sensitivity)` as a `PrinterCommand`.
- `FirmwareModel`: `refresh`. It reads the version when the page of the printer opens.
  The notes are on a panel of the printer, which also opens for an offline printer.

## Screens

```text
 Calibration               Checks of the printer      Firmware
+----------------------+  +----------------------+  +-----------------------+
| [x] Bed level        |  | First layer    (on ) |  | Now  01.02  New 01.03 |
| [x] Vibration        |  | Spaghetti      (on ) |  | Notes (English)     > |
| [ ] Nozzle offset    |  |  low [medium] high   |  | Install it on the     |
| Plate must be empty  |  | The printer pauses   |  | display: Settings,    |
| [ Start ]            |  | when it finds one.   |  | Firmware              |
+----------------------+  +----------------------+  +-----------------------+
```

## Risks

- The demo server and the simulated printer cannot prove a movement. Each part needs a real printer and its owner.
- Until this check is complete, the parts are only in test builds.
