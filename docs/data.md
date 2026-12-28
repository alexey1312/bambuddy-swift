# MakerWorld, messages and your data

The app has no analytics, and it sends its requests only to your Bambuddy server.
One page is different: "MakerWorld" in the section "Models" shows the site makerworld.com in a web view.

- The site loads only after you open this page.
- The site has its own cookies and its own analytics. The settings of the app can remove its data.
- The app reads only the address of the page. It runs no script in the page and reads no content and no cookies.
- Your server downloads the model, not the app.
- MakerWorld gives files only with a sign-in to Bambu Cloud.
  The app sends your password to your server one time and does not save it.

Your server searches for a new printer, not the app.
The access code of a printer goes only to your server, and the app does not save it.
An account next to an API key is only for adding a printer. All other requests use the key.

The widgets ask only your Bambuddy server.
The search of the iPhone and iPad has the names of your printers and sliced models. This list stays on the device.
A different server or a sign-out deletes the old names. The demo adds no names.
A message about a print has two ways, and both are off until you switch them on:

- Without the push service, the phone decides when the app looks for a finished print. A message can be late.
  Android always uses this way. It also looks one minute after the expected end of a print.
- With the switch "Without a delay", your server sends the names of prints and printers
  through the [push service](../push/) of Layerbay and through Apple.
  The service stores no names and has no logs.
  Bambuddy sends the progress at 25, 50 and 75 percent. The [helper](../helper/) next to your server adds steps of 5 percent.

MakerWorld belongs to Bambu Lab.
The site has no official interface for other apps, so a change of the site can stop this function.

See also the [privacy policy](../PRIVACY.md).
