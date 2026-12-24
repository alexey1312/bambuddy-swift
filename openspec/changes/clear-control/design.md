## A command that waits

```
 light, speed, fan ... waits ──► pause or stop ──► replaces it
 skip waits ───────────────────► stop replaces it, pause waits (less than a second)
```

The app cancels only its own wait for the result. The server already has the old command.

## Start from the queue

The app does not lock the button of a print with too little filament.
The server knows about a new spool only when it checks again, and it refuses the start when the spool is still too small.
The question tells the person to change the spool first.

## Empty slot

The printer has a code for each problem: `07`, the unit, `2` and the slot, `00`, `0002 0001`.
The app knows only this family. Each other problem keeps the text of the server.

## Color of the progress

A bar needs a contrast of 3:1 to its surface, so only colors near the background change.
