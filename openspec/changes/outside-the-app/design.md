## Decisions

- **No push server.** A push needs a server with a key of Apple. Bambuddy already sends messages through other services.
  The app reads the server when iOS permits it, and its settings say that a message can be late.
- **No extrapolated model.** A widget and an activity show the last confirmed progress and the end time.
  A countdown runs between two reads, because the end time is known.
- **One activity for one print.** A person who removes the activity does not see it again for this print.
- **The session comes from the keychain group** that the share extension already uses. There is no app group.
- **The first read makes no message.** The app compares each read with the one before it.
- **An offline printer keeps its last state**, so a short loss of the network causes no message.
