## ADDED Requirements

### Requirement: Files and queue of a project
A project SHALL show the files of its folders and its items in the queue.
A person SHALL connect a folder of the library with a project and remove the connection.

#### Scenario: Item of the queue
- **WHEN** the person selects a project for an item of the queue
- **THEN** the project shows this item with its name

#### Scenario: Print a file
- **WHEN** the person opens a sliced file of a project
- **THEN** the file has the same functions as in the library

#### Scenario: No right for the library
- **WHEN** the credential may not change the library
- **THEN** the app shows the files and does not offer the connection

### Requirement: Picture of a project
A person SHALL select, replace and remove the picture of a project.

#### Scenario: Photo of a phone
- **WHEN** the photo has a format that the server does not accept
- **THEN** the app sends a JPEG copy without the place where the photo was made

### Requirement: Events of a project
A project SHALL show its events with the newest first, in the language of the app.

#### Scenario: Unknown event
- **WHEN** the server sends an event that the app does not know
- **THEN** the app shows the title of the server

### Requirement: Export and import
A person SHALL export a project with or without its models and SHALL import such a file.
The app SHALL delete its temporary copy.

#### Scenario: Import
- **WHEN** the person selects a ZIP or JSON file of a project
- **THEN** the app asks before the server makes a new project

#### Scenario: Other file
- **WHEN** the file is not from a project
- **THEN** the app shows the reason and makes no project

#### Scenario: Answer is lost
- **WHEN** the connection ends during an import
- **THEN** the app reads the projects before it offers a second try
