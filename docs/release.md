# TestFlight

`scripts/release_testflight.sh` makes a build of the iPhone and iPad app and sends it to App Store Connect.
The watch app and the share extension are in the same build.

## Before the first build

1. Make an App Store Connect key with the role Admin.
   A key with a lower role cannot use the certificates in the cloud of Apple.
2. Make the app record in App Store Connect with the identifier `dev.proteinunit.layerbay`.
   The key cannot make this record.
3. Set these variables in your shell or in `mise.local.toml`. Git ignores that file.

| Variable | Value |
| --- | --- |
| `APPLE_TEAM_ID` | The identifier of the Apple team |
| `ASC_KEY_ID` | The identifier of the key |
| `ASC_ISSUER_ID` | The issuer of the key |
| `ASC_PRIVATE_KEY_PATH` | The path of the `.p8` file |

## Each build

```sh
mise run release:testflight
```

The command does these steps. You can also run one step, for example `scripts/release_testflight.sh verify`.

1. `archive` builds the current commit. The build number is the number of commits.
   Set `BUILD_NUMBER` for a different number.
   The compiler makes small code (`-Osize`).
2. `export` signs a local copy.
3. `verify` checks the signatures, the identifiers and the shared keychain group.
   It also makes sure that the build has no introspection server.
4. `upload` sends the same archive to App Store Connect.

`PLATFORM=mac` makes the Mac app in place of the iPhone app, for example `PLATFORM=mac scripts/release_testflight.sh all`.
`PLATFORM=tv` makes the Apple TV app. All platforms are in the same app record.

The number of a build must be higher than the number of the build before it.

## The site

The site <https://alexey1312.github.io/bambuddy-swift/> has the version of the app,
and CI fails when the two versions are different.
The skill [layerbay-site](../.claude/skills/layerbay-site/SKILL.md) has the details.

1. In the pull request with the new version, change `version` in `site/site.json`.
   Do not describe a new function yet.
2. After Apple publishes the version, or after the release of the APK, describe its new functions on the page.
   Remove their words from `notReleased`.
3. After the first publication in the App Store, put the address of the app in `appStore`.
   The buttons of the App Store then appear.
