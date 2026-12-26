## Decisions

- **A foreground service, but only during a print.** The change `android-messages` has no permanent service.
  This stays true: the service starts when a person leaves the app during a print, and it stops with the last print.
  Without it, Android permits a read only each 15 minutes, and the progress is then old most of the time.
- **The type is "connected device".** The phone follows a device in its network.
  Android 15 stops a service of the type "data sync" after six hours, and a print can need more time.
- **No wake lock.** While the phone sleeps, nobody looks at the progress.
  The service reads each 30 seconds while the screen is on, and at once when the screen goes on.
  The alarm after the expected end still wakes the phone.
- **The clock of Android counts the time.** The notification has the time of the end, and the system draws the seconds.
  So the time is correct between two reads.
- **A start from the background.** Android does not permit the service then.
  The regular check then shows the same notification with the last confirmed progress.
- **Views of the system for the widget.** `RemoteViews` needs no library. Glance adds Compose code to each widget update.
- **The widget reads with the regular check.** An open app and the service also give it their data, so it is fresh during a print.
- **The core decides, the host draws.** `BackgroundCheck` gives the prints and the printers. `AndroidMessages.swift` makes the texts.
