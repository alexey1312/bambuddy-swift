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
  Apple can ask for a permission. Without one, use "Client for your print server".
- Read the Kazakh texts with a person who speaks the language.
- Test a print, a message and a Live Activity with a real printer.
- Name the folder in `store/version/` after the version of the build. App Store Connect uses the same version.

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

### Header and search results card

The App Store of iOS 27 and iPadOS 27 shows a header on the product page and a card in the search results.
The files are in `store/cards/`, in a folder with the version of the page:

| File | Field in App Store Connect | Size |
| --- | --- | --- |
| `header.png` | Header | 3840 × 1646 |
| `search-results.png` | Search Results | 3840 × 2560 |

`cards.html` is the source. `screens/` has pictures of the demo in the same version.
They come from `apple.yml` with `devices=phone`: the pictures of 0.19.0 are from run 52354406903, commit bc77727.
For a different version, make a new folder with new screens and run the script again.
Do not use a screen that shows a price or the name of a different company.

```sh
mise x uv -- uv run --no-project --with playwright --with pillow python scripts/render_store_cards.py 0.19.0
```

The script needs Google Chrome.
It checks the size, the alpha channel and the safe area, and it stops with an error.
`.artifacts/store-cards/` then has the pictures with the frame of the safe area.

The API of App Store Connect can add the pictures:
`asc asset-library images upload` puts a file into the Asset Library and does not change a version.
Then a request to `/v1/appAssetLibraryPlacements` connects the image with the language of a version.
The types are `PRODUCT_PAGE_HEADER_ASSET` and `APP_STORE_SEARCH_RESULTS_ASSET`, the group is `DEFAULT_PROFILE`.
Apple does not permit a change of pictures while a version is "Ready for Review" or "Waiting for Review".
