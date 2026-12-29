## ADDED Requirements

### Requirement: Cost of prints
The statistics SHALL show the cost of the filament and of the energy when the server has one.

#### Scenario: Month
- **WHEN** the prints of the month have a cost
- **THEN** the page shows the sum in the currency of the server

#### Scenario: No cost
- **WHEN** no print has a cost
- **THEN** the page has no card about it

### Requirement: Forecast of the filament
The section "Filament" SHALL show each filament that ends within 30 days at the rate of the last 30 days.

#### Scenario: Two spools
- **WHEN** two spools have the same material, type, brand and color name
- **THEN** the forecast uses the sum of both

#### Scenario: Shopping list
- **WHEN** the person puts a filament on the shopping list
- **THEN** the server keeps it, and the forecast does not show it

### Requirement: Drying at a later time
The panel of the dryer SHALL start the drying after a number of hours.

#### Scenario: At night
- **WHEN** the person selects a delay and starts the drying
- **THEN** the server gets the time of the start, and the panel shows it with a button that cancels it

#### Scenario: The list of the planned dryings is slow
- **WHEN** the list arrives after the person starts the drying and before the server accepts it
- **THEN** the panel keeps the delay and waits for the answer to the start

### Requirement: Quiet hours
A message in the quiet hours SHALL have no sound.

#### Scenario: Midnight
- **WHEN** the quiet hours are from 22:00 to 8:00 and a print ends at 2:00
- **THEN** the message has no sound

### Requirement: Voice
Siri SHALL tell the progress and the end of the active prints.

#### Scenario: Pause
- **WHEN** the person asks for a pause and the printer does not print
- **THEN** the answer says so, and the printer gets no command
