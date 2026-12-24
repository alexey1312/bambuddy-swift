## Context

The server sends a command to the printer and does not wait for the result.
The status shows the result later, or it does not show it at all.

## Decisions

- **One command at a time.** The rule of version 0.1 stays.
- **The end of a command.** A load ends for the app when the printer starts the change or has the filament.
  The status then shows the change, so the light and the other controls are available during it.
  The status has no position and no answer to a skip. These commands end when the server accepts them.
- **Slot numbers.** The number of a slot depends on the type of the AMS.
  The AMS 3H has the numbers 28 to 36, the AMS 3P has 37 to 43, and the AMS HT has the number of its unit.
- **Movement has no limit in the printer.**
  The server reports that the firmware does not stop such a move at the end of an axis.
  The app needs the start position first, it moves only without a print, and the largest step is 30 mm.
  The app moves the nozzle and the bed together by 1 mm at most, or back by the distance that it opened before.
- **Drying temperature.** The app starts with the plan of the server.
  When the filament ends stay in the AMS, the plan has a lower safe value, and the app takes it.
- **All objects.** The app does not skip the last object. "Stop" does this.

## Risks

- A different app can move the printer at the same time. The text of the panel asks the person to look at the printer.
- No test on a real printer is a part of this change.
