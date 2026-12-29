## ADDED Requirements

### Requirement: Files and folders
The section "Models" SHALL show the folders and the files of the library, with the newest file first.

#### Scenario: Folder
- **WHEN** the person opens a folder
- **THEN** the app shows its folders and its files, and a way back

#### Scenario: Search
- **WHEN** the person writes a part of a name
- **THEN** the app shows the matching files of all folders

### Requirement: From a file to the queue
A sliced file SHALL go to the queue of a printer that the person selects.
A file that is not sliced SHALL offer "Slice" and no queue.

#### Scenario: Printer of the same model
- **WHEN** the file is sliced for the model of one printer
- **THEN** this printer is selected

#### Scenario: Add to the queue
- **WHEN** the person confirms
- **THEN** the server adds the file for this printer and the app shows a confirmation

#### Scenario: Refusal
- **WHEN** the server refuses the file
- **THEN** the app shows the reason

#### Scenario: Slice
- **WHEN** the person selects "Slice" for a 3MF file
- **THEN** the card with the slicer settings opens for this file

### Requirement: Move to the trash
The app SHALL ask for a confirmation before it moves a file to the trash of the server.
It SHALL NOT offer this for a file of an external folder: such a file does not go to the trash.

#### Scenario: Confirmed
- **WHEN** the person confirms
- **THEN** the file is gone from the list

#### Scenario: A different file is open at the answer
- **WHEN** the person confirms and opens a different file before the server answers
- **THEN** the different file stays open and stays in the list, and the list shows an error of the removal
