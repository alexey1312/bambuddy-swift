## 1. Android follows the window

- [x] 1.1 Find why the layout stays the same after a change of the window, and correct it.
      Check: on an emulator, `wm size 884x2208` and `wm size reset` change the layout in both directions
- [x] 1.2 Add this change of the window to `scripts/android_smoke.sh`. Check: a picture of each size

## 2. The iPhone keeps its place

- [x] 2.1 Use `showPrinter`, `showPrint` and `isPreselected` of the change `foldable-android`.
      Check: behavior test and introspection node
- [x] 2.2 Use one root container on the iPhone.
      Check: `FoldTests` folds a window with a scrolled page and with an open panel

## 3. Layouts

- [x] 3.1 Add the value `Fold` with its iOS source. Check: drawing test with a set fold
- [x] 3.2 Show the list and the printer on the sides of the fold, and the page for one printer.
      Check: drawings at 951 × 669, flat and folded
- [x] 3.3 Tabletop: camera above, controls below. Check: drawing at 669 × 951
- [x] 3.4 Low window for the printer and for the tour. Check: drawings at 678 × 466
- [x] 3.5 Move "Save to Bambuddy" and the buttons of the tour off the fold. Check: drawings with a fold

## 4. Android fold

- [x] 4.1 Add the Kotlin source of `Fold`. Check: emulator with posture 2, in portrait and in landscape
- [x] 4.2 Use the layouts of part 3. Check: pictures of book and tabletop

## 5. Release

- [x] 5.1 Fold with the page of MakerWorld open. Check: `LOAD_SITE=1 swift test --filter foldKeepsTheWebPage`
- [x] 5.2 Run all poses on the iPhone Duo simulator, iOS 27.3. Check: a picture of each pose,
      a fold with a scrolled page and a fold with an open panel
- [x] 5.3 Make App Store pictures for both displays. Apple requires them from April 2027.
      Check: `scripts/duo_pictures.sh`
