# Layerbay

Layerbay is a native client for a self-hosted [Bambuddy](https://github.com/maziggy/bambuddy) server.
It shows your Bambu Lab printers on the phone, the tablet, the Mac, the TV and the watch.

Layerbay is an independent app.
It has no connection to the Bambuddy project or to Bambu Lab.

**Status: 0.1, before the first release.**
The app was not yet used with a real printer.

## What it does

- **Printers:** the camera, the progress, the temperatures, the filament and the problems of each printer.
- **Control:** pause, resume, stop, light, speed and temperatures.
- **Queue:** the order, the start and the removal of jobs.
- **Archive:** search, favorites and "print again".
- **MakerWorld:** the site in the app, with a button that saves a model to your server. See below.
- **Filament:** all spools, with a mark for a low spool.
- **Demo:** three simulated printers. It needs no server.

The interface is in English and Russian.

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
One section is different: "MakerWorld" shows the site makerworld.com in a web view.

- The site loads only after you open this section.
- The site has its own cookies and its own analytics. The settings of the app can remove its data.
- The app reads only the address of the page. It runs no script in the page and reads no content and no cookies.
- Your server downloads the model, not the app.
- MakerWorld gives files only with a sign-in to Bambu Cloud.
  The app sends your password to your server one time and does not save it.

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

For Android, see [docs/android.md](docs/android.md).
For all checks, see [docs/testing.md](docs/testing.md).

## How it is made

The logic is in a core without a user interface.
The structure follows [Reflex](https://shopify.engineering/reflex) from Shopify:
one model for each screen, one place that changes the state, and tests without a simulator.

```
 Bambuddy server ◄── BambuddyAPI ◄── BambuddyCore ◄─┬─ LayerbayUI     iPhone, iPad, Mac, Android
                     BambuddyDemo ──────┘           ├─ LayerbayTV     Apple TV
                                                    └─ LayerbayWatch  Apple Watch
```

- [Specification](openspec/changes/layerbay-v0-1)
- [Specification of the MakerWorld import](openspec/changes/makerworld-import)
- [Design](docs/design/DESIGN.md)

## Licence

[Apache-2.0](LICENSE).
Bambuddy itself has the licence AGPL-3.0.
Layerbay uses only its API and holds none of its code.
