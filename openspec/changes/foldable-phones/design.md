## Facts

Status on 2026-12-24, commit c507813.

| Fact | Source |
| --- | --- |
| A change from narrow to wide and back sets the scroll position from 200 to 0. | Test on the Mac |
| The open printer and its model stay after the change. | Test on the Mac |
| The wide layout opens the first printer, and the narrow layout then shows its page. | Test on the Mac |
| With a 210 pt sidebar, the open iPhone Duo has 657 pt for the section. The wide layout needs 760 pt. | Calculation from the skill `iphone-duo-layout` |
| On Android, the layout stays wide at 337 dp and stays narrow at 674 dp after a change of the window. | Emulator, `wm size` |
| On the iPhone Duo simulator, `reservedRegions` gives the fold for a flat and for a folded phone. | Simulator, iOS 27.3 |
| A new start at 337 dp gives the correct narrow layout. | Emulator |

The cause of the Android fault is in the tabs.
`MainView` gave `isWide` to each section, and a tab in Skip keeps the values of its first drawing.
Each section now measures its own size, and the layout follows the window in both directions.
This is the result on the emulator. The code of Skip agrees with it, but a separate test of Skip does not exist.

## Layouts

```
 closed           closed, on its side    open flat and book        tabletop
┌────────┬─┐     ┌───────┬──────┬─┐    ┌────────┬┬───────┬─┐    ┌──────────────┐
│ camera │ │     │camera │ 46%  │ │    │ list   ││camera │ │    │    camera    │
│ 46%    │b│     │       │ Pause│b│    │ or     ││ 46%   │b│    ╞═════ fold ═══╡
│ values │ │     │       │ Stop │ │    │ camera ││ Pause │ │    │ 46%  Pause   │
│Pause ■ │ │     └───────┴──────┴─┘    └────────┴┴───────┴─┘    │ values  Stop │
└────────┴─┘      b = bar of the system        fold             └──────────────┘
```

Flat and book have the same layout, so the hinge moves nothing there.
Tabletop is different from flat portrait: the camera goes above the fold, and the controls go below it.

## Decisions

**One root container on the iPhone.**
`MainView` changed between `TabView` and `NavigationSplitView`, and SwiftUI made all views again.
The iPhone now uses `TabView` in each size. The iPad and the Mac keep the sidebar.
Each section has one `NavigationStack` for all widths.
The page of a printer still moves from the stack to the side of the list, so SwiftUI makes it again.
`ScrollPlaces` gives the new page its old scroll position, and the panels are outside the page.

**One value for the window.**
`WindowShape` has the size and the fold, in the coordinates of the view that reads them.
On iOS 27.1 the fold comes from `reservedRegions(kind: .division, options: .includeInactive)`.
On Android it comes from `currentWindowAdaptiveInfo().windowPosture.hingeList`.
Other devices have no fold.
Alternative: `ArrangementView` of iOS 27.1.
It does the same division without our code,
but Android and iOS 18 need our code too, so there are then two rules.

**The camera gets a new view after a fold.**
The model of the camera is in the core and keeps the last image, so the place is never empty.
`AnyLayout` can keep the view itself, but Skip does not have it.

**The fold is not a state of the core.**
It is a property of the window, as the size is.
The core has only `isPreselected`: the layout selected this printer or print, not the person.
The actions `showPrinter(id)` and `showPrint(id)` of the change `foldable-android` set it. `openPrinter` and `openPrint` clear it.
The narrow layout does not show a page for a preselected item.

**A layout rule reads width and height.**
A window less than 480 pt high shows the camera and the controls next to each other.

## Motion

On Apple systems the new layout of a page comes in with the token `Motion.roll`.
With Reduce Motion, and on Android, it changes immediately.
The angle of the hinge moves nothing: the skill says to use it for effects, not for a layout.

## Ideas that are not in this change

| Idea | Reason |
| --- | --- |
| Close the phone to pause a print | A pocket can then stop a print. |
| Status on the outer display while the phone is open | Apple permits it only with an active camera session of the phone. On Android the documentation names only the Pixel Fold. |
| A special screen for the closed phone | The page of the printer fits there. The Live Activity does the work on a locked phone. |
| Two windows | One to four printers fit in one window. |
| Three columns | The second and the third column are then too narrow. |
| Displacement in the lists of queue, models and filament | Apple says that scrolling content does not move for the fold. |
