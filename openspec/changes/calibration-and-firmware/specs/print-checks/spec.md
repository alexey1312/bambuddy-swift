## ADDED Requirements

### Requirement: Checks of the printer
A person SHALL switch the check of the first layer and the "spaghetti" check on or off.
The app SHALL explain that the printer can pause a print when a check finds a problem.

#### Scenario: Switch off
- **WHEN** the person switches the "spaghetti" check off and its sensitivity is high
- **THEN** the server gets "off" together with the sensitivity high

#### Scenario: Sensitivity
- **WHEN** the person selects the sensitivity low
- **THEN** the server gets the sensitivity low, and the app says that the check of the waste chute also uses it

#### Scenario: Offline printer
- **WHEN** the printer is offline
- **THEN** the app shows the checks as not available

### Requirement: Real answer of the printer
The app SHALL show a change as complete only when a status from more than 3 seconds after the command confirms it.

#### Scenario: Printer goes back
- **WHEN** the status shows the new value first and the old value after the hold of the server
- **THEN** the app shows the old value and says that the printer did not accept the change

### Requirement: Two kinds of detection
The app SHALL name the checks of the printer and the watch of the server differently.

#### Scenario: Both exist
- **WHEN** the server watches the prints and the printer has its own checks
- **THEN** each page says who does the check
