## Context

The facts below come from the source of Bambuddy 1.4.1 (`v.1.4.1`).
That code has the AGPL-3.0 license: this project uses the API and copies no code.

| Request | Use | Facts |
| --- | --- | --- |
| `GET /makerworld/status` | Can the server download? | `has_cloud_token`, `can_download`, `sign_in_expired` |
| `POST /makerworld/resolve` | Card | Body `url`. Works without Bambu Cloud. `design` and `instances` come from MakerWorld without a change |
| `POST /makerworld/import` | Save | Body `model_id`, `profile_id`, `folder_id`. A repeated import answers `was_existing: true` |
| `POST /makerworld/library-status` | Marks | 200 model ids at most |
| `GET /makerworld/recent-imports` | Recent list | `limit` from 1 to 50 |
| `GET /makerworld/thumbnail?url=` | Images | Proxy for the MakerWorld image hosts. No sign-in |
| `POST /cloud/login`, `POST /cloud/verify` | Bambu Cloud | `verification_type` is `email` or `totp`; `reason: captcha` when Bambu refuses the network |
| `POST /library/files/{id}/slice` | Slice | Answers 202 with a job; `GET /slice-jobs/{id}` gives the result. Needs a printer, process and filament preset |
| `POST /library/files/add-to-queue` | Queue | Sliced files only (`.gcode`, `.gcode.3mf`) |
| `POST /library/files/{id}/slicer-token` | Bambu Studio | A download link with a short life |

`POST /library/files/{id}/print` always answers 410 in this version.
The app does not use it.

## Goals / Non-Goals

**Goals:** a model gets from the share sheet to the library with two taps; each failure has a next step.

**Non-Goals:** see "Not included" in the proposal.

## Decisions

### M1. The app connects only to Bambuddy
Layerbay sends no request to `makerworld.com` and reads no page of it.
"Open on MakerWorld" gives the link to the browser of the system.
One action of a person makes one import. There is no automatic repetition of an import.

### M2. One model in the core
`ImportModel` in `BambuddyCore` holds the complete flow.
The app, the extension and `reflex` use the same model.

| State | Actions |
| --- | --- |
| link, step (`link`, `card`, `saved`), card, selected plate, cloud status, busy, error, slice job | `setLink`, `resolve`, `selectPlate`, `save`, `slice`, `addToQueue`, `openInBrowser`, `signIn`, `close` |

### M3. The model checks the link before the request
The link must have the host `makerworld.com` or a subdomain, and `https` or no scheme.
The text from a share sheet can contain more words: the model takes the first link with this host.
`makerworld.com.cn` gets its own message.

### M4. Lenient card
MakerWorld has no official API, so `design` and `instances` can change at any time.
The card needs only the model id. Each other field is optional.
A field that is absent or has a different type disappears from the card and is not an error.
The app always shows the license when the answer has one, and says that the license is unknown when it has none.

### M5. The extension shows the card itself
An iPhone share extension has no supported way to open its app.
Therefore the extension runs `ImportModel` and shows the same card.
It reads the session from a shared keychain group.
Without a session it asks the user to open Layerbay first.
The extension stops at "Saved". Slicing continues in the app, because an extension can end at any time.

On Android the app receives `ACTION_SEND` with `text/plain` and opens the card.

### M6. The server decides about slicing
`use_slicer_api` in the settings of the server is off by default.
When it is on, the app offers "Slice" with the presets that the server has.
When it is off, the Mac offers "Open in Bambu Studio", and the other platforms say that the file waits in the library.
A file that is already sliced goes directly to "Add to the queue".

### M7. Bambu Cloud password
The app sends the password one time to the Bambuddy server and does not save it.
The app shows the warning about an address without encryption before the user enters the password.
The server keeps the token, for about 90 days. The app reads only its status.

### M8. Errors

| Answer | Meaning | Next step |
| --- | --- | --- |
| 400 | Not a model link | Correct the link |
| 401 with `sign_in_expired` | The Bambu Cloud sign-in ended | Sign in to Bambu Cloud |
| 403 | Paid, private or region-locked, or no permission | Show the reason of the server |
| 404 | The model does not exist | — |
| 502 | CAPTCHA, limit or no connection to MakerWorld | Try again later |

Each error has "Open on MakerWorld".
A 401 of these requests SHALL NOT end the session with Bambuddy when the session is still valid:
the client asks `GET /makerworld/status` to find which sign-in ended.

## Risks / Trade-offs

- [MakerWorld changes its answers] → lenient card, and the link always opens in the browser.
- [Bambu shows a CAPTCHA to the server] → the app explains it and does not repeat the request.
- [The extension needs a shared keychain group] → it works only in a signed build; an unsigned build has the link field.
- [A slicer on the server is rare] → the flow is complete at "Saved to Bambuddy".

## Open Questions

- The exact field names for license, filaments and compatibility need recorded answers from a real server.
  Task 1.1 records them before the card is made.
