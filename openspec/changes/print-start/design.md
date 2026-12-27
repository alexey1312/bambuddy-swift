## Context

These facts come from the behavior of the API of Bambuddy 1.4.1.

- `GET /library/files/{id}/plates` and `GET /archives/{id}/plates` give the plates.
  Each plate has an `index`, a name, a time, a weight and its filaments with `slot_id`, `type`, `color` and `used_grams`.
  A plain G-code file has no plates.
- `POST /queue/` takes `plate_id`, `ams_mapping`, `quantity`, `scheduled_time`, `manual_start` and the print options.
- `ams_mapping` is a list. The place in the list is `slot_id - 1`, and the value is the number of the tray for the whole printer.
  These are the same numbers as `tray_now`. `-1` marks a slot that the plate does not use.
- The server fills a missing mapping itself, and a mapping that has only `-1`.
  In a mapping with at least one tray, `-1` sends the color to the external spool.
- A print option that is not in the request gets its value from the settings of the server.
  `bed_levelling`, `flow_cali` and `nozzle_offset_cali` have three values: `off`, `on` and `auto`.
- `quantity` makes several items in the queue.
- `scheduled_time` with a time zone is correct. A time in the past starts the print at once.
- `GET /library/files/{id}/filament-requirements?plate_id=…&full_slots=true` gives all filaments of a project.
  `used_in_plate` marks the filaments of the plate. For a file without this data, the server slices a preview first, and this takes time.
- `filament_presets` and `filament_colours` of a slice are lists in the order of the filaments of the project.

## Decisions

**One model for all sources.**
`PrintStartModel` gets a source and shows its plates.
The library, the history and the import only open it and receive the name of the printer at the end.
The alternative is a dialog in each of the three models. It costs three copies of the same rules.

**The server selects the slots until a person takes over.**
The server sees the AMS at the moment of the print, and the app sees it some hours earlier.
When a person takes over, the app fills in the best slots, and each color needs a slot.
A partial mapping would send a color to the external spool, so the app does not send one.

**The app sends only changed options.**
The screen shows the values of the server settings, but a value that nobody changed is not in the request.
Thus a later change of the settings has an effect on old habits too.

**A date in the past is an error.**
The server starts such a print at once, and nobody expects this at night.

**One filament profile for each color, also for colors that the plate does not use.**
The list of the slicer has places and not names. The app shows only the used colors and fills the others itself.

**No answer is not a refusal.**
After a timeout, the print can already be in the queue.
The screen says this, so a person does not add the print a second time.

## State and actions

`PrintStartState`: the job, the printers, the plates, the selected plate, the slots of the colors, copies, start, date, options.
`PrintStartAction`: `selectPrinter`, `selectPlate`, `setOwnSlots`, `selectSlot`, `setCopies`, `setStart`, `setDate`, `setOptions`,
`openColor`, `confirm`, `cancel`, `reload`, `dismissError`.
`ImportAction` gets `selectSlicePlate` and `selectFilament`.

## Risks

- The match of a color to a slot can be wrong. The app then shows the material and the color of both, and a person corrects it.
- No check on a real printer is possible now. The contract test proves only that the server stores the values.
