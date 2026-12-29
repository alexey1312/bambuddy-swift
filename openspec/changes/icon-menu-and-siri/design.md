## Approaches

| Approach | Result |
| --- | --- |
| Items in `Info.plist` | They are there before the first start, but they cannot have the name of a print. A person without a server sees them too |
| Items from the app | The app sets them after each read of the printers and removes them after a sign-out. **Selected** |

| Approach | Result |
| --- | --- |
| One `NSUserActivity` for each screen | It has one item only. A list of printers has several |
| An entity on each view | It works for a list and for a page. **Selected** |

## Decisions

- `AppPlace` in the core is the list of the places: `queue`, `scan`, `sendFile` and `model(id)`.
  `AppAction.openPlace` waits for a connection in the same way as a link to a printer.
- `IconMenu` in the core selects the items from the printers. The app only draws them.
- The choice of a file is state of `UploadModel` now, because the menu opens it.
- A place does not interrupt work: a transfer continues, and an open sheet stays.
  An open scanner closes, except when the person selects the scanner.
- `LayerbayUI` names the item of a view with `ScreenItem`.
  The app changes it to an entity, because the entities are in the app.
- The card of the answer is the view of the activity on the Lock Screen.
- The controls of a printer do not float when a problem has its own buttons.
  They are then a part of the page, below the problem.
