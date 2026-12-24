## ADDED Requirements

### Requirement: Result of the failure detection
The app SHALL show the last result of the failure detection for each print that the server watches.

#### Scenario: Possible failure
- **WHEN** the server reports a warning or a failure
- **THEN** the app shows an alarm with "Pause" and "The print is good"
- **AND** the app sends no command before the person taps a button

#### Scenario: No picture
- **WHEN** the detection cannot see the print, or the server does not answer
- **THEN** the app does not say that the print looks good

#### Scenario: Server without the detection
- **WHEN** the server has no failure detection, or its owner switched it off
- **THEN** the app shows nothing about it and does not ask again and again

### Requirement: Answered alarm
The app SHALL show an answered alarm again only after a good picture or for a new print.

#### Scenario: Second alarm
- **WHEN** the person answered an alarm, the next picture is good, and then the server reports a failure
- **THEN** the app shows a new alarm
