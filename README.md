![Layerbay: your 3D printers in a native app. Open source, for a Bambuddy server.](docs/images/cover.png)

# Layerbay: a native client for Bambuddy

Layerbay is a native client for a self-hosted [Bambuddy](https://github.com/maziggy/bambuddy) server.
It shows your Bambu Lab printers on the phone, the tablet, the Mac, the TV and the watch.

Layerbay is an independent app.
It has no connection to the Bambuddy project or to Bambu Lab.

**Status: 0.10, before the first public release.**
The iPhone app works with the server of its author.

<p>
  <img src="docs/images/printers.png" width="200" alt="The list of the printers with their cameras">
  <img src="docs/images/printer.png" width="200" alt="One printer with its progress and its temperatures">
  <img src="docs/images/statistics.png" width="200" alt="The print time and the filament of a month">
  <img src="docs/images/filament.png" width="200" alt="The spools and the filament that ends soon">
</p>

## What it does

- **Printers:** the camera, the progress, the temperatures, the filament and the problems of each printer.
- **Control:** pause, resume, stop, light, speed, temperatures and fans.
  You load, unload and dry filament, now or at a later time, skip one object of a print and move the axes.
- **Queue:** the order, the start and the removal of jobs.
- **Virtual printer:** a tray with the files from your slicer. You accept or discard a file that waits.
- **Models:** the folders and files of your server, with search, slice and "add to the queue".
  The same section has the site of MakerWorld, with a button that saves a model to your server. See below.
- **Care of a printer:** the maintenance tasks with their counters, and the switch of a smart plug.
  The app does not switch the power off during a print.
- **AI watches:** the result of the failure detection of your server, with an alarm and a pause button.
  The app never stops a print by itself.
- **Search:** "blue PETG under 2 hours" finds the prints, in English, Russian and Kazakh.
- **History:** old prints with favorites, "print again" and the timelapse.
- **Statistics:** the print time, the filament, the cost and the results of a week, a month or a year.
- **Filament:** all spools, with a mark for a low spool. You add, correct and archive a spool.
  The app shows which filament ends within 30 days, and it has the shopping list of the server.
- **Outside the app:** widgets for the Home Screen, the Lock Screen and the Mac.
  On the iPhone, a Live Activity shows each active print, and a message tells you about its end.
  In the quiet hours, a message has no sound.
- **Siri and Shortcuts:** the progress, a pause, a continue, the light, a model for the queue, the filament that is left, and old prints.
  The Control Center of the iPhone has a switch for the light and a button for a pause.
- **Demo:** three simulated printers. It needs no server.
- **Tour:** the first start shows the way of one print through the app.
  The settings open the tour again.

The interface is in English, Russian and Kazakh.
It follows the system, or you select the language in the settings.

## Platforms

| Platform | Oldest version | Interface |
| --- | --- | --- |
| iPhone, iPad | iOS 18 | Full |
| Mac | macOS 15 | Full |
| Android | Android 9 | Full, through Skip. The demo runs on an emulator with Android 14; no test on a phone yet |
| Apple TV | tvOS 18 | Wall of cameras, printer details and the last saved models |
| Apple Watch | watchOS 11 | Printers, pause, resume, stop and light |

## MakerWorld and your data

The app has no analytics, and it sends its requests only to your Bambuddy server.
One page is different: "MakerWorld" in the section "Models" shows the site makerworld.com in a web view.

- The site loads only after you open this page.
- The site has its own cookies and its own analytics. The settings of the app can remove its data.
- The app reads only the address of the page. It runs no script in the page and reads no content and no cookies.
- Your server downloads the model, not the app.
- MakerWorld gives files only with a sign-in to Bambu Cloud.
  The app sends your password to your server one time and does not save it.

The widgets ask only your Bambuddy server.
A message about a print has two ways, and both are off until you switch them on:

- Without the push service, the phone decides when the app looks for a finished print. A message can be late.
  Android always uses this way. It also looks one minute after the expected end of a print.
- With the switch "Without a delay", your server sends the names of prints and printers
  through the [push service](push/) of Layerbay and through Apple.
  The service stores no names and has no logs.
  Bambuddy sends the progress at 25, 50 and 75 percent. The [helper](helper/) next to your server adds steps of 5 percent.

MakerWorld belongs to Bambu Lab.
The site has no official interface for other apps, so a change of the site can stop this function.

## Build

```sh
git clone https://github.com/alexey1312/bambuddy-swift.git
cd bambuddy-swift
./bin/mise trust && ./bin/mise install
./bin/mise run test        # the core and the screens
./bin/mise run build:mac   # the Mac app
./bin/mise run project     # the Xcode project in Apps/
```

For Android, take the APK from the [releases](https://github.com/alexey1312/bambuddy-swift/releases).
To build it yourself, see [docs/android.md](docs/android.md).
For the layouts of foldable phones, see [docs/foldables.md](docs/foldables.md).
For all checks, see [docs/testing.md](docs/testing.md).

## How it is made

The logic is in a core without a user interface.
The structure follows [Reflex](https://shopify.engineering/reflex) from Shopify:
one model for each screen, one place that changes the state, and tests without a simulator.

```
 Bambuddy server ◄── BambuddyAPI ◄── BambuddyCore ◄─┬─ LayerbayUI     iPhone, iPad, Mac, Android
                     BambuddyDemo ──────┘           ├─ LayerbayTV     Apple TV
                                                    ├─ LayerbayWatch  Apple Watch
                                                    └─ LayerbayWidget widgets, Live Activity
```

- [Specification](openspec/changes/layerbay-v0-1)
- [Specification of the MakerWorld import](openspec/changes/makerworld-import)
- [Specification of the library and the virtual printer](openspec/changes/models-and-virtual-printer)
- [Specification of the printer control](openspec/changes/printer-control)
- [Specification of the widgets and the messages](openspec/changes/outside-the-app)
- [Specification of the messages without a delay](openspec/changes/instant-messages)
- [Specification of the messages on Android](openspec/changes/android-messages)
- [Specification of the statistics, the spools and the care](openspec/changes/records-and-care)
- [Design](docs/design/DESIGN.md)

## Help

See [CONTRIBUTING.md](CONTRIBUTING.md), [SECURITY.md](SECURITY.md) and the [privacy policy](PRIVACY.md).

## Licence

[Apache-2.0](LICENSE).
Bambuddy itself has the licence AGPL-3.0.
Layerbay uses only its API and holds none of its code.
