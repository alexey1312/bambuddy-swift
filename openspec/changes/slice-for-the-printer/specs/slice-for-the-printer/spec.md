## ADDED Requirements

### Requirement: Settings of the file
The app SHALL use the settings of the file only when the file is for the selected printer and its nozzle.
The app SHALL decide this again when a person selects a different printer.

#### Scenario: File for a different printer
- **WHEN** a file is for an A1 and a person selects a profile of an H3C
- **THEN** the server gets the selected profiles without the settings of the file
- **AND** the switch is locked, and its caption says that the file is for a different printer

#### Scenario: Back to the printer of the file
- **WHEN** the person selects the A1 with the nozzle 0.4 again
- **THEN** the app uses the settings of the file

#### Scenario: Similar name
- **WHEN** a file is for an A1 and a person selects an A1 mini
- **THEN** the app does not use the settings of the file

#### Scenario: Different nozzle
- **WHEN** a file is for an A1 with the nozzle 0.2 and a person selects the A1 with the nozzle 0.4
- **THEN** the app does not use the settings of the file

#### Scenario: Unknown printer or nozzle
- **WHEN** the server does not know the printer or the nozzle of the file, or the profile has an own name
- **THEN** the switch is off, and the person can turn it on

#### Scenario: Profile of MakerWorld for several printers
- **WHEN** a profile names an A1 first and also an X1 Carbon, and a person selects the X1 Carbon
- **THEN** the app does not use the settings of the file

### Requirement: First choice of a printer
The app SHALL select a printer profile with a nozzle of 0.4 mm when the server has one.
The order SHALL be: an own printer that the file names, an own printer, the printer of the file, the first profile.

#### Scenario: No printer in Bambuddy
- **WHEN** Bambuddy has no printers and the first profile of the list has a nozzle of 0.2 mm
- **THEN** the app selects the first profile with a nozzle of 0.4 mm

#### Scenario: No printer in Bambuddy and a file with a printer
- **WHEN** Bambuddy has no printers and the file is for an X1 Carbon
- **THEN** the app selects the X1 Carbon with the nozzle 0.4
