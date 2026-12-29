## ADDED Requirements

### Requirement: List of tasks
The section "Queue" SHALL show what the waiting prints need from a person, grouped by printer.

#### Scenario: Tasks
- **WHEN** the server reports tasks
- **THEN** each one has a title, the cause and the prints that wait for it

#### Scenario: No task
- **WHEN** the server reports no task, or the server does not have the list
- **THEN** the section shows only the queue

#### Scenario: Print for a model
- **WHEN** a task belongs to a model and not to one printer
- **THEN** the group has the name of the model

### Requirement: Filament of a task
A task about filament SHALL name the material, the color and the amount.

#### Scenario: Short spool
- **WHEN** a loaded spool has too little for the print
- **THEN** the task names the slot, what is left and what the print needs

#### Scenario: Not in stock
- **WHEN** no spool of the inventory has this filament
- **THEN** the task says so

### Requirement: Action of a task
The app SHALL offer a button only for a task that it can finish or show.

#### Scenario: Clear plate
- **WHEN** a person says that the plate is clear
- **THEN** the app asks one time, tells the server, and reads the list again

#### Scenario: Last print failed
- **WHEN** a person continues the queue after a failed print
- **THEN** the app asks one time, and the server continues with each printer of the model

#### Scenario: Failed command
- **WHEN** the server refuses a command
- **THEN** the task stays, and the app shows the reason

#### Scenario: Two commands
- **WHEN** one command fails and a different one succeeds
- **THEN** the error of the first command stays until the person closes it or starts a new command
