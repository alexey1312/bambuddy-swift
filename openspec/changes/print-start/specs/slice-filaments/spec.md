## ADDED Requirements

### Requirement: Filament profile for each color

The app SHALL show one filament profile for each color that the plate uses, and SHALL send one profile for each filament of the project.

#### Scenario: Two colors

- **WHEN** a plate uses PLA and PETG
- **THEN** the app selects a PLA profile and a PETG profile, and the person can change each of them

#### Scenario: Unused filament

- **WHEN** the project has a filament that the plate does not use
- **THEN** the screen does not show it, and the request keeps its place in the list

#### Scenario: Colors are not available

- **WHEN** the server does not give the filaments of the file
- **THEN** the screen shows one profile, and the app uses it for all colors

### Requirement: Plate of a project

The app SHALL let the person select one plate before a slice, when the project has more than one.

#### Scenario: Second plate

- **WHEN** a person selects the second plate
- **THEN** the app reads the colors of this plate again, and the slicer gets its number
