## ADDED Requirements

### Requirement: Menu of a file card
The card of a file in the library SHALL have a menu with the actions for this file.
The menu SHALL work without the page of the file.

#### Scenario: Source
- **WHEN** a person opens the menu of a file that is not sliced
- **THEN** the menu has "Slice" and no "Print"

#### Scenario: Sliced file
- **WHEN** a person selects "Print" in the menu of a sliced file and confirms the print
- **THEN** the list says which printer has the print in its queue

#### Scenario: Trash
- **WHEN** a person selects "Move to the trash" in the menu
- **THEN** the app asks, and only the answer "Move to the trash" removes this file

#### Scenario: Trash from the page of a file on an iPad
- **WHEN** the page of a file covers the list and a person selects "Move to the trash" on it
- **THEN** the question is visible in the middle of the screen

#### Scenario: Page of a different file
- **WHEN** the page of one file is open next to the list and a person removes a different file from its card
- **THEN** the open page stays

#### Scenario: External disk
- **WHEN** the file is on an external disk
- **THEN** the menu has no "Rename" and no "Move to the trash"

### Requirement: New name of a file
The app SHALL change the name of a file and SHALL keep its ending.

#### Scenario: Sliced file
- **WHEN** a person gives "Phone stand.gcode.3mf" the name "Green stand"
- **THEN** the server gets "Green stand.gcode.3mf"

#### Scenario: Incorrect name
- **WHEN** the name is empty, has a slash, is too long or is the same
- **THEN** the app sends nothing

#### Scenario: Refusal
- **WHEN** the server refuses the name
- **THEN** the app shows the reason, and the old name stays

### Requirement: Name on the card
The card of a file SHALL show two lines of its name.

#### Scenario: Similar names
- **WHEN** two names are different only after the first line
- **THEN** the cards show the difference in the second line
