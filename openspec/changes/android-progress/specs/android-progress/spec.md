## ADDED Requirements

### Requirement: Notification of a print that runs
The Android app SHALL show one notification for each active print while the messages are on.
The title SHALL have the printer first, and then the progress or the problem.
The notification SHALL also have the name of the print and the time to the end.

#### Scenario: The person leaves the app
- **WHEN** a print runs and the person leaves the app
- **THEN** a notification without a sound shows the progress, and it follows the printer

#### Scenario: Pause
- **WHEN** the print is paused
- **THEN** the title has the printer and its problem, and there is no time to the end

#### Scenario: Two prints
- **WHEN** two printers print the same file
- **THEN** the titles of the notifications are different

#### Scenario: End
- **WHEN** no print is active
- **THEN** the notification goes away, the service stops, and the message about the end comes one time

#### Scenario: Messages are off
- **WHEN** the switch is off, the session is a demo, or there is no session
- **THEN** there is no notification and no service

### Requirement: Printer without an answer
The app SHALL keep the last confirmed progress when the server does not answer, and SHALL stop after ten minutes without an answer.

#### Scenario: The phone leaves the network
- **WHEN** the server does not answer one time
- **THEN** the notification stays with the last progress

#### Scenario: Long time without an answer
- **WHEN** the server does not answer for ten minutes
- **THEN** the service stops and the notification goes away

### Requirement: Little use of the battery
The app SHALL NOT keep the phone awake for the progress.

#### Scenario: Screen off
- **WHEN** the screen is off
- **THEN** the service does not ask the server, and it asks at once when the screen goes on
