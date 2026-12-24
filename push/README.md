# layerbay-push

This service gives the notifications of a Bambuddy server to the Layerbay app.

Apple accepts a notification only from an owner of the key of the app.
The key cannot be in the app, because other people can take it out.
So this Worker has the key, and one Worker is enough for all users.

```
Bambuddy ── webhook ──► layerbay-push ──► Apple ──► iPhone
```

## What it stores

For each phone: the tokens of Apple, the language, the quiet hours with the time zone, hashes of the names of the printers and hashes of the secrets.
It stores no name of a print or a printer, and it has no logs.
A phone without a start of the app for 180 days disappears.

## Development

```sh
cd push
npm ci
npm run check
```

The tests use a new key for each run and send nothing to Apple.

## Release

The Worker needs three secrets:

| Name | Value |
| --- | --- |
| `APNS_KEY` | The content of the `.p8` file |
| `APNS_KEY_ID` | The identifier of the key |
| `APNS_TEAM_ID` | The identifier of the Apple team |

Give each one through a pipe to `wrangler secret put`, so it does not appear in the history of the shell.
Set `CLOUDFLARE_ACCOUNT_ID`, then run `npm run release`.
