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
- Read the Kazakh texts with a person who speaks the language.
- Test a print, a message and a Live Activity with a real printer.
- Set the version in App Store Connect to the version of the build.

## Answers for App Store Connect

| Question | Answer | Reason |
| --- | --- | --- |
| Data that the app collects | Device ID, for the function of the app, not linked, no tracking | The push service keeps the token of Apple |
| Encryption | Only the exemption | HTTPS and the functions of the system |
| Sign-in for the review | None; tell the reviewer to select "Try the demo" | The demo has all sections |
| Site in the app | makerworld.com in a web view | The reviewer opens "Models", then "MakerWorld". It needs a server |
| Rights to other content | The app shows a site of a different company | The person opens it, and the app reads only the address |
