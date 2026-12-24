## ADDED Requirements

### Requirement: Change a spool
A person SHALL add a spool and change its material, brand, color, place and filament that is left.

#### Scenario: New name only
- **WHEN** the person changes only the brand
- **THEN** the request has no weight

#### Scenario: Filament that is left
- **WHEN** a spool of 1000 g has 300 g left
- **THEN** the server gets 700 g as used

#### Scenario: Refused
- **WHEN** the server refuses the change
- **THEN** the form stays open with its values and shows the reason

### Requirement: Archive a spool
A person SHALL remove a spool from the list after a confirmation. The spool stays in the archive of the server.

#### Scenario: Archive
- **WHEN** the person confirms
- **THEN** the spool disappears from the list
