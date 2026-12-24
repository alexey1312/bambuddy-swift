## Decisions

- **One source for the statistics.** The app reads the short list of all runs and counts them.
  So the totals and the bars always agree, and a new period needs one request.
- **One color for the bars.** They show one value. A tap on a bar shows its number, because a phone has no pointer.
- **Success rate as on the server.** A print that a person stopped is not a failure.
- **Only the changed fields go to the server.** Bambuddy locks the weight of a spool when a client sends it,
  so an unchanged weight must not go with a new name.
- **The plug has a guard in the app.** The server switches the power off also during a print.
  The app does not offer this, and it asks before each switch-off. It warns while the nozzle is hot.
- **A plug works for an offline printer**, because a printer without power is offline.
