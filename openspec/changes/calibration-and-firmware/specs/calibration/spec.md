## ADDED Requirements

### Requirement: Start of a calibration
A person SHALL select at least one part and SHALL confirm that the plate is empty before the calibration starts.

#### Scenario: Start
- **WHEN** the person selects bed level and vibration and confirms the question
- **THEN** the server gets these two parts and no other

#### Scenario: Not confirmed
- **WHEN** the person cancels the question
- **THEN** the app sends no command

#### Scenario: Printer is in use
- **WHEN** the printer prints, pauses, is busy or waits for a clear plate
- **THEN** the app does not offer the start and gives the reason

#### Scenario: Print starts during the question
- **WHEN** a print starts before the person confirms
- **THEN** the app reads the status, sends no calibration and gives the reason

### Requirement: Parts of the model
The app SHALL offer only the parts that the model has.

#### Scenario: One nozzle
- **WHEN** the model has one nozzle and no other nozzle system
- **THEN** the app does not offer the nozzle offset

#### Scenario: Unknown model
- **WHEN** the app does not know the model
- **THEN** it offers bed level and vibration only

### Requirement: Progress of a calibration
The app SHALL show the current step until the printer is idle again.
It SHALL tell the person that they can stop the calibration on the display of the printer.

#### Scenario: Printer does not start
- **WHEN** the status shows no step in 20 seconds
- **THEN** the app says that the printer did not confirm the command

#### Scenario: App was closed
- **WHEN** the person opens the page during a calibration
- **THEN** the page shows the current step
