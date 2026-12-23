## ADDED Requirements

### Requirement: Printer detail
The app SHALL show for one printer: camera, print name, progress, layers, remaining time, end time,
temperatures with targets, filament slots with the active slot, speed, light and problems.
The app SHALL hide a value that the printer does not report.

#### Scenario: No AMS
- **WHEN** the printer reports no AMS and one external spool
- **THEN** the app shows the external spool only

### Requirement: Camera
The app SHALL show the camera image while the detail screen is visible and SHALL stop the camera when it is not visible.
The app SHALL show the age of an image that is older than 10 seconds.

#### Scenario: Camera fails
- **WHEN** the camera gives no image
- **THEN** the app shows a message in the camera area and tries again
- **AND** all other data on the screen stays available

#### Scenario: Server with authentication
- **WHEN** the server uses authentication
- **THEN** the app gets a camera token and gets a new one when the server refuses it
- **AND** with an API key the app sends the key and needs no camera token

### Requirement: Print control
The app SHALL offer pause for a print that runs, and resume for a print that is paused.
The app SHALL offer stop in the two states and SHALL ask for a confirmation before it sends stop.

#### Scenario: Pause
- **WHEN** the user pauses a print
- **THEN** the button shows that the command is in progress
- **AND** the app follows the rule for a command in progress

#### Scenario: Stop without confirmation
- **WHEN** the user selects stop and then cancels the confirmation
- **THEN** the app sends no command

#### Scenario: Offline printer
- **WHEN** the printer is offline
- **THEN** the app offers no command except the confirmation of a clear plate

#### Scenario: Command fails
- **WHEN** the server refuses a command
- **THEN** the app shows the reason and shows the real state of the printer

### Requirement: Command in progress
The server accepts a command before the printer does it.
The app SHALL show a command as in progress until the status shows the result, for 10 seconds at most.
The app SHALL read the status each second during this time.
The app SHALL send no second command to the same printer during this time.

#### Scenario: Printer does the command
- **WHEN** the server accepted a pause and the status changes to paused after 2 seconds
- **THEN** the app shows the pause as in progress for 2 seconds and then shows the paused print

#### Scenario: Printer does not do the command
- **WHEN** the status does not change in 10 seconds
- **THEN** the app shows the state from the server and a message that the printer did not confirm the command

### Requirement: Light and speed
The app SHALL set the chamber light and one of four print speeds.
The app SHALL offer the speed only while a print runs or is paused.

#### Scenario: Speed change
- **WHEN** the user selects the speed Sport
- **THEN** the app sends the mode 3 and shows Sport when the status contains it

### Requirement: Temperature
The app SHALL set the target of the nozzle and of the bed only while no print runs.
The app SHALL limit the nozzle to 0–300 °C and the bed to 0–110 °C.
For a printer with two nozzles, the app SHALL show the two temperatures and SHALL NOT set the nozzle.

#### Scenario: Value above the limit
- **WHEN** the user enters 400 °C for the nozzle
- **THEN** the app does not send the value and shows the limit

### Requirement: Clear plate
The app SHALL offer the confirmation of a clear plate only when the printer waits for it.

#### Scenario: Printer waits for a clear plate
- **WHEN** the printer reports that it waits for a clear plate
- **THEN** the list and the detail screen show this as an action for the user

### Requirement: Printer problems
The app SHALL show each problem with its severity, its code and the description from the server.
The severity is 1 for an error, 2 for a warning and 3 for a notice. The app SHALL ignore the invalid severity 0.
The app SHALL offer to clear the problems on the printer.

#### Scenario: Problem without a description
- **WHEN** the server gives no description for a problem
- **THEN** the app shows the code of the problem
