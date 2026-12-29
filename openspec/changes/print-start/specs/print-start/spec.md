## ADDED Requirements

### Requirement: One screen starts each print

The app SHALL open the same start screen for a sliced file of the library, for an old print and for a file that the server sliced.
The app SHALL NOT send anything before the person confirms.

#### Scenario: File of the library

- **WHEN** a person selects "Print" for a sliced file
- **THEN** the screen shows the printers and selects the printer of the model of the file

#### Scenario: Old print

- **WHEN** a person selects "Print again"
- **THEN** the screen selects the printer of the old print

#### Scenario: Cancel

- **WHEN** a person closes the screen
- **THEN** the queue does not change

#### Scenario: Second print before the answer

- **WHEN** a person confirms a print, and selects "Print" again before the server answers
- **THEN** the screen of the first print stays until the answer, and the queue gets one print

### Requirement: Selection of the plate

The app SHALL show the plates of a file with more than one plate and SHALL send the number of the selected plate.

#### Scenario: Two plates

- **WHEN** a file has two plates and a person selects the second one
- **THEN** the screen shows the time and the colors of the second plate, and the request has its number

#### Scenario: Plates are not available

- **WHEN** the server does not give the plates
- **THEN** the person sees the reason and can still send the print without a plate

### Requirement: Slot for each color

The server SHALL select the slots until the person takes over.
Then each color of the plate SHALL have a slot before the app sends the print.

#### Scenario: Person takes over

- **WHEN** a person turns off the automatic selection
- **THEN** each color has the loaded slot with the same material and the nearest color, or no slot when no material fits

#### Scenario: Color without a slot

- **WHEN** one color has no slot
- **THEN** the app does not send the print

#### Scenario: Slots of one color at a time

- **WHEN** a person selects a slot, and a different color has no slot
- **THEN** the screen shows the slots of that color next

#### Scenario: Request

- **WHEN** the plate uses the filaments 1 and 3, and the person selects the trays 0 and 1
- **THEN** the request has the mapping `[0, -1, 1]`

#### Scenario: Two nozzles

- **WHEN** a color needs one nozzle, and an AMS feeds only the other nozzle
- **THEN** the slots of this AMS are not in the choice

#### Scenario: Different printer

- **WHEN** the person selects a different printer
- **THEN** the app fills in the slots of this printer again

### Requirement: Copies and start

The app SHALL send the number of copies, from 1 to 99.
The app SHALL offer three starts: when the printer is free, at a time, and after a tap in the queue.

#### Scenario: Time

- **WHEN** a person selects a time tomorrow
- **THEN** the request has this time with its time zone, and the queue shows it

#### Scenario: Time in the past

- **WHEN** the selected time is in the past at the confirmation
- **THEN** the app sends nothing and asks for a later time

#### Scenario: First time

- **WHEN** a person selects the start at a time
- **THEN** the screen offers the next 23:00 and the next 07:00, and the earlier one is selected

### Requirement: Result before the confirmation

The screen SHALL always show the main button.
Next to the button, it SHALL show the plate, the printer, the time and the weight of all copies, and the start.

#### Scenario: Three copies

- **WHEN** a person sets three copies
- **THEN** the time and the weight near the button are for three copies

#### Scenario: Reason of a blocked print

- **WHEN** a color has no slot
- **THEN** the reason is near the button, and a tap on it shows the slots of this color

#### Scenario: No answer of the server

- **WHEN** the server does not answer after the confirmation
- **THEN** the screen stays, and it asks the person to look at the queue before a second try

### Requirement: Print options

The app SHALL show the timelapse, the bed levelling, the flow calibration, the vibration calibration and the check of the first layer.
It SHALL show the calibration of the nozzle offset only for a printer with two nozzles.
It SHALL send only the options that the person changed.
Each option SHALL start with the value "As on the server", and the person SHALL be able to go back to it.

#### Scenario: Unchanged options

- **WHEN** a person changes only the timelapse
- **THEN** the request has the timelapse and no other option
