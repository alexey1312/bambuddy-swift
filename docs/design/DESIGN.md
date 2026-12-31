# Layerbay

Layerbay helps a home printer owner check one to four printers.
The camera shows the condition of the print.
The shape of the model shows the progress.
A short instruction tells the owner when to act.

## Principles

- Show the object first.
  Keep the status, time left, and finish time near the camera.
- Use the filament as the source of the accent color.
  Keep controls, backgrounds, and navigation neutral when the color changes.
- Reserve amber for conditions that need action.
  Use a warning symbol and name the problem.
  Give the next action in the same view.
- Keep the print and the next job separate.
  A finished print stays on the plate until the owner confirms removal.
- Use system bars and lists.
  Restrict glass to navigation and floating controls.
  Keep content on opaque surfaces.
- Let the print light its page.
  The glow has the color of the filament and stays behind the camera.
- Use SF Pro on Apple devices and Roboto on Android.
  Use tabular digits for time, temperature, weight, and progress.
  Increase the row height when the text size increases.

## Print states

```text
Idle ── Start print ──> Printing ── Last layer ──> Finished
                          │   ▲                      │
              Pause or    │   │ Resume               │ Remove the print
              runout      ▼   │                      │ and confirm
                         Paused                      ▼
                           │                        Idle
                           └── Confirm stop ───────> Idle
```

A stop from Printing also needs confirmation.
A runout requires a replacement spool before the owner can resume.
A ready job stays in the queue until the owner starts the job.

## Components

| Component | Parts | States and behavior |
| --- | --- | --- |
| Printer list | Name, camera or printer illustration, status, next action | Show progress for an active print. Show the empty plate when idle. Identify a runout with an amber warning. |
| Camera | Image, live indicator, expand control, model control | Show the camera or the model. Keep the chamber light independent of the selected view. |
| Layer progress | Model outline, printed layers, boundary, percentage, layer count | Show color below the current layer. Keep the remaining shape neutral. Show the full object at completion. |
| Time | Time left, local finish time | Show both times during a print. Remove the finish estimate during a pause. |
| Temperature row | Nozzle, bed, chamber, current value, target | Use degrees Celsius. Put the target after the slash. A zero target indicates that the heater is off. |
| AMS slot | Slot number, spool color, percentage left, active outline | Show the loaded spool. Select a slot to replace the spool. Keep the slot number visible for similar colors. |
| Print controls | Chamber light, speed, pause, resume, stop | Update the light and speed in place. Replace Pause with Resume during a pause. Confirm Stop in a separate sheet. |
| Runout notice | Warning symbol, material, color, action | Identify the empty supply. Show a compatible spool and the required weight before resumption. |
| Plate clearance | Finished object, duration, weight, next job, confirmation | Ask the owner to clear the plate. Show the next job for review after confirmation. |
| Queue item | Model, target printer, estimate, filament, position | Move the job in Edit mode. Block the start if the printer is busy or a filament is missing. |
| Virtual printer | Name, state, tray with files, number of files | Show a tray and no camera. Put each new file into the tray. Draw layers for a file without a picture. |
| Fan | Wheel, percentage, name | Turn the wheel as fast as the fan. Stop it at zero. |
| Filament route | Spool, tube, nozzle | Fill the tube with the color of the filament. A drop shows a loaded nozzle. |
| Dryer | Warm air, time left, temperature | Start with the recommended values. Warn above them. |
| Plate map | Numbers at the places of the objects | Select an object on the map or in the list. Keep one object. |
| Widget | Picture, progress, end time, printer | Show the last confirmed progress. Color the picture up to the last layer. |
| Live Activity | Stack of layers in the color of the filament, progress, end time | Say that the value is old after the end time. |
| Movement | Arrows around the plate, gap between nozzle and bed, step | Keep the arrows off until the printer is at its start position. |
| Folder | Bin with up to three models, name, number of files | Open the folder in the same list. Show the way back above the files. |
| Library file | Picture, name, print time or file type | Offer the queue for a sliced file and the slicer for a different file. |
| Layers | Drawing, view (model or one layer), colors, legend, vertical slider, "First layer", "Supports", "All layers" | Put the slider at the right side of the drawing. It is also a map: a bar shows the plastic of its layers in the colors of the drawing. Keep the other controls below or beside the drawing. A tap on the legend hides a type of line. The thin line next to the slider shows the layers with supports. The colors are in `LineColor.swift`: they have a contrast of 3:1 and no amber. |
| Slicing setting | Name, value between minus and plus, way back | Show the value of the profile. Give a changed value the accent color, and name the value of the profile below it. |
| History item | Model, date, result, duration, weight | Search by name, printer, color, or material. Filter by result. Show the full record on selection. |
| Print again | Previous job, target printer, queue action | Confirm the target before adding a copy to the queue. Keep the original record. |
| New print | Model on the plate, plates, printer, color with its tube and spool, copies, start, options, result bar | Keep the main button and the result visible: only the form scrolls. Open the slots of one color at a time. Put the reason of a blocked print next to the button. |
| Spool | Illustration, material, location, weight | Mark a spool below 100 g as low in the demo. Allow a weight change or a spool change. |
| Spool form | Spool, slider, material, color swatches | Change the spool together with the fields. Send only the changed values. |
| Statistics | Spool with weight and length, bars, results, materials | Use one color for the bars. A tap on a bar shows its date and numbers. |
| Power | Plug, watts, switch | Keep the switch off during a print. Ask before the power goes off. |
| Maintenance | Task, used part of the interval, "Done" | Put a late task first. Ask before the counter starts again. |
| Timelapse | Video from the server | Show the button only if the print has a video that the device plays. |
| Connection | Server address, API key or sign-in fields, demo entry | Keep the form available after an error. Explain how to check the address and network. |
| Add a printer | Drawing of a printer, network sign, search line, found printers, access code, two steps of the check | Put one main action at the bottom. Put the network sign on the lower right corner of the drawing. The check mark takes the same place. Show the filled data as a card, so only the code is open. Clear only a rejected code. |
| Camera wall | Cameras, names, progress, status, focus outline | Fill the screen: three printers have one large camera and two small ones. Start the focus on the first printer. Select a camera to open its printer. |

## Filament color and contrast

Use the raw spool color for the swatch and the model.
Use the active slot for a print with more than one color.
Keep the swatch boundary visible against the surface.
Give white and black spools a contrasting outline and a text label.
Use a neutral default accent when the current printer has no job.

1. Read the sRGB color of the active filament.
2. Convert each channel to a value between zero and one.
3. Convert each channel to linear light with the formula below.
4. Calculate the relative luminance of the filament and each adjacent surface.
5. Keep the filament color for text if every ratio is at least 4.5 to 1.
6. Otherwise, mix the original color with black on light surfaces or white on dark surfaces.
7. Increase the mix by two percentage points at each step.
8. Use the first result that passes on all required surfaces.
9. Check the light and dark palettes separately.

```text
linear(c) = c / 12.92                         if c <= 0.04045
          = ((c + 0.055) / 1.055) ^ 2.4      otherwise
L = 0.2126 × linear(R) + 0.7152 × linear(G) + 0.0722 × linear(B)
ratio = (lighter L + 0.05) / (darker L + 0.05)
```

Use a ratio of at least 3 to 1 for essential outlines.
Place camera labels on a dark surface with white text.
Always pair a status color with words or a symbol.
Use the numeric layer count when a model has little visible detail.

## Platform layouts

| Platform | Logical size | Layout |
| --- | --- | --- |
| iPhone | 393 × 852 pt | Use five tabs at the root. Push the printer, file and history details onto the navigation stack. |
| iPhone Duo and Android foldable, open | 951 × 669 pt | Keep the tabs. Put a list on one side of the fold and its detail on the other side. See [foldables.md](../foldables.md). |
| iPad | 1194 × 834 pt | Keep the sidebar, printer list, and detail visible together. |
| Mac | 1360 × 860 pt | Use a window toolbar, a compact sidebar, and a selection in the middle column. |
| Apple Watch | 205 × 251 pt | Show one printer at a time. Keep the controls separate from the progress view. |
| Apple TV | 1920 × 1080 pt | Use the own text sizes and distances in `TVStyle.swift`. Keep a visible focus and a dark background. Put the facts of a print next to its camera, and open the camera on the full screen on selection. Do not use a screen of the phone. |
| Android | 412 × 915 dp | Use a Material 3 top bar, a navigation bar with a selection indicator, and rounded action buttons. |

Use native stacks, grids, lists, toolbars, and shapes in SwiftUI.
Map the same structure to Compose through Skip.
Give each phone action a minimum target of 44 pt on iPhone or 48 dp on Android.
Keep 8 units between adjacent controls where space permits.
Move long detail content into the scrolling area.
Keep the navigation and device safe areas clear.

## Motion

The object that prints is the one part with life.
All other motion answers an action of the user or a change of the printer.
The durations are in [tokens.json](tokens.json).

| Moment | Motion |
| --- | --- |
| First screen | A vase prints layer by layer, three times. The last vase stays. |
| Open a printer or an old print | The card grows into its screen on iPhone and iPad. |
| Print picture appears | The color rises to the real progress one time. Then only a new layer moves it. |
| A plate is selected | The model grows from its first layer one time. |
| Layers open | The model grows from its first layer one time. |
| Model or one layer | The view turns to the top and back. The slider has no animation. |
| Printer prints | A warm point moves along the last layer, the active spool turns, the light of the filament breathes. |
| Pause | The point stops with the other motion. The light stays. |
| New value | The digits roll. Their width stays the same. |
| Spool appears | The ring grows to the filament that is left. |
| Statistics open or the period changes | The bars grow from the base line one time. |
| Filament change | The spool turns, and the color goes along the tube to the nozzle. |
| Fan speed changes | The wheel turns at the new speed. |
| Dryer works | Warm air goes up and down in four columns. |
| Movement | The head on the drawing goes to the side of the arrow and comes back. |
| File arrives | It falls into the tray or the folder and comes to rest at a small angle. |
| Search or check for a new printer | A wave goes out from the network sign. It stops with the work. |
| A printer is added | The check mark springs to the drawing one time. |
| Press | The control becomes smaller and springs back. The iPhone gives a haptic tap for a command. |
| An action succeeds | The device gives the haptic signal for success after the server or the printer confirms it. A step of an axis and the Apple TV give none. |
| A printer needs the user | Its card moves to the first position. |
| Pause and stop | The controls float above the content on glass. Older systems show a material. |
| Reduce Motion | Each view shows its last state immediately. |

Use the confirmed layer count to calculate the fill.
For example, 142 of 310 layers gives 46 percent after rounding.
Do not advance the model on a timer.

## Prototype scope

Open [index.html](index.html) in a browser.
Select a platform to go to the corresponding frames.
Select **100%** for the logical size on a desktop.
Select **Fit** to compare frames in the available space.
Use the expand button above a frame to isolate the frame.
Select **Reset** to restore the sample state.

Each frame has a separate set of sample data.
The frames show different points in the same workflow.
The camera illustrations use local SVG shapes.
The demo does not send credentials, contact a server, or control a printer.
The [app icon](icon.svg) shows three layers with an opening in the top layer.
An iPhone and an iPad have seven more icons for holidays.
Each icon is the same mark, and a holiday changes the opening, the size of the layers or the thing on the top.
`scripts/render_alternate_icons.py` makes the documents of Icon Composer in `Apps/Layerbay/Icons`
and the pictures for the page in the settings.
Look at a new icon in all appearances of the Home Screen: default, dark, clear and tinted, each light and dark.
The clear and tinted appearances remove the colors, so the shape must be sufficient.
Do not add an icon that has only different colors:
it looks the same there, and each icon adds about 2.5 MB to the download.
