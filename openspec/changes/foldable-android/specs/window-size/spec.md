## ADDED Requirements

### Requirement: The layout follows the window
The app SHALL select its layout again when the size of the window changes.

#### Scenario: Fold with an open printer
- **WHEN** a person opened a printer and folds the phone
- **THEN** the page of the printer fills the narrow screen, with "Pause" and "Stop"

#### Scenario: Unfold
- **WHEN** a person unfolds the phone
- **THEN** the list and the page are next to each other

### Requirement: No page that the person did not open
The app SHALL show the list after a fold when the app selected the page itself.

#### Scenario: First printer
- **WHEN** the wide screen shows the first printer and the person folds the phone
- **THEN** the narrow screen shows the list of the printers
