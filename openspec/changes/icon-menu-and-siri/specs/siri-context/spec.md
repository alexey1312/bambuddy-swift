## ADDED Requirements

### Requirement: Search of the iPhone
The search of the iPhone SHALL find the printers and the sliced models by their names, and a tap SHALL open the item.

#### Scenario: Other server
- **WHEN** the person signs out or opens a different server
- **THEN** the search has no item of the old server

#### Scenario: Demo
- **WHEN** the app shows demo data
- **THEN** the search has no item of the demo

### Requirement: Item on the screen
The app SHALL tell the system which printer or model a view shows.

#### Scenario: This printer
- **WHEN** a printer is on the screen and the person asks Siri AI about "this printer"
- **THEN** Siri AI uses the printer on the screen

### Requirement: Card of a print
The answer about a print SHALL have a card with the model, the progress and the end time.

#### Scenario: No print
- **WHEN** no printer prints
- **THEN** the card has the printers and their states

### Requirement: Opening by voice
Siri SHALL open a printer, a model, the queue, the scanner and the choice of a file.

#### Scenario: Limits
- **WHEN** the person asks to stop a print, to start a print or to heat
- **THEN** the app has no action for it
