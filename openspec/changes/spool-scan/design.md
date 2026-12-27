## Context

- A label of Bambuddy 1.4.1 has a QR code with an address: `<server>/inventory?spool=<number>`.
  The check of 2026-12-27 read it from a label of a local server.
- `PATCH /inventory/spools/{id}/link-tag` saves `tag_uid`. A tag of a different spool gives 409, and `move` takes it from there.
- A spool of Bambu Lab has a MIFARE Classic tag. Its content has a protection, but its number is open.
- Core NFC does not support MIFARE Classic, so an iPhone does not see such a tag.
- Android gives the number of each tag of the type A, also on a phone that cannot read the content of MIFARE Classic.

| Tag | iPhone | Android |
| --- | --- | --- |
| QR code of a label | Yes | Yes |
| NTAG sticker | Yes | Yes |
| Original tag of Bambu Lab | No | The number only |

## Decisions

**The app reads only the number of a tag.**
The number is sufficient to find a spool. The app does not try to open the protected content.

**The app compares the numbers itself.**
The printer reports a longer number for an original tag: 16 characters. The phone reads the first 8 of them.
The search of the server needs the complete number, so the app compares the start with the list of the spools.
No check with an original spool was possible. When the start is different, the tag is only unknown.

**A label of a different address is no error.**
A server has one address at home and a different one from outside, and the label has only one of them.
The app shows the spool and the address of the label, because two servers use the same numbers.

**The scanner of Android is one activity in Kotlin.**
Skip has no view for the camera, and a reader of NFC belongs to an activity.
The library ZXing has no part of Google and no network. The reader of Google needs its services on the phone.

**The slots use the model of the slots.**
The question about a moved spool and about a print that runs stays the same everywhere.

## Risks

- A person can hold two tags near the phone. The reader takes the first one.
- A server with Spoolman keeps its spools in a different program. The app shows the reason and links nothing.
