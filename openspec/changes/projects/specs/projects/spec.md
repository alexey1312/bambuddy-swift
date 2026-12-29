## ADDED Requirements

### Requirement: List of projects
The page "Projects" SHALL show the active projects first, with a picture, a name and the progress.

#### Scenario: Project without a goal
- **WHEN** a project has no goal for its prints or parts
- **THEN** the app shows the number of complete prints and no percentage

#### Scenario: No projects
- **WHEN** the server has no project
- **THEN** the page explains what a project is and offers "New project"

#### Scenario: Complete and archived
- **WHEN** the person selects "All"
- **THEN** the list also has the complete and the archived projects

### Requirement: Prints of a project
A project SHALL show its prints with the newest first. A print SHALL open in the page of the history.

#### Scenario: Many prints
- **WHEN** a project has more than 100 prints
- **THEN** the app loads the next part when the person asks for more

#### Scenario: Hidden prints
- **WHEN** the project counts more prints than the account may see
- **THEN** the app says that some prints are not visible for this account

### Requirement: Parts to get
A project SHALL show its list of parts with the number that is there and the number that is necessary.
A person SHALL change the number that is there.

#### Scenario: Some taps
- **WHEN** the person taps plus three times in one second
- **THEN** the row shows the new number at once, and the server gets one request with the complete number

#### Scenario: Lower limit
- **WHEN** the number is zero
- **THEN** the app does not offer minus

#### Scenario: Refused
- **WHEN** the server refuses the change
- **THEN** the row shows the number of the server and the app shows the reason

#### Scenario: Page closes early
- **WHEN** the person leaves the page directly after a tap
- **THEN** the app sends the change

#### Scenario: Link
- **WHEN** a part has a link that is not `http` or `https`
- **THEN** the app shows no button for it

#### Scenario: Refusal after the person left
- **WHEN** the server refuses a number after the person left the project
- **THEN** the list of the projects shows the reason

### Requirement: Print in a project
A person SHALL add an old print to a project and remove it from the project.

#### Scenario: Print is in a different project
- **WHEN** the person selects a new project for this print
- **THEN** the app names the old project and asks before the change

#### Scenario: No change on the server
- **WHEN** the server answers that it changed zero prints
- **THEN** the app says that the account may not change this print

### Requirement: Right to change
The app SHALL show projects without the right to change them.

#### Scenario: API key without the scope for projects
- **WHEN** the API key can only read
- **THEN** the numbers have no plus and no minus, and the app names the missing scope

#### Scenario: No right to read
- **WHEN** the server refuses the list
- **THEN** the page shows the reason, and the other pages of "Models" work
