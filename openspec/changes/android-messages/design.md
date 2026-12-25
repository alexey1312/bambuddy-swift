## Decisions

- **No push.** Firebase needs a Google account, a second key in the push service, and Google services on the phone.
  The app comes from GitHub, so some of its phones do not have them.
- **No permanent service.** A foreground service keeps a notification on the screen and uses the battery.
  Android 15 also limits its time.
- **Two ways to start the check.** The job scheduler starts it each 15 minutes, which is its shortest interval.
  An alarm starts it one minute after the expected end of the next print.
  The alarm can start the app while the phone sleeps. The regular job waits then.
- **The alarm starts an urgent job.** Android gives no network to this kind of alarm while the phone sleeps
  (measured on an emulator with Android 14). An expedited job has the network.
  Before Android 12 there are no such jobs, so the alarm asks the server itself.
- **The alarm is not exact.** An exact alarm needs one more permission, and a print does not end at an exact time.
- **The core decides, the host shows.** `BackgroundCheck` reads the printers, compares them and gives the events.
  Tests run it without Android.
- **An open app sends no message.** It only remembers the state, because the user sees the change.
