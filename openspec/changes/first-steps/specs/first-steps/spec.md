## ADDED Requirements

### Requirement: Tour at the first start
The app SHALL show the tour before the connection screen when it has no saved server and the person did not see the tour.

#### Scenario: First start
- **WHEN** the app starts for the first time
- **THEN** the tour is open at its first page

#### Scenario: Skip
- **WHEN** the person skips the tour
- **THEN** the connection screen is visible and the tour does not open at the next start

#### Scenario: Known server
- **WHEN** the app starts with a saved address
- **THEN** the tour is closed

### Requirement: Each section has its place
Each page about a section SHALL show the tab of this section.

#### Scenario: Queue
- **WHEN** the page about the queue is open
- **THEN** the tab "Queue" is marked

### Requirement: End of the tour
The last page SHALL give the person the own server and the demo as the next step.

#### Scenario: Demo
- **WHEN** the person selects the demo on the last page
- **THEN** the tour closes and the demo opens

#### Scenario: From the settings
- **WHEN** the person opens the tour from the settings
- **THEN** the tour has no page about the connection, and its end shows the app again

### Requirement: Rating after a success
The app SHALL ask for a rating only after a finished print on a real server.

#### Scenario: Third print
- **WHEN** the app sees the third finished print, and the first one was three days ago
- **THEN** the app asks one time

#### Scenario: Problem
- **WHEN** a printer has a pause or a failure
- **THEN** the app does not ask

#### Scenario: Demo
- **WHEN** a print of the demo ends
- **THEN** the app does not ask
