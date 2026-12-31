## ADDED Requirements

### Requirement: Result of a slice
The app SHALL show the print time and the weight of the sliced file, and a way to this file in the library.

#### Scenario: Complete slice
- **WHEN** the slice ends and its screen is open
- **THEN** the screen shows the print time, the weight, "Print" and "Show in the library"

#### Scenario: Way to the library
- **WHEN** a person selects "Show in the library"
- **THEN** the screen closes, and the library shows the sliced file

#### Scenario: No details
- **WHEN** the server does not send the details of the sliced file
- **THEN** the slice is still complete, and the screen has no time and no weight

### Requirement: Slice without its screen
The app SHALL follow each slice job until its end while the app runs.

#### Scenario: Result after a close
- **WHEN** a person closes the screen and the slice ends
- **THEN** each section shows a note with the name, the time, the weight and "Show in the library"

#### Scenario: Error after a close
- **WHEN** a person closes the screen and the slice fails
- **THEN** each section shows a note with the reason

#### Scenario: Server ignores the profiles after the screen closes
- **WHEN** the slice ends after its screen closes, and the server used the settings of the file against the selection
- **THEN** the note also says this

#### Scenario: Same file again
- **WHEN** a person opens the file again while the server slices it
- **THEN** the screen shows the running job, and the server gets no second job

#### Scenario: Forgotten job
- **WHEN** the server does not know the job any more
- **THEN** the note tells the person to look in the library
