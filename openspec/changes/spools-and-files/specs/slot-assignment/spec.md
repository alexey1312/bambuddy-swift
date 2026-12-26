## ADDED Requirements

### Requirement: Spool of a slot
The app SHALL show the assigned spool of a slot with its name and the filament that is left.
A person SHALL select a spool for a slot from the page of a printer or from the spool.

#### Scenario: Select a spool
- **WHEN** the person selects a spool for the slot A2
- **THEN** the server gets the spool, the printer, the unit and the slot
- **AND** the slot shows the name of the spool

#### Scenario: Spool in a different slot
- **WHEN** the person selects a spool that is in the slot A1 for the slot A3
- **THEN** the app says that the spool moves from A1
- **AND** only A3 has the spool after the confirmation

#### Scenario: Slot has a different spool
- **WHEN** the slot has a spool and the person selects a new one
- **THEN** the new spool replaces it, and the old spool stays in the inventory

#### Scenario: External spool and AMS HT
- **WHEN** the person selects a spool for an external holder or for a unit with one slot
- **THEN** the server gets the numbers that it uses for this place

#### Scenario: Archived spool
- **WHEN** a spool is in the archive
- **THEN** the list for a slot does not show it

### Requirement: Result on the printer
The app SHALL tell the difference between values that the server sent and values that wait.

#### Scenario: Empty slot
- **WHEN** the slot is empty
- **THEN** the app says that the printer gets the values when the person inserts the spool

#### Scenario: Offline printer
- **WHEN** the printer is offline
- **THEN** the app keeps the assignment and says that the printer gets the values when it is online

#### Scenario: Slot of the current print
- **WHEN** a print uses the slot
- **THEN** the app asks before it changes the spool of this slot

### Requirement: Remove the connection
A person SHALL remove a spool from a slot. The spool and its history SHALL stay in the inventory.

#### Scenario: Remove
- **WHEN** the person removes the spool
- **THEN** the slot shows no spool, and the list of spools still has it

#### Scenario: Somebody was faster
- **WHEN** the server says that the slot has no spool
- **THEN** the app reads the assignments again and shows no error

### Requirement: Server that does not permit it
The app SHALL explain why the selection is not available.

#### Scenario: Spoolman
- **WHEN** the server uses Spoolman
- **THEN** the app says that it cannot assign spools of Spoolman and sends no assignment

#### Scenario: API key without the scope
- **WHEN** the API key has no scope for the inventory
- **THEN** the app shows the assignments and names the scope that is missing
