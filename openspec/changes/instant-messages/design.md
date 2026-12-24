```
Printer → Bambuddy → webhook → layerbay-push (Worker) → Apple → iPhone
                                     ▲
                 the app adds its token and gets two secrets
```

## Decisions

- **No account.** The app gets one secret for the webhook and a different one for changes.
  The service stores only their hashes. A person who knows the webhook can only send events to this phone.
- **One object for each phone.** It stores the tokens, the language, and hashes of the names of the printers.
  A name comes with each event, so the service does not need to keep it.
- **One object for the provider token.** Apple refuses a provider that makes a new token too often.
- **The state of an activity has no name.** The names are in its attributes, which stay on the phone.
- **Two priorities.** The progress has a low priority, which has no limit. A pause and the end arrive immediately.
- **A phone disappears** when Apple says that the app is gone, after a sign-out, or after 180 days without the app.

## Risks

- When the service stops, no message comes. The app still reads the server in the background, but it sends no message
  for a phone with the switch on. The user can switch it off.
