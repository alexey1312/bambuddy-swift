## ADDED Requirements

### Requirement: Virtual printers in the list
The section "Printers" SHALL show each virtual printer of the server after the real printers.
The card SHALL show the name, the state and the models in the tray.

#### Scenario: Review mode
- **WHEN** a virtual printer has the mode `review` and three files wait
- **THEN** its tray shows three files

#### Scenario: Queue mode
- **WHEN** a virtual printer has the mode `queue`
- **THEN** its tray shows the items that wait in the queue

#### Scenario: No permission or an old server
- **WHEN** the server refuses the list of virtual printers or does not know the route
- **THEN** the section shows the real printers and no error

### Requirement: Review of a file
A person SHALL accept or discard each file that waits.
The app SHALL ask for a confirmation before it discards a file.

#### Scenario: Accept
- **WHEN** the person accepts a file
- **THEN** the server moves it to the library and the tray does not show it

#### Scenario: Discard
- **WHEN** the person selects "Discard" and does not confirm
- **THEN** the app sends no request

#### Scenario: Refused command
- **WHEN** the server refuses the command
- **THEN** the app shows the reason and the file stays in the tray

### Requirement: New files without a restart
The app SHALL show a new file in the tray while the section "Printers" is visible.

#### Scenario: A slicer sends a file
- **WHEN** a file arrives and 15 seconds go by
- **THEN** the tray shows the file

#### Scenario: Different section
- **WHEN** the person is in a different section
- **THEN** the app sends no request for the tray
