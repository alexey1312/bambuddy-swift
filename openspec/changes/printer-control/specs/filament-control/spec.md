## ADDED Requirements

### Requirement: Load and unload
A person SHALL load the filament of a slot and unload a loaded filament when no print is active.

#### Scenario: Load
- **WHEN** the person loads slot 2 of the first AMS
- **THEN** the app sends the number 1, shows the change and then shows the slot as loaded

#### Scenario: Unload
- **WHEN** the person unloads the loaded slot
- **THEN** no slot is loaded after the change

#### Scenario: During a print or a change
- **WHEN** the printer prints or changes the filament
- **THEN** the app sends no load command

#### Scenario: Numbers of a rack AMS
- **WHEN** the unit is an AMS 3H
- **THEN** its first slot has the number 28

### Requirement: Drying
A person SHALL start and stop the dryer of an AMS that the server can control.

#### Scenario: Recommended values
- **WHEN** the person opens the dryer
- **THEN** the panel shows the temperature and the time of the plan of the server

#### Scenario: Start and stop
- **WHEN** the person starts the dryer
- **THEN** the unit shows the time that is left, and "Stop" ends the cycle

#### Scenario: Not possible now
- **WHEN** the AMS reports a reason against the dryer
- **THEN** the panel shows the reason and the app sends no command
