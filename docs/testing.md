# Checks

| Check | Command | What it needs |
| --- | --- | --- |
| Format, style, architecture, texts | `mise run lint` | Nothing |
| Specification | `mise run spec:validate` | Nothing |
| Core, API client, design tokens, screens | `mise run test` | A Mac; Linux runs all except the screens |
| No introspection in a Release build | `scripts/check_release.sh` | Nothing |
| Contract with a real server | See below | Bambuddy on this machine |
| Apple apps in simulators | `scripts/apple_smoke.sh phone pad tv watch` | The built apps |
| Android app on an emulator | `scripts/android_smoke.sh` | An emulator and the APK |

## Pictures of the screens

The test `ScreenTests` draws each screen on the Mac with the demo data.
It needs no simulator.

```sh
RENDER_SCREENS=/tmp/screens swift test --filter ScreenTests
RENDER_SCREENS=/tmp/screens RENDER_LANGUAGE=ru swift test --filter ScreenTests
```

The folder must exist.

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

The simulated printer has no camera, no file server and no real print.
A check with a real printer is still necessary.
