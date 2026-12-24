## ADDED Requirements

### Requirement: Stop at each time
The app SHALL accept a stop of a print while a different command waits for its result.

#### Scenario: Light
- **WHEN** the app waits for the light and the person confirms a stop
- **THEN** the server gets the stop, and the light gives no late error

### Requirement: Question before a start
The app SHALL ask if the plate is clear before it starts a print from the queue.

#### Scenario: Confirmation
- **WHEN** the person confirms the question
- **THEN** the server gets the start, and the item shows that the print starts

#### Scenario: Cancel
- **WHEN** the person cancels the question
- **THEN** the server gets no request

### Requirement: Old data is visible
The page of a printer SHALL tell the person when its data is old.

#### Scenario: Printer without a connection
- **WHEN** the printer is offline
- **THEN** the page has a note about its last state, and the camera has no mark "Live"

### Requirement: Question before the end of a session
The app SHALL ask before it disconnects from a real server.

#### Scenario: Demo
- **WHEN** the person ends the demo
- **THEN** the demo ends without a question

### Requirement: Step for an empty slot
The app SHALL name the slot and the filament when the printer reports an empty slot.

#### Scenario: Slot A4
- **WHEN** the slot A4 has no filament
- **THEN** the page tells the person to put the filament in the slot A4 and to continue

### Requirement: Camera on the full screen
The app SHALL show the camera on the full screen after a tap, with an enlargement of up to three times.

#### Scenario: Connection lost
- **WHEN** the printer goes offline
- **THEN** the camera closes
