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

**Goals:** a model gets from its page in the app to the library with two taps; each failure has a next step.

**Non-Goals:** see "Not included" in the proposal.

## Decisions

### M1. The code of the app connects only to Bambuddy
The code of Layerbay sends no request to `makerworld.com` and reads no page of it.
The web view of M9 loads the site for the person, as a browser does.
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

### M9. The site in a web view is the main path

```text
 section "MakerWorld"
 ┌──────────────────────────┐   address only    ┌─────────────┐
 │ web view: makerworld.com │ ────────────────► │ BrowseModel │
 │ catalog, search, sign-in │                   └──────┬──────┘
 └──────────────────────────┘                          │ /models/{id}
 ┌──────────────────────────┐                          ▼
 │  Save to Bambuddy        │ ──► ImportModel ──► resolve ──► card ──► import
 └──────────────────────────┘                (Bambuddy downloads the file)
```

The view gives one value to the core: the address of the main page, at each change.
`BrowseModel` uses the link parser of M3 to find the model id and the profile in `#profileId-…`.
A page with a model id shows the native button. A different page hides it.
The button opens the card of `ImportModel` with the profile already selected.

The boundary:

- The app puts no script and no script interface in the page.
- The app does not read the page content or the cookies.
- The web view downloads no file. It cancels each download.
- The button and the parser accept only `https` pages of `makerworld.com`.
- A main page on a different host opens in the browser of the system,
  except the sign-in pages of Bambu Lab, which the site needs.
- The settings can remove the data of the site. This deletes the cookies and does not read them.

### M10. Own small web view on each system

Apple: `WKWebView` in a representable view, with an observation of `url`.
Android: `android.webkit.WebView` in a small Skip module with `doUpdateVisitedHistory`.

- Alternative: SkipWeb 0.13.0. Its source shows support for Fuse:
  the module has `bridging: true` and a dependency on `skip-fuse-ui` for the bridge.
  Three facts of its Android part are against it:
  - `WebViewState.url` changes at the start, the end and an error of a page load.
    `doUpdateVisitedHistory` does not update it, so a change through the History API can stay invisible.
  - It always adds the JavaScript interface `skipWebAndroidMessageHandler` to the page. This breaks the boundary of M9.
  - It turns off Safe Browsing and permits access to files. This is not correct for a site of a different owner.
- If the own Android view fails in task 0.2, Android keeps the share target and the link field.

### M11. The sign-in on the site is optional

A person needs no sign-in on the site to look at models or to import them.
The server has its own sign-in to Bambu Cloud (M7), and the two do not know each other.
Google can refuse its sign-in in a web view. The section then offers "Open in the browser".

## What is verified for the web view

| Question | Result |
| --- | --- |
| macOS: does `WKWebView.url` change with the History API? | Yes. A test page with `pushState` and a change of the hash gave each address without a new load (2026-12-24) |
| iOS: the same | Not tested. It is the same WebKit API; task 0.1 |
| Android: `doUpdateVisitedHistory` for the History API | Not tested; task 0.2 |
| SkipWeb in Fuse | Source read, not started. See M10 for the decision |
| Navigation between models on the real site | macOS: yes. The test `realSite` opens a model, changes the address with `pushState` and gets each address (2026-12-24). Other systems: not tested; task 0.3 |
| Sign-in with Google in the web view | Not tested; task 0.4 |

## Risks / Trade-offs

- [The site has its own analytics and cookies] → the site loads only after the person opens the section, and the README says so.
- [The site changes its addresses] → the button does not appear; the share and the link field use the same parser and then also need an update.

- [MakerWorld changes its answers] → lenient card, and the link always opens in the browser.
- [Bambu shows a CAPTCHA to the server] → the app explains it and does not repeat the request.
- [The extension needs a shared keychain group] → it works only in a signed build; an unsigned build has the link field.
- [A slicer on the server is rare] → the flow is complete at "Saved to Bambuddy".

## Open Questions

- None of the answers of `import` comes from a real server yet: the test server has no sign-in to Bambu Cloud.

The field names of the card come from an answer of `resolve` of a real Bambuddy 1.4.1 (2026-12-24).
The answer has data of other people, so the repository holds only an example with the same names:
`Tests/BambuddyAPITests/MakerWorldTests.swift`.
The type of `design.license` was not visible in that answer. The card shows it only when it is a text.
