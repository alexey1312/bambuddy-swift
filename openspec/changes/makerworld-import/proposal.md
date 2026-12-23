## Why

Most people find a model on MakerWorld on the phone.
To print it with Bambuddy, they must now copy the link, open the web page of the server and paste the link there.
The server already has an import from MakerWorld.
The app can give it one place: the site in the app, with a native button that saves the model to Bambuddy.

This is a stage of its own.
It starts after `layerbay-v0-1` is complete, and version 0.1 does not depend on it.

## What Changes

- The section "MakerWorld" on iPhone, iPad, Mac and Android: the normal site in a web view.
  The catalog, the search and the sign-in are those of the site. This is the main path.
- A native button "Save to Bambuddy" that appears when the address of the page is a model.
- The other two paths: a share extension on iPhone, iPad and Mac with a share target on Android, and a field for a link.
- A model card: image, author, license, plates, filaments, printer compatibility and a mark for files that the library has.
- "Save to Bambuddy": the server downloads the 3MF file into its library.
- After the import: slice and add to the queue when the server has a slicer; else open the file in Bambu Studio on the Mac.
- Sign-in to Bambu Cloud through the server, with a code by email or from an authenticator app.
- Recent imports in the app and on Apple TV.
- The demo server simulates the import and its errors.

## Capabilities

### New Capabilities

- `makerworld-import`: from a MakerWorld link to a file in the library and a print in the queue.

### Modified Capabilities

- `interface-quality`: the rule "No tracking" now has the site in the web view.

`layerbay-v0-1` excludes the slicing of files; this change adds it for imported files only.

## Impact

- The app itself connects only to Bambuddy. The web view loads the site as a browser does. The server needs no change.
- Tested server: Bambuddy 1.4.1.
- New extension target for iPhone, iPad and Mac. It shares the keychain item of the app, so it needs a signing team.
- The user account or the API key needs the permissions `makerworld:view` and `makerworld:import`.

## Not included

- An own search or an own list of models from MakerWorld. The site in the web view has them.
  The server has none, and section 9 of the MakerWorld agreement forbids robots and page scraping.
- An import of more than one model with one action, and an import without an action of a person.
- Links to `makerworld.com.cn`: the server refuses them.
- Scripts in the site, a read of its page content or its cookies, and a download by the web view.
- The section and an import on Apple Watch and on Apple TV: these systems have no web view.
- An editor for slicing presets.
