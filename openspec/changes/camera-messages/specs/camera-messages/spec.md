## ADDED Requirements

### Requirement: Picture of the camera in a message
A message about a print SHALL have a picture of the camera when the phone gets one from the server.
The picture SHALL go from the server of the person to the phone, and to no other service.

#### Scenario: Server answers
- **WHEN** a message about a printer comes and the camera gives a picture
- **THEN** the message has the picture and the same text

#### Scenario: No answer
- **WHEN** the server does not answer
- **THEN** the message comes with its text, without a picture and without buttons

#### Scenario: Slow camera
- **WHEN** the camera does not give a picture in 20 seconds
- **THEN** the message comes with its text and its buttons

#### Scenario: Message without a printer
- **WHEN** a test message comes
- **THEN** the app asks the server for nothing

### Requirement: Buttons of a message
A message SHALL have only the buttons that are possible in the state of the printer.

#### Scenario: Print runs
- **WHEN** the printer prints
- **THEN** the message has "Pause" and "Stop"

#### Scenario: Print is paused
- **WHEN** the print is paused
- **THEN** the message has "Resume" and "Stop"

#### Scenario: Print ended
- **WHEN** the print is ready or failed
- **THEN** the message has no buttons

#### Scenario: Pause
- **WHEN** a person selects "Pause"
- **THEN** the print is paused, and the app does not open

#### Scenario: Pause without an answer
- **WHEN** a person selects "Pause" and the server does not answer
- **THEN** a message says that the command did not work, and it has the reason

#### Scenario: Stop
- **WHEN** a person selects "Stop"
- **THEN** the app opens the printer with the question about the stop, and the print continues until the answer
