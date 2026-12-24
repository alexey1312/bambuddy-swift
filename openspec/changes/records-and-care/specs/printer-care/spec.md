## ADDED Requirements

### Requirement: Maintenance
The screen of a printer SHALL show the tasks that are due first, and a person SHALL mark a task as done.

#### Scenario: Done
- **WHEN** the person confirms that a task is done
- **THEN** its counter starts again

### Requirement: Smart plug
A person SHALL switch the plug of a printer.

#### Scenario: During a print
- **WHEN** the printer prints or pauses
- **THEN** the app does not switch the power off

#### Scenario: Off
- **WHEN** the person switches the plug off and does not confirm
- **THEN** the app sends no command

#### Scenario: Printer without power
- **WHEN** the printer is offline and has a plug
- **THEN** the person can switch the plug on

#### Scenario: No plug or no permission
- **WHEN** the server has no plug for the printer or refuses the request
- **THEN** the screen shows no plug and no error
