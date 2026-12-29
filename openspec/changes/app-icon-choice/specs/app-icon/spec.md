## ADDED Requirements

### Requirement: Selection of the icon
The settings on an iPhone and an iPad SHALL show the current icon and open a page with all icons.

#### Scenario: Change
- **WHEN** a person selects a different icon
- **THEN** the system changes the icon, and the page marks the new icon

#### Scenario: Current icon
- **WHEN** a person selects the icon that is already in use
- **THEN** the app does not ask the system for a change

#### Scenario: Two fast taps
- **WHEN** a person selects an icon while a change runs
- **THEN** the app ignores the second selection

#### Scenario: Refusal
- **WHEN** the system refuses the change
- **THEN** the page keeps the mark at the old icon and says that the icon did not change

#### Scenario: Second attempt
- **WHEN** a person selects "Try again" after a refusal
- **THEN** the app asks the system for the same icon again

#### Scenario: Other platform
- **WHEN** the app runs on a Mac, an Apple TV or Android
- **THEN** the settings have no row for the icon

### Requirement: Menu of the icon
The menu of the icon SHALL open the page with the icons when no printer prints.

#### Scenario: No print
- **WHEN** no printer prints
- **THEN** the last item of the menu is "App icon"

#### Scenario: Print
- **WHEN** a printer prints
- **THEN** the current print takes the place of "App icon", and the menu has four items

### Requirement: Appearance
Each icon SHALL be clear in the light, dark, tinted and clear appearance of the Home Screen.

#### Scenario: Dark Home Screen
- **WHEN** the Home Screen has the dark appearance
- **THEN** the icon has a dark background, and its layers keep their colors
