## ADDED Requirements

### Requirement: Check without the app
The app SHALL compare the printers with its last read when the system starts it in the background.

#### Scenario: Print ended while the app was closed
- **WHEN** a print ran at the last read and is finished at the check
- **THEN** the check gives one event for this print, and the next check gives none

#### Scenario: Messages are off
- **WHEN** the switch is off, the session is a demo, or there is no session
- **THEN** the check does not ask the server

#### Scenario: The server does not answer
- **WHEN** the phone is not in the network of the server
- **THEN** the check gives no event and keeps the last state

### Requirement: Time of the next check
The app SHALL ask for a check one minute after the expected end of the print that ends first.

#### Scenario: Two prints
- **WHEN** one print needs 30 minutes and a different print needs 60 minutes
- **THEN** the next check is in 31 minutes

#### Scenario: The print needs more time
- **WHEN** the printer prints and its remaining time is zero
- **THEN** the next check is in five minutes

#### Scenario: Nothing prints
- **WHEN** no printer prints
- **THEN** there is no special time for the next check
