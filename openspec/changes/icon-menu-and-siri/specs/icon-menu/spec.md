## ADDED Requirements

### Requirement: Menu of the icon
A long press on the icon SHALL show four items at most: the current print, scan a spool, the queue and send a file.

#### Scenario: Print runs
- **WHEN** a printer prints
- **THEN** the first item has the name of the model, and it opens this printer

#### Scenario: Several prints
- **WHEN** several printers print and one of them needs a person
- **THEN** the first item is this printer

#### Scenario: No print
- **WHEN** no printer prints
- **THEN** the menu has the other three items

#### Scenario: Sign-out
- **WHEN** the person signs out
- **THEN** the app removes its items

### Requirement: Item opens a screen
An item SHALL only open a screen, and it SHALL send no command to a printer.

#### Scenario: App is closed
- **WHEN** the app is closed and the person taps an item
- **THEN** the app starts and opens the screen after the connection

#### Scenario: Transfer runs
- **WHEN** a file goes to the server and the person taps "Send a file"
- **THEN** the transfer continues and stays visible
