## Tour

The tour is the way of one print. A vase is on the stage all the time, and only its place, size and layers change:

```
 welcome → models → queue → printers → filament → history → outside → start
  the vase  in a bin  in line  prints    uses a      on a     on the    printer ─ server ─ app
                              layers    spool       shelf    lock screen
```

- The page is state of the core (`TourModel`), so the tour has tests without an interface.
- "Outside" is there only when the platform has messages: on the iPhone and the iPad.
- "Start" has the two ways into the app: the own server and the demo. The tour from the settings does not have it.
- A saved session or a saved address means that the person knows the app. Then the tour does not open by itself.
- With "Reduce Motion", the parts change their place without a movement, and the vase does not print.

## Rating

Apple permits only its own window for a rating (App Review Guideline 5.6.1). The app has no window of its own before it.

The app asks when all of these are true:

- it is a real server and not the demo,
- the app saw three finished prints, and one of them is new now,
- the first of them was three days ago or earlier,
- no printer has a pause or a failure,
- the last question was 120 days ago or earlier.
