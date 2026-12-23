## ADDED Requirements

### Requirement: Printer list
The app SHALL show each active printer with its name, model, state, progress, remaining time and problems.
A printer needs the user when it waits for a clear plate, when its print is paused or failed,
or when it has a problem of severity 1 or 2, or a problem that offers an action.
Printers that need the user SHALL come first, then printers that print, then the others in name order.

#### Scenario: Printer needs the user
- **WHEN** one printer has a problem and a different printer prints
- **THEN** the printer with the problem is first in the list

#### Scenario: Notice only
- **WHEN** a printer reports only a notice of severity 3 without an action
- **THEN** the position of the printer does not change

#### Scenario: No printers
- **WHEN** the server has no printers
- **THEN** the app explains that printers are added on the server

### Requirement: Live updates
The app SHALL show a new printer status without an action of the user.
The app SHALL use the WebSocket of the server and SHALL read the status again on a timer.
While the WebSocket works, the timer interval SHALL be 30 seconds; without it, 5 seconds.

#### Scenario: Message on the WebSocket
- **WHEN** the server sends a status message for a printer
- **THEN** the list and the open detail screen show the new status

#### Scenario: WebSocket is not available
- **WHEN** the WebSocket connection fails
- **THEN** the app reads the status each 5 seconds
- **AND** the app tries the WebSocket again with a longer delay after each failure, to a maximum of 60 seconds

#### Scenario: App in the background
- **WHEN** the app goes to the background
- **THEN** the app stops the timer and the WebSocket
- **AND** the return of the app starts an immediate read

### Requirement: Old data is visible as old
The app SHALL keep the last known status when the connection fails and SHALL show that the data is not live.

#### Scenario: Connection fails
- **WHEN** two reads in sequence fail
- **THEN** the app shows the time of the last status and a button to try again

### Requirement: Tolerance to server versions
The app SHALL accept missing fields, null values and unknown values in the answers of the server.
One incorrect element SHALL NOT remove the other elements of a list.

#### Scenario: Unknown printer state
- **WHEN** the server reports the state `CALIBRATING`
- **THEN** the app shows the printer as busy
- **AND** the app does not fail

#### Scenario: No report yet
- **WHEN** the server reports the state `unknown`
- **THEN** the app shows that the printer has given no status yet

#### Scenario: Offline printer with an old state
- **WHEN** the server reports that the printer is not connected and gives the state `RUNNING`
- **THEN** the app shows the printer as offline
