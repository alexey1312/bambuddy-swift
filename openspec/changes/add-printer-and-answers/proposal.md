## Why

A person with a new server sees an empty list and must open the web page of Bambuddy to add the first printer.
When a printer stops with a problem, the app shows the problem but can only hide it.
The answer, for example "The problem is solved, continue", needs the web page or the display of the printer.

This is stage 1 of 4. The other stages are `spools-and-files`, `projects` and `calibration-and-firmware`.

## What Changes

- The app reads what the account or the API key may do, and it explains a function that is not available.
- The API key and the account stay equal ways to connect.
  For a function that no API key can use, a person signs in with an account, and the app remembers it.
  Face ID can protect this account.
- A person adds a printer: the server searches its network, or the person enters the address.
  Then the app checks the connection and names the cause of a failure.
- A problem on the page of a printer has buttons for the answers that the printer accepts.

## Not included

- A change or the removal of a printer. An incorrect name or a new access code needs the web page of the server.
- A search by the phone. Only the server searches, because the server must reach the printer.
- External cameras, LED strips and other settings of a printer.
- Answers in a notification, in a widget, on the Apple TV and on the watch. These keep "Resume" and "Stop".

## Capabilities

### New Capabilities

- `account-rights`: what the credential may do, and what the app shows without a right
- `printer-setup`: search, form, check and creation of a printer
- `problem-answers`: the answers to a problem of a printer

## Impact

- Tested contract: Bambuddy 1.4.1.
- `account-rights` is the base of the three other stages.
- The text about data on the device in `PRIVACY.md` gets sentences about the access code and the second session.
- Platforms: iPhone, iPad, Mac and Android.
