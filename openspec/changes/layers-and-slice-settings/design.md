## Context

These facts come from the behavior of the API of Bambuddy 1.4.1 and from measurements on a real server.

- `GET /library/files/{id}/gcode?plate=N` gives the G-code of one plate as one text.
  The answer has a `Content-Length`. It has no compression and no ranges.
- The G-code has a different size than the archive. The archive also holds the model and the pictures.

  | File | Archive | G-code | Time in the home network |
  | --- | --- | --- | --- |
  | Small support test | 0.6 MB | 1.3 MB | 1 s |
  | Dragon, five colors | 73 MB | 30 MB | 7 s |
  | Shoe, 47 hours of print | 139 MB | 163 MB | 49 s |

- `GET /slicer/preset-values?source=…&id=…` gives the values of a process profile, with its parents.
  All values are texts. A speed is a list with one value for each kind of nozzle.
  `resolved` is false when the slicer service cannot give the values.
- `POST /library/files/{id}/slice` takes `process_overrides`, an object of setting and value.
  The server writes these values last, over the profile and over the values that it takes from the file.
  The server ignores a wrong key and gives no message.
- With `use_embedded_settings`, the server loads no profile. It then also ignores `process_overrides`.
- The server slices with the settings of the file also when the slice with the profiles fails.
  The result then has `used_embedded_settings: true`. This is the only sign.
- The server keeps the supports of a project file when the profile has none.
  So "no supports" in a profile does not say that the result has none.

## Decisions

**The G-code goes to the disk, and the reader takes it in parts.**
A text of 163 MB in memory, and its lines as Swift strings, would end the app on a phone.
The reader works on bytes and keeps 14 bytes for each line of plastic.
The file on the disk goes away after the reading.
The alternative is a download of the archive with ranges and an own reader for ZIP.
It is smaller for some files, larger for others, and more code.

**One Metal view for both views.**
The view draws each line of plastic as an instance of one shape: a flat strip with four corners that looks at the eye.
The shader gives the strip the light of a round bead.
The graphics processor reads the memory of the reader, so there is no second copy.
Only the simulator copies it, because its graphics driver is a different process.
The selected layer is only the end of a range, so the slider makes no new geometry.
A SwiftUI `Canvas` was the alternative. It draws one layer well, but not a model with a million lines.

**The slider is vertical, at the right side, and it is a map of the print.**
The owner selected it. The alternative was a drum with layers below the drawing: it does not show the complete print.
The length of a bar is the plastic of its layers, not their time. The G-code has no exact time for each layer.
The finger does not need to be on the handle. A movement to the left is slower, for an exact layer.
The handle is outside the area of the drawing, so the model does not go under it at the start.
VoiceOver gets a usual slider with the number of the layer.

**Hidden lines are not in the picture, and the app says what it leaves out.**
The Model view needs the walls of all layers, but the infill of the covered layers is not visible.
The view draws all lines of the last 15 layers, and only the outer lines below them.
When several layers have the height of about one pixel, it draws one of them in place of all.
When a person hides the outer walls, it draws all lines.
The Layer view always has all lines.

**The geometry is not in the JSON of the state.**
The state holds the facts: layers, heights, line types, filaments, the layers with supports.
The introspection node shows the facts, so a behavior test can check the screen without a picture.

**Android gets the layers later, and the settings now.**
The reader is plain Swift and works there. The picture does not: Skip has no Metal and no `Canvas`.
The screen needs an own view with OpenGL ES in Kotlin, a bridge for the geometry, and a check on a real phone.
There is no Android phone for this check now. The app shows no button for a screen that does not exist.

**Only changed settings go to the server.**
The app shows the values of the profile. A value that nobody changed is not in the request.

**The speed is a part of the profile.**
A profile has a speed for each type of line and each kind of nozzle. The app multiplies all of them with one factor.
The first layer, bridges and overhangs keep their speed, because a fast first layer comes off the plate.

**An infill of 100 percent also changes the pattern.**
The slicer refuses the pattern of some profiles, for example `grid`, at 100 percent.
The app then sends `zig-zag`, which a slicer accepted in a test.

**The switch "Use the settings of the file" and the settings exclude each other.**
Only a 3MF file has settings. An STL or STEP file has no switch.
The server ignores the changes when the switch is on. So the settings are off then, and the screen gives the reason.

## Measurements

A Mac with the Release build of the reader. The numbers of the layers are the same as in the header of each file.

| File | Lines of plastic | Layers | Reading | Memory of the lines |
| --- | --- | --- | --- | --- |
| Small support test | 94 904 | 240 | 0.02 s | 1.3 MB |
| Dragon, five colors | 708 791 | 118 | 0.12 s | 14 MB |
| Shoe, 47 hours of print | 5 005 824 | 1433 | 0.55 s | 79 MB |

One picture of the shoe at the size of an iPhone took 20 ms on this Mac, with the wait for the result.
There is no measurement on a real iPhone yet.

## State and actions

`LayersState`: the file, the plates, the plate, the phase (download with bytes, reading, ready, error), the facts, the layer,
the view, the coloring, the hidden line types.
`LayersAction`: `selectPlate`, `setLayer`, `step`, `setLook`, `setColoring`, `toggleKind`, `toggleFilament`, `showFirstLayer`, `showSupports`,
`retry`, `close`.
`SliceForm` gets `settings` and `processValues`.
`ImportAction` gets `setSetting`, `setSupports`, `setOnlyFromPlate`, `resetSetting` and `openLayers`.

## Risks

- A different slicer can write different comments. The reader knows the comments of Bambu Studio and OrcaSlicer.
  An unknown type of line has the type "other", and the line stays visible.
- The picture shows the plan of the slicer, not the result of the printer.
- No check on a real printer is possible now.
