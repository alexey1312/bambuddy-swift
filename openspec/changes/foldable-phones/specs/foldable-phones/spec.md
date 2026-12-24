## ADDED Requirements

### Requirement: Layout follows the window
The app SHALL select its layout again each time the size of the window changes.

#### Scenario: Fold an Android phone
- **WHEN** a printer is open next to the list and the person closes the phone
- **THEN** the page of the printer fills the window, and "Pause" and "Stop" are on it

#### Scenario: Unfold an Android phone
- **WHEN** the person opens the phone with the list on the screen
- **THEN** the list and a printer are next to each other

### Requirement: Fold keeps the place
A fold SHALL keep the section, the open item, the open panel, the scroll position and the web page.

#### Scenario: Scrolled page
- **WHEN** the person scrolls the page of a printer and folds the phone
- **THEN** the same part of the page stays on the screen

#### Scenario: Printer that the person did not open
- **WHEN** the person sees the list, unfolds the phone and folds it again without a tap
- **THEN** the app shows the list and no page of a printer

### Requirement: Two sides of the fold
A vertical fold SHALL be between two parts of the printer section.

#### Scenario: More than one printer
- **WHEN** the server has two printers and the inner display is in landscape
- **THEN** the list is before the fold and the open printer is after it

#### Scenario: One printer
- **WHEN** the server has one printer and the inner display is in landscape
- **THEN** the camera, the progress and the controls are before the fold, and the other values are after it

### Requirement: Tabletop
A horizontal fold SHALL divide the page of a printer into the camera above and the controls below.

#### Scenario: Phone on a table
- **WHEN** the person puts the half-open phone on a table
- **THEN** the full camera picture is above the fold, and "Pause" and "Stop" are below it

### Requirement: Low window
A window less than 480 points high SHALL show the camera, the progress and the controls without scrolling.

#### Scenario: Closed phone on its side
- **WHEN** the person turns the closed phone to landscape during a print
- **THEN** the progress is next to the camera, and no button covers a text

### Requirement: No command from a fold
The app SHALL send no command to a printer because a person folds, opens or closes the phone.

#### Scenario: Phone in a pocket
- **WHEN** the person closes the phone during a print
- **THEN** the printer gets no command
