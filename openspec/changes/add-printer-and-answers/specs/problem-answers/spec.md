## ADDED Requirements

### Requirement: Answer to a problem
The page of a printer SHALL show a button for each answer that the server gives for a problem and that the app knows.
The app SHALL send the full code of the problem, the answer and the job of this problem.

#### Scenario: Problem is solved
- **WHEN** a paused print has a problem with the answer to continue, and the person selects it
- **THEN** the server gets this answer, and the button shows that the command is in progress
- **AND** the button is gone when the problem is gone or the print continues

#### Scenario: Unknown answer
- **WHEN** the server gives an answer that the app does not know
- **THEN** the app shows the problem without a button for this answer

#### Scenario: Answer without a command
- **WHEN** the only answer belongs to the display of the printer
- **THEN** the app tells the person to look at the display and shows no button that does nothing

#### Scenario: Camera
- **WHEN** the server gives the answer to look at the camera
- **THEN** the app opens its camera and sends no command

#### Scenario: Problem without a full code
- **WHEN** the server gives no full code of 8 or 16 hexadecimal digits
- **THEN** the app shows no answer for this problem

#### Scenario: API key with printer control
- **WHEN** the API key may control a printer
- **THEN** the answers are available

### Requirement: Question before a risk
The app SHALL ask before it stops a print, ignores a problem, continues with a defect,
ends a filament change or switches off the sound of a fire alarm.

#### Scenario: Ignore
- **WHEN** the person selects "Ignore and continue" and cancels the question
- **THEN** the app sends no command

#### Scenario: Problem changes during the question
- **WHEN** the problem is gone or the job is different before the person confirms
- **THEN** the app closes the question and sends no command

### Requirement: Printer does not confirm
The app SHALL tell the person when the printer does not confirm an answer.

#### Scenario: Answer 502
- **WHEN** the server says that the printer did not answer
- **THEN** the app reads the status one time
- **AND** it shows a message if the problem is still there
- **AND** it does not send the answer again by itself

### Requirement: Hide a message
"Hide these messages" SHALL stay available next to the answers and SHALL NOT continue a print.

#### Scenario: Problem with an answer
- **WHEN** a paused print has a problem with answers and the person hides the messages
- **THEN** the print stays paused
