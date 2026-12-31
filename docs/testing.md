# Checks

| Check | Command | What it needs |
| --- | --- | --- |
| Format, style, architecture, texts | `mise run lint` | Nothing |
| Specification | `mise run spec:validate` | Nothing |
| Site: version, links, files | `mise run site:check` | Nothing |
| Core, API client, design tokens, screens | `mise run test` | A Mac; Linux runs all except the screens |
| No introspection in a Release build | `scripts/check_release.sh` | Nothing |
| Contract with a real server | See below | Bambuddy on this machine |
| Apple apps in simulators | `scripts/apple_smoke.sh phone pad tv watch` | The built apps |
| Focus of the Apple TV with the remote | `scripts/tv_remote.sh` | Xcode project; it makes its own simulator |
| Accessibility audit of Apple, long names in menus | `scripts/apple_audit.sh` | Xcode project; it makes its own simulator |
| Pictures of the App Store | `scripts/store_pictures.sh` | The built iPhone app |
| Pictures of the App Store, iPhone Duo | `scripts/duo_pictures.sh UDID` | The built iPhone app, a booted simulator, `hinge` |
| Android app on an emulator | `scripts/android_smoke.sh` | An emulator and the APK |

## Where CI runs

While the repository is private, all jobs run in new virtual machines on the Mac mini of the owner.
When the repository is public, they run on the machines of GitHub. `runs-on` in each workflow selects the place.

| Workflow | Start | Place while the repository is private |
| --- | --- | --- |
| `ci.yml`: style, core | Each push and pull request | Linux virtual machine |
| `pages.yml`: publishes the site | A change of the site on `main` | GitHub only |
| `apple.yml`: all Apple apps and pictures | `gh workflow run apple.yml` | macOS virtual machine |
| `android.yml`: APK and emulator | On demand | The APK only: a macOS guest cannot start an emulator |

## Pictures of the screens

The test `ScreenTests` draws each screen on the Mac with the demo data.
It needs no simulator.

```sh
RENDER_SCREENS=/tmp/screens swift test --filter ScreenTests
RENDER_SCREENS=/tmp/screens RENDER_LANGUAGE=ru swift test --filter ScreenTests
```

The folder must exist.

## The real site of MakerWorld

This test opens makerworld.com in the web view on the Mac and checks the addresses that the app receives.
It needs a network, so CI does not run it.

```sh
LOAD_SITE=1 swift test --filter realSite
```

## Operate the app without a screen

A Debug build of an app starts the introspection server when `REFLEX_PORT` is set.
The `reflex` tool then shows the screen and does actions.

```sh
REFLEX_PORT=9191 swift run reflex ls
REFLEX_PORT=9191 swift run reflex do startDemo
```

`mise run app:serve` starts the core without an app.

## Contract test

The contract test runs the client of the app against a real Bambuddy server.
Use a new and empty server on your machine, because the test changes its data.
The test refuses an address that is not on this machine.

1. Start Bambuddy 1.4.1 on `127.0.0.1:8017`.
2. Start the simulated printer: `python3 scripts/fake_printer.py 00M00A000000001`.
3. Add the data: `python3 scripts/contract_seed.py http://127.0.0.1:8017`.
4. Run `CONTRACT_SERVER=http://127.0.0.1:8017 swift test --filter ContractTests`.
5. Turn on the sign-in: `python3 scripts/contract_seed.py http://127.0.0.1:8017 --with-sign-in`.
6. Run the test again with the variables that step 5 prints.

The simulated printer accepts only the access code `12345678`.
The test adds more printers to the server, so remove the data after it.
The simulated printer has no camera, no file server and no real print.
A check with a real printer is still necessary.
