## ADDED Requirements

### Requirement: List of servers
The app SHALL keep each server with its sign-in in the protected storage of the device.

#### Scenario: Second server
- **WHEN** a person adds a server and signs in
- **THEN** the app opens it, and the first server stays in the list with its sign-in

#### Scenario: Update of the app
- **WHEN** a person has one server from an earlier version
- **THEN** the list has this server, and no new sign-in is necessary

#### Scenario: Demo
- **WHEN** a person starts the demo
- **THEN** the demo is not in the list, and the servers stay

### Requirement: Change of the server
The app SHALL open a server from the list without a new sign-in.

#### Scenario: Change
- **WHEN** a person selects a different server
- **THEN** the app shows its printers, and the widgets and the watch follow

#### Scenario: Ended session
- **WHEN** a person selects a server without a valid sign-in
- **THEN** the app asks for the sign-in, and a person can go back to a different server

#### Scenario: Old messages
- **WHEN** the server changes
- **THEN** the messages and the activities of the old server go away

#### Scenario: Messages without a delay
- **WHEN** these messages are on and the server changes
- **THEN** the old server stops them, and the new server starts them

### Requirement: Removal
A person SHALL be able to remove a server that is not open, after a question.

#### Scenario: Remove
- **WHEN** a person confirms the removal
- **THEN** the app ends its session on this server and forgets the server

#### Scenario: Disconnect
- **WHEN** a person disconnects from the open server
- **THEN** the app forgets it and offers the other servers
