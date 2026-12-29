# Foldable phones

The app has one set of layouts for the iPhone Duo and for foldable Android phones.
`WindowShape` in `Sources/LayerbayUI/Parts/WindowShape.swift` holds the rules, and `FoldTests` checks them.

| Window | Layout |
|---|---|
| Closed phone, upright | One column. Controls float at the bottom on Apple systems |
| Closed phone on its side, or a height below 480 | The camera is next to the progress and the controls |
| Tablet on its side, one printer next to the list | Camera and controls on one side, values on the other side |
| Open phone, vertical fold | List on one side, printer on the other side |
| Open phone, vertical fold, one printer | Camera and controls on one side, values on the other side |
| Open phone, horizontal fold, flat | One column |
| Open phone, horizontal fold, partly closed | Camera above the fold, controls and values below it |

## Rules

- A flat phone and a phone in the book pose have the same layout.
  A person who moves the hinge sees no jump.
- A fold sends no command to a printer.
- An iPhone has the tabs in each size.
  Only an iPad and a Mac have the sidebar, because a change of the root view closes all pages.
- The layout can show a first item by itself: `showPrinter` and `showPrint`.
  The state then has `isPreselected`, and a narrow layout shows the list.
- Dialogs of a page are outside the page on Apple systems, in `PrinterDialogs`, `PrintDialogs` and `FileDialogs`.
  A fold makes the page again and would close them.
- Only a page that opens over its list sets the title.
  Next to a list, the title is the name of the section.
- The controls of a print float over the page.
  They go into the page when the text is large, or when a problem has its own buttons.
- `ScrollPlaces` keeps the scroll position on Apple systems.
  Skip has no such function, so a list on Android starts at its first line after a fold.

## Pictures

`scripts/duo_pictures.sh UDID` takes the pictures for the App Store on both displays of a booted simulator.
It moves the hinge with [hinge](https://github.com/artemnovichkov/hinge) and restores the pose at the end.

## Sources of the fold

- **iOS 27.1:** `GeometryProxy.reservedRegions(kind: .division, options: .includeInactive)`.
- **Android:** `currentWindowAdaptiveInfo().windowPosture` of Compose, through `FoldListener`.
- **Tests:** the environment value `drawnFold`.
