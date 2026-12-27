---
name: layerbay-site
description: Updates the public site of Layerbay (folder site/, GitHub Pages). Use it when the version of the app changes, when a release reaches people (App Store, APK), when a function or a screen of the app is new or changes, when somebody asks for fresh pictures or a change of the page, and when the CI step "The site has the version of the app" fails.
---

# The site of Layerbay

The site is one page in `site/`: <https://alexey1312.github.io/bambuddy-swift/>.
`scripts/website.py` fills `index.html` with the values of `site/site.json`
and makes the colors from `docs/design/tokens.json`.
A push to `main` publishes it with `.github/workflows/pages.yml`.

**A push to `main` changes the page for everybody, but people get a new version later.**
So the page names a function only after people can install it.
A version "reaches people" when it is in the App Store or when its APK is in the GitHub releases.
TestFlight does not count. The footer names the version of the source code, so it can be higher.

## What to do

| Event | Change |
| --- | --- |
| The version in `Skip.env` and `Apps/Project.swift` goes up | Set `version` in `site/site.json`. Add one clear word for each new function to `notReleased`, such as "Headscale". Do not describe them yet. |
| A version reaches people | Remove the released words from `notReleased`. If only one platform has the version, name that platform. Describe the new functions. Read the page once from top to bottom for old statements. |
| The first version is in the App Store | Open the address on apps.apple.com and see the app there. Then put the address in `appStore`. The buttons appear, and "Apple reviews the app now" goes away. |
| A screen of the app looks different | Make fresh pictures. |
| The step "The site has the version of the app" fails | Read its text. Do not only change the number: do the row above for this event. |

"In review" or "approved" at Apple is not published. The release is manual: ask the owner when you are not sure.

The check finds only the exact words of `notReleased`. Read the page yourself for a different wording.

## Texts

- Take the facts from `README.md`, `docs/` and `store/`. Correct these files too when they are old.
- Name the platforms of a function when it is not on all of them.
  The connection through Tailscale is on the iPhone, iPad, Mac and Android: see `docs/tailnet.md`.
- Say that Layerbay is an independent client for Bambuddy. Do not copy its code, texts or images.
- Write short sentences in the active voice, in English.
- Change a requirement (iOS, Android) in the section "Get Layerbay" and in `README.md` together.

## Look

- Read `docs/design/DESIGN.md`. Use the variables of `tokens.css` for the colors and radii of the interface.
- Amber is only for a problem. The filament gives the accent color.
- The page loads nothing from another address: no analytics, no fonts, no scripts, no badges.
- The motion comes from the printer: the word prints, the filament flows, the phones come to rest.
  An animation runs one time. The page is complete without JavaScript and with Reduce Motion.

## Pictures

All pictures come from the demo. Never use a picture of a real server.

```sh
scripts/website_pictures.sh        # the app, light and dark: three to four minutes on a Mac
scripts/website_pictures.sh RUN    # also the Apple TV and the watch, from a run of apple.yml
```

`gh run list --workflow apple.yml --status success` shows the numbers for `RUN`.
Look at each new picture. When a size changes, change `width` and `height` in `index.html`.

## Check

```sh
mise run site:check    # the version, the words, the files, the anchors
mise run site:serve    # http://localhost:8123
```

Look at the page in the light and dark appearance, at a width of 390 and 1440 points.
Open a pull request with pictures of the page. The owner merges it.
After the merge, open the public address and look for the change.
