## ADDED Requirements

### Requirement: Demo server
The app SHALL offer a demo on the connection screen.
The demo SHALL use the same screens and the same protocol as a real server and SHALL send no network request.

#### Scenario: Start of the demo
- **WHEN** the user selects the demo
- **THEN** the app shows printers in different states, a queue, an archive and spools

#### Scenario: Commands in the demo
- **WHEN** the user pauses a demo print
- **THEN** the demo printer shows the state paused and its progress stops

### Requirement: Demo is visible as a demo
The app SHALL show that the data is a demo and SHALL offer the exit in the settings.

#### Scenario: Next start
- **WHEN** the user starts the app again after the demo
- **THEN** the app opens the demo again until the user leaves it
