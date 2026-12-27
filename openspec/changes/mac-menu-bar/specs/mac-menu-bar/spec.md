## ADDED Requirements

### Requirement: Item in the menu bar
The Mac app SHALL show an item in the menu bar when a person switches it on in the settings.

#### Scenario: Print
- **WHEN** a print runs
- **THEN** the item shows the percent of the print that ends first

#### Scenario: Problem
- **WHEN** a printer needs a person, or the server does not answer
- **THEN** the icon has a mark

#### Scenario: Switch
- **WHEN** a person has not used the switch
- **THEN** the menu bar has no item of the app

### Requirement: Panel
The item SHALL open a panel with the state of each printer.

#### Scenario: Pause
- **WHEN** a person selects "Pause" at a print
- **THEN** the print pauses, and the button becomes "Resume"

#### Scenario: Refused command
- **WHEN** the server refuses the command
- **THEN** the panel shows the reason

#### Scenario: No answer
- **WHEN** the server does not answer
- **THEN** the panel shows the time of the last data and a button for a new attempt

#### Scenario: No sign-in
- **WHEN** the app has no server
- **THEN** the panel offers the sign-in in the window

### Requirement: Window
The app SHALL stay in the menu bar after a person closes the window.

#### Scenario: Printer
- **WHEN** a person selects a printer in the panel
- **THEN** the window opens with this printer
