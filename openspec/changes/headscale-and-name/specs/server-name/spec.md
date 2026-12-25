## ADDED Requirements

### Requirement: Name of the server
The app SHALL show the name from the user as the title of the server.

#### Scenario: New name in the settings
- **WHEN** the user changes the name in the settings
- **THEN** the title changes, and the connection and the screen stay as they are

#### Scenario: Printers on a phone
- **WHEN** a phone shows the printers of a server with a name
- **THEN** the title of the screen is the name of the server, and the tab keeps the word "Printers"

#### Scenario: Only a number
- **WHEN** the server has no name and its address is `192.168.1.20`
- **THEN** the title of the screen is "Printers"

#### Scenario: No name
- **WHEN** the server has no name and its address is `home-nas.example.ts.net`
- **THEN** the title is "home-nas"

#### Scenario: Sign-out
- **WHEN** the user disconnects from the server
- **THEN** the connection screen keeps the address and the name
