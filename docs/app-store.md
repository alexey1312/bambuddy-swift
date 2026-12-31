# App Store

The folder [store/](../store) has the texts of the App Store page. App Store Connect does not support Kazakh.
Nothing goes to App Store Connect without a command from the owner.

```sh
asc metadata validate --dir store           # the limits of Apple, no network
gh workflow run apple.yml -f devices=store  # the pictures, in English, Russian and Kazakh
gh workflow run apple.yml -f devices=audit  # the accessibility audit
```

## Before the first release

- Make the repository public. The links to the policy and to the support page need this.
- Decide about the name "Bambuddy" in the subtitle. It is the name of a different project.
  Apple can ask for a permission. Without one, use the subtitle in "If Apple refuses the subtitle".
- Read the Kazakh texts with a person who speaks the language.
- Test a print, a message and a Live Activity with a real printer.
- Name the folder in `store/version/` after the version of the build. App Store Connect uses the same version.

## Subtitle and keywords

Each platform has its own keywords. The subtitle is the same for all platforms.
A keyword does not repeat a word of the name or of the subtitle, because Apple already searches in them.

| Platform | Version | Folder | State on 2026-12-31 |
| --- | --- | --- | --- |
| iPhone and iPad | 0.19.0 | `store/version/0.19.0` | The next version after 0.11.0, which is in review |
| Mac | 0.20.0 | `store/mac/version/0.20.0` | The next version after 0.19.0, which is in review |
| Apple TV | 0.19.0 | `store/tv/version/0.19.0` | A draft that is not in review |

If a build gets a different version, rename its folder.
Before you send the iPhone or the Mac texts, write "What's New" for the changes since the version in the App Store.

### Do not send the subtitle too early

The subtitle is in `store/app-info`. No script and no workflow in this repository sends it.
`asc metadata push` and `asc metadata apply` with `--dir store` send it together with the texts of any version.

- Do not use `--dir store` before iOS 0.11.0 and Mac 0.19.0 are out of review.
- Use `--dir store/mac` or `--dir store/tv` for these platforms. These folders have no `app-info`, so the subtitle does not change.
- Use `--dry-run` first, and read the list of the changes.

### If Apple refuses the subtitle

Apple can refuse "3D Printer Client for Bambuddy" because of the rule 2.3.7, for the name of a different project.
Then use this subtitle in `store/app-info/en-US.json`: "3D Printer Monitor & Control" (28 characters).
Also remove `monitor` and `control` from the English keywords of all platforms, because the subtitle then has these words.

## Answers for App Store Connect

| Question | Answer | Reason |
| --- | --- | --- |
| Data that the app collects | Device ID, for the function of the app, not linked, no tracking | The push service keeps the token of Apple |
| Encryption | Standard algorithms that are not part of iOS | The Tailscale library has its own encryption (WireGuard, TLS). The answer is in `Apps/Project.swift`: no document is necessary, because the app is not available in France. Before you add France, get the French declaration and change this answer |
| Sign-in for the review | None; tell the reviewer to select "Try the demo" | The demo has all sections |
| Site in the app | makerworld.com in a web view | The reviewer opens "Models", then "MakerWorld". It needs a server |
| Rights to other content | The app shows a site of a different company | The person opens it, and the app reads only the address |

### Age rating

| Question | Answer | Reason |
| --- | --- | --- |
| Unrestricted web access | No | The web view loads only makerworld.com and its sign-in. Other links open the browser |
| User-generated content | Yes | People publish the models on MakerWorld. The app itself has no place to publish |
| Messaging, social media, advertising, gambling, contests | No | The app has none of them |
| Violence, sexual content, drugs, medical information | None | The app has none of them |

App Store Connect calculates the rating from these answers.

### Other fields

| Field | Value |
| --- | --- |
| Main category | Utilities |
| Price | Free, without purchases |
| Copyright | The year and the name of the owner |
| Contact for the review | The owner writes the name, the email address and the telephone number. They are not in this repository |
| Release | Manual, after the approval |

### Notes for the review

Copy this text into the field "Notes".

```text
Layerbay is a client for Bambuddy, an open-source server for 3D printers that people run at home.

HOW TO TEST WITHOUT A PRINTER OR A SERVER
1. Start the app and select "Try the demo".
2. The demo has three simulated printers. All sections work: Printers, Queue, Models, History and Filament.
3. The demo needs no account and sends nothing to a real printer.

GOOD TO KNOW
- "MakerWorld" in the section "Models" opens the site makerworld.com in a web view. It needs a real server to save a model.
- The app connects to a server that the person operates. Such a server often has only an HTTP address in the
  home network. For this reason the app permits HTTP. It shows a warning before it sends a password to a public
  HTTP address.
- The app can connect to a server in the Tailscale network of the person, or in a network with their own Headscale
  server. This is optional and off by default. The open-source library of Tailscale (libtailscale) runs inside the
  app and carries only the requests of this app to that server. The app is not a VPN app: it installs no VPN
  profile, uses no Network Extension and does not touch the traffic of other apps. The person signs in on the page
  of Tailscale, or of their own server, in the browser. To test it, such a network with a Bambuddy server is
  necessary; the demo does not need it.
- The app can sign in the Apple TV app of Layerbay. The camera of the iPhone opens a link from a QR code on the
  television, and the person confirms it. The Apple TV app is not in the App Store yet, so this function has no
  button in the app and you cannot test it now.
- The background mode "fetch" checks for the end of a print.
- The notification at the end of a print needs a real server.
- The app is independent. It has no connection to the Bambuddy project or to Bambu Lab. It uses the names only to
  tell which server and which printers it works with.
- The source code is open: https://github.com/alexey1312/bambuddy-swift
```

## Pictures

Use these five first, in this order: printers, printer, history with statistics, filament, models.
`apple.yml` with `devices=store` makes the pictures for an iPhone and an iPad.
`scripts/duo_pictures.sh` makes the pictures for the iPhone Duo.

### Mac and Apple TV

`store/mac` and `store/tv` have the texts of these two pages.
The pictures are a series: the layer line goes up from card to card, and each card has the color of a different filament.
`store/pictures/VERSION/PLATFORM.json` has the titles, the colors and the places, and `store/pictures/cards.html` draws them.

```sh
mise run project && mise run build:tv && scripts/store_pictures_tv.sh  # clean screens of the Apple TV
gh workflow run apple.yml -f devices=store-mac                         # clean windows of the Mac, only in CI
mise x uv -- uv run --no-project --with playwright --with pillow python scripts/render_store_pictures.py 0.19.0 mac
```

Put the folder `store-mac` of the run into `.artifacts/apple` before the last command.
The last command needs Google Chrome.
It stops with an error when a title does not fit.

The Apple TV signs in with a code that Layerbay on an iPhone reads.
Release the Apple TV app after an iPhone version with this function (0.13 or later).
