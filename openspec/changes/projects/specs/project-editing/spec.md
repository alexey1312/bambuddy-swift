## ADDED Requirements

### Requirement: Make and change a project
A person SHALL make a project with a name and SHALL change all its values in one form.
The app SHALL send only the changed values.

#### Scenario: New project
- **WHEN** the person enters only a name and saves
- **THEN** the server gets a new project, and the app opens it

#### Scenario: Only the date
- **WHEN** the person changes only the date
- **THEN** the request has no other value

#### Scenario: Value is removed
- **WHEN** the person removes the date, the tags, the budget or the link
- **THEN** the server gets an empty value for it

#### Scenario: Goal that stays
- **WHEN** the person removes a goal that the server cannot remove
- **THEN** the form says so and keeps the old number

#### Scenario: Link
- **WHEN** the link does not start with `http://` or `https://`
- **THEN** the form shows an error near the field and sends nothing

#### Scenario: Refused
- **WHEN** the server refuses the change
- **THEN** the form stays open with its values and shows the reason

### Requirement: End of a project
A person SHALL complete, archive and open a project again, and SHALL delete it after a confirmation.

#### Scenario: Delete
- **WHEN** the person confirms the question
- **THEN** the project is gone, and its prints and files stay
- **AND** its sub-projects belong to the parent of the deleted project

#### Scenario: Not confirmed
- **WHEN** the person cancels the question
- **THEN** the app sends no request

### Requirement: Sub-projects
A project SHALL show its sub-projects with their progress. A person SHALL select a parent for a project.

#### Scenario: Circle
- **WHEN** the person selects a parent
- **THEN** the list does not have the project and the projects below it

### Requirement: Change the list of parts
A person SHALL add, change and delete a part to get with its number, price, link and note.

#### Scenario: Costs
- **WHEN** the parts have a price
- **THEN** the project shows the sum next to the budget in the currency of the server

#### Scenario: Delete a part
- **WHEN** the person deletes a part and confirms
- **THEN** the part is gone from the list

### Requirement: Templates
A person SHALL make a template from a project and a project from a template.

#### Scenario: Use a template
- **WHEN** the person makes a project from a template
- **THEN** the new project has the parts of the template, and no part is there yet

#### Scenario: Template in the list
- **WHEN** the person opens the list of projects
- **THEN** the templates are in their own group and not between the projects
