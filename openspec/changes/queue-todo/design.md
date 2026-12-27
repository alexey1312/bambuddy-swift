## Context

`GET /queue/todo` of Bambuddy 1.4.1 gives groups of printers with entries.
The server decides what an entry is. It ignores prints that wait for a time.

| Kind | Title | Button |
| --- | --- | --- |
| `plate_clear` | Clear the plate | The plate is clear |
| `plate_changer_empty` | Put in clean plates | The plates are in |
| `load_filament` | Load the filament, or change the spool | Open the filament |
| `start_staged` | Start the print | Start |
| `last_print_failed` | Check the last print | Continue the queue |
| `sensor_interlock` | A sensor stops the start | None |
| `power_on_failed` | The printer did not switch on | Open the printer |
| `no_sd_card` | Insert the card | None |
| `restore_file` | A file is missing | None |

## Decisions

**The list is a part of the queue and not a new section.**
The entries explain why the prints below them wait.

**The app asks before each command that can start a print.**
After "The plate is clear", the server can start the next print immediately.
This is the same question as for the button "Start".

**An entry leaves when the server confirms it.**
The app reads the list again after each command. A failed command keeps the entry and shows the reason.

**An old server has no list.**
The queue works without it, and no error appears.

**An unknown kind does not appear.**
A later version of the server can have new kinds, and an entry without words helps nobody.
