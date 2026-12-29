## ADDED Requirements

### Requirement: File from the device
A person SHALL send one 3MF, STL or STEP file from the device to the open folder of the library.
The app SHALL show the name and the size before the start and the progress during the upload.

#### Scenario: Upload
- **WHEN** the person selects a file and starts the upload
- **THEN** the library shows the file in the open folder
- **AND** a sliced file offers the queue, and a different file offers "Slice"

#### Scenario: Open with Layerbay
- **WHEN** the person opens a 3MF file with the app
- **THEN** the library opens with this file and waits for the start by the person

#### Scenario: No sign-in
- **WHEN** the app has no connection to a server and the person opens a file with it
- **THEN** the app shows the connection screen first and keeps the selection until the sign-in

#### Scenario: Same content
- **WHEN** the library has a file with the same content
- **THEN** the app says so after the upload and offers to open the first file

### Requirement: File that the server refuses
The app SHALL check the type and the name before it sends a file.

#### Scenario: Plain G-code
- **WHEN** the file ends with `.gcode` and not with `.gcode.3mf`
- **THEN** the app explains that the printer needs a sliced 3MF file and sends nothing

#### Scenario: Damaged 3MF
- **WHEN** a 3MF file is not a ZIP file
- **THEN** the app says that the file is damaged and sends nothing

#### Scenario: Name
- **WHEN** the name has a character that the server does not accept
- **THEN** the app suggests a corrected name

#### Scenario: Folder without write access
- **WHEN** the open folder belongs to an external disk that is read-only
- **THEN** the app shows the reason and lets the person select a different folder

#### Scenario: File is too large
- **WHEN** the answer has the status 413
- **THEN** the app says that the server or a proxy before it has a lower size limit

### Requirement: Interrupted upload
The app SHALL NOT send a file two times without the person.

#### Scenario: Cancel
- **WHEN** the person cancels the upload
- **THEN** the app stops the transfer and deletes its temporary copy

#### Scenario: Answer is lost
- **WHEN** the connection ends after the last part
- **THEN** the app looks for the file in the folder before it offers a second try

#### Scenario: Stop after the last part
- **WHEN** the person stops the upload after the server got the last part
- **THEN** the app looks for the file in the folder before it offers a second try

### Requirement: Privacy of a file
The app SHALL send the file only to the connected server.
It SHALL NOT log the path or the name of the file, and it SHALL delete its temporary copy.

#### Scenario: App ended during an upload
- **WHEN** the app starts after an interrupted upload
- **THEN** it deletes the temporary copy
