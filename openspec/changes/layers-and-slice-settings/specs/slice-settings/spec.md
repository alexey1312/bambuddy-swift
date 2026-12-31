## ADDED Requirements

### Requirement: Settings before a slice

The app SHALL offer the layer height, the walls, the infill, the supports and the speed before a slice.
The app SHALL send only the values that the person changed.

#### Scenario: Values of the profile

- **WHEN** a person selects a process profile
- **THEN** each setting shows the value of this profile

#### Scenario: No values

- **WHEN** the server does not give the values of the profile
- **THEN** each setting shows "As in the profile", and a change is still possible

#### Scenario: Changed walls

- **WHEN** a person sets four walls and slices
- **THEN** the request has `wall_loops` with 4 and no other setting

#### Scenario: Back to the profile

- **WHEN** a person resets a setting, or selects the value of the profile
- **THEN** the request does not have this setting

#### Scenario: Different profile

- **WHEN** a person selects a different process profile
- **THEN** the changes go away, and the settings show the values of the new profile

#### Scenario: Late answer

- **WHEN** the values of the old profile arrive after the person selected a new one
- **THEN** the screen does not show them

### Requirement: Limits of the settings

The app SHALL limit the layer height to the range of the nozzle.

#### Scenario: Nozzle of 0.4 mm

- **WHEN** the printer profile has a nozzle of 0.4 mm
- **THEN** the layer height is from 0.08 to 0.28 mm

#### Scenario: Solid model

- **WHEN** a person sets the infill to 100 %
- **THEN** the request also has a pattern that the slicer accepts for a solid infill

### Requirement: Supports

The app SHALL offer no supports, tree supports and normal supports.

#### Scenario: Supports of the file

- **WHEN** a project file has supports and the person changes nothing
- **THEN** the app sends no setting for supports, and the server keeps the supports of the file

#### Scenario: Turn on

- **WHEN** a person selects tree supports
- **THEN** the request turns the supports on and selects the automatic tree type

### Requirement: Speed

The app SHALL change the speed of the walls, the infill, the surfaces and the supports with one factor from 50 to 150 percent.
The first layer, bridges and overhangs SHALL keep their speed.

#### Scenario: Half speed

- **WHEN** the outer wall has 200 mm/s in the profile and the person selects 50 %
- **THEN** the request has 100 mm/s for the outer wall, for each kind of nozzle

#### Scenario: No values

- **WHEN** the server does not give the values of the profile
- **THEN** the speed is not available, because the app has no number to multiply

### Requirement: Settings of the file

The app SHALL NOT let a person believe that a change has an effect when the server ignores it.

#### Scenario: Switch is on

- **WHEN** "Use the settings of the file" is on
- **THEN** the settings are off, the screen gives the reason, and the request has no settings

#### Scenario: File without settings

- **WHEN** the file is an STL or STEP file
- **THEN** the screen has no switch "Use the settings of the file"

#### Scenario: Server ignored the profiles

- **WHEN** a person sliced with the profiles and the result says that the server used the settings of the file
- **THEN** the app says this next to the result
