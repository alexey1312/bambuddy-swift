## Why

A queue stops for small reasons: an old print on the plate, a spool that is too short, a print that waits for a hand.
A person sees these reasons only one by one, on the page of each printer.

## What Changes

- The section "Queue" starts with the list "What to do now", grouped by printer.
- Each entry says what to do, why, and which prints wait for it.
- An entry that the app can finish has a button.

## Capabilities

### New Capabilities

- `queue-todo`: what the queue needs from a person.

### Modified Capabilities

None.

## Impact

- `BambuddyAPI`: the list of Bambuddy 1.4.1 and three commands of a printer.
- `BambuddyCore`: `QueueModel` reads the list together with the queue.
- `LayerbayUI`: the list on the iPhone, the iPad, the Mac and Android.
- The watch, the widgets and the Apple TV do not change.
