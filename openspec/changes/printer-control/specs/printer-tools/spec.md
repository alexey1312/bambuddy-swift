## ADDED Requirements

### Requirement: Fans
The app SHALL show each fan that the printer reports, and a person SHALL change its speed.

#### Scenario: New speed
- **WHEN** the person selects 60 percent and the printer reports a near value
- **THEN** the command is complete

### Requirement: Heaters
The app SHALL offer the chamber heater only when the printer has one, and it SHALL address the correct nozzle.

#### Scenario: Chamber limit
- **WHEN** the person selects more than 65 °C
- **THEN** the app sends no request and shows the limit

#### Scenario: Two nozzles
- **WHEN** the printer has two nozzles and the person heats the left one
- **THEN** the request has the nozzle 1

### Requirement: Skip an object
A person SHALL remove an object from an active print after a confirmation.

#### Scenario: Skip
- **WHEN** the person selects an object and confirms
- **THEN** the server gets its number and the panel shows it as skipped

#### Scenario: All objects
- **WHEN** the person selects all objects that are left
- **THEN** the app does not offer the command

#### Scenario: First layer
- **WHEN** the print is on its first layer
- **THEN** the app does not offer the command

### Requirement: Safe movement
The app SHALL move an axis only without a print and after the start position.

#### Scenario: No start position
- **WHEN** the person did not send the printer to its start position in this panel
- **THEN** the app sends no movement

#### Scenario: Nozzle and bed come together
- **WHEN** the person opened the gap by 10 mm
- **THEN** the app closes it by 10 mm in total with large steps, and after that by 1 mm at most

#### Scenario: A print starts
- **WHEN** a print starts while the panel is open
- **THEN** the panel closes
