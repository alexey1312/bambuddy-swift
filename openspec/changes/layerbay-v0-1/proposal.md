## Why

Bambuddy is a self-hosted server for Bambu Lab printers.
Its web page is made for a desktop browser.
A person near the printer, on the sofa or away from home needs a faster answer to three questions:
is the print good, when does it end, and what must I do now?

The clients that exist cover one or two platforms.
This change makes one open-source client with one tested core
for iPhone, iPad, Mac, Apple TV, Apple Watch and Android.

## What Changes

- A Swift package with a core that has no UI: API client, live data, screen models, navigation.
- A demo server in the app, so a person can try each screen without a server or a printer.
- A `reflex` command-line tool that reads and operates the same screen models.
- One SwiftUI interface for iPhone, iPad, Mac and Android (through Skip Fuse).
- A different interface for Apple TV (camera wall) and for Apple Watch (glance and quick controls).
- Behavior tests, contract tests against a real Bambuddy server, and CI builds for each platform.

## Capabilities

### New Capabilities

- `server-connection`: connect to a server, sign in, keep the session, sign out.
- `live-printers`: the list of printers and its live updates.
- `printer-control`: one printer in detail, its camera and its controls.
- `print-queue`: read, start, reorder and remove queue items.
- `print-archive`: search old prints, mark favorites, print again.
- `filament-inventory`: spools and low stock.
- `demo-mode`: a built-in server simulation.
- `reflex-core`: the rules of the core and its introspection.
- `platform-apps`: what each platform shows.
- `interface-quality`: languages, accessibility and design system.

### Modified Capabilities

None. This is the first change.

## Impact

- New repository `alexey1312/bambuddy-swift`. No other repository changes.
- Tested server: Bambuddy 1.4.1. The oldest server that the client expects is 1.4.0.
- The server needs no change.

## Not included in this version

- Push notifications, Live Activities, widgets and complications.
- Upload and slicing of files, the file library, projects, maintenance, smart plugs, statistics charts.
- Import from MakerWorld. It is the next stage: the change `makerworld-import`.
- Movement of the axes, filament load and unload, AMS drying, firmware update.
- Change of spools and server settings.
- Single sign-on (OIDC, LDAP pages). An API key is the alternative for these servers.
- Two-factor codes by email. The app accepts an authenticator code and a backup code.
- A filter for favorites in the archive: the server has no such filter.
- Start of a print without the filament check of the server.
- Spools in Spoolman. The app shows only the inventory of Bambuddy.
- Wear OS and Android TV. Skip has no interface library for them.
- Publication in a store.
