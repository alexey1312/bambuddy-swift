## ADDED Requirements

### Requirement: One connection screen for the TV
The Apple TV app SHALL show the same layout from its first moment, with a place for the QR code.

#### Scenario: Start
- **WHEN** the app starts without a connection
- **THEN** it shows the steps for the phone and an empty place for the code, and never the form of the phone

#### Scenario: Code is ready
- **WHEN** the Apple TV has its code
- **THEN** the code appears in its place, and no other part moves

#### Scenario: No network
- **WHEN** the Apple TV has no home network
- **THEN** the place of the code says so, and the code appears when the network comes

#### Scenario: Address with the remote
- **WHEN** the user selects "Enter the address"
- **THEN** the form opens, and the button "Back" of the remote returns to the code

### Requirement: Settings for the remote
The Apple TV app SHALL show its settings on the full screen with controls for the remote.

#### Scenario: Open
- **WHEN** the user opens the settings
- **THEN** the facts of the connection are on the left, and the controls are on the right with the focus

#### Scenario: Close
- **WHEN** the user presses "Back" on the remote
- **THEN** the wall is visible again

### Requirement: Wall of cameras
The wall SHALL use the complete screen for its printers on a dark background.

#### Scenario: Three printers
- **WHEN** the server has three printers
- **THEN** the first one is large, the two others are on its right, and no place is empty

#### Scenario: Focus at the start
- **WHEN** the wall opens with printers
- **THEN** the focus is on the first printer

#### Scenario: Nothing to show
- **WHEN** there is no printer or no connection
- **THEN** the wall explains it in its center, and the settings stay in reach

### Requirement: Printer on the TV
The printer screen SHALL show the state of the print next to its camera.

#### Scenario: Print
- **WHEN** the printer prints
- **THEN** the screen shows the progress, the time that is left, the end time, the layer, the temperatures and the filament

#### Scenario: Large camera
- **WHEN** the user selects the camera
- **THEN** the camera fills the screen, and "Back" returns to the printer
