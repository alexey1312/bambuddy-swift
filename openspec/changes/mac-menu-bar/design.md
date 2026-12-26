## Context

SwiftUI has `MenuBarExtra` with a panel in the style of a window.
The Mac app keeps the data of the printers live, also without the focus.

## Decisions

**The item is off until a person switches it on.**
Apple recommends that the person decides about the space in the menu bar.

**The number is the progress of the print that ends first.**
One number is short. The panel shows all prints.

**A problem changes the shape of the icon and not its color.**
The menu bar has one color, and a shape is also clear without color.

**The panel has no "Stop".**
A stopped print cannot continue, so it needs the window with its question.

**A paused print with a problem has "Open" and not "Resume".**
For example, a printer without filament needs a spool first.

**With the item, the app continues without its window.**
Without the item, the end of the window still ends the app, as before.
While a print runs, the app asks the system for no pause, so the number stays correct.
The Mac can still sleep.
