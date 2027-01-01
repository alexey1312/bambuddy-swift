![Layerbay: your 3D printers in a native app. Open source, for a Bambuddy server.](docs/images/cover.png)

# Layerbay

A native app for your self-hosted [Bambuddy](https://github.com/maziggy/bambuddy) server.
See and control your Bambu Lab printers on the iPhone, iPad, Mac, Android, Apple TV and Apple Watch.

<p>
  <img src="docs/images/printers.png" width="200" alt="The list of the printers with their cameras">
  <img src="docs/images/printer.png" width="200" alt="One printer with its progress and its temperatures">
  <img src="docs/images/statistics.png" width="200" alt="The print time and the filament of a month">
  <img src="docs/images/filament.png" width="200" alt="The spools and the filament that ends soon">
</p>

## What it does

- **Printers:** camera, progress, temperatures, filament and problems. Pause, stop, light, speed and heat.
- **Queue and models:** your files, slicing, the virtual printer, and models from MakerWorld.
  A print starts with its plate, filament, copies and time. A list shows what the queue needs from you.
- **Projects:** the prints of one thing, its progress, and the parts that you must get.
  Templates, files of the library, export and import are in the same place.
- **Filament:** all spools, the slot of each spool, what ends soon, and the shopping list.
  Scan the QR code or the NFC tag of a spool.
- **History and statistics:** search with words, such as "blue PETG under 2 hours".
- **Several servers:** change between them with one tap.
- **Outside the app:** messages about prints with a picture of the camera and buttons, and widgets.
  On Apple devices also Live Activities, Siri and the menu bar of the Mac.
  On the iPhone and iPad, select one of eight app icons.
  On the iPhone and iPad, a long press on the icon opens the current print, the scanner, the queue or a file.
  The search of the iPhone and iPad finds your printers and sliced models.
- **Tailscale inside:** reach your server while the VPN is off (iPhone, iPad, Mac and Android). Headscale works too.
- **Demo:** three simulated printers, without a server.

The interface is in English, Russian and Kazakh.

## Get the app

| Platform | Needs | How |
| --- | --- | --- |
| Android | Android 9 | APK from the [releases](https://github.com/alexey1312/bambuddy-swift/releases) |
| iPhone, iPad, Apple Watch | iOS 18, watchOS 11 | Build it. The App Store comes later |
| Mac, Apple TV | macOS 15, tvOS 18 | Build it |

This is an early version. The Android app has no test on a real phone yet.

## Your data

The app has no analytics and talks to your own server.
Only the page of MakerWorld, the messages without a delay and the sign-in to Tailscale use other services,
and only after you turn to them.
See [your data](docs/data.md) and the [privacy policy](PRIVACY.md).

## Build

```sh
git clone https://github.com/alexey1312/bambuddy-swift.git
cd bambuddy-swift
./bin/mise trust && ./bin/mise install
./bin/mise run test        # the core and the screens
./bin/mise run build:mac   # the Mac app
./bin/mise run project     # the Xcode project in Apps/
```

More: [Android](docs/android.md), [architecture](docs/architecture.md), [tests](docs/testing.md), [build cache](docs/build-cache.md),
[contributing](CONTRIBUTING.md), [security](SECURITY.md).

## Licence

[Apache-2.0](LICENSE).
Layerbay is independent: it has no connection to the Bambuddy project or to Bambu Lab.
It uses only the API of Bambuddy and holds none of its code.
