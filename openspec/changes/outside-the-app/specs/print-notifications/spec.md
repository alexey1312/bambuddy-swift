## ADDED Requirements

### Requirement: Messages
The app SHALL send a message when a print ends, fails or pauses, if the user switched the messages on.

#### Scenario: First read
- **WHEN** the app sees a printer for the first time
- **THEN** it sends no message

#### Scenario: End of a print
- **WHEN** a printer printed at the last read and is finished now
- **THEN** the app sends one message with the name of the print

#### Scenario: Offline in between
- **WHEN** a printer was offline between two reads with a print
- **THEN** the app sends no message about it

#### Scenario: No permission
- **WHEN** the user refuses the permission of the system
- **THEN** the switch stays off and the settings show the reason
