## ADDED Requirements

### Requirement: Printers outside the app
A widget SHALL show the printers in the order of the app: first those that need the user, then those that print.

#### Scenario: Active print
- **WHEN** a printer prints
- **THEN** the widget shows its picture, its progress and its end time

#### Scenario: No server
- **WHEN** the app has no session
- **THEN** the widget asks the user to open the app

#### Scenario: No answer
- **WHEN** the server does not answer
- **THEN** the widget says so and tries again later

### Requirement: Way to the printer
A tap on a widget, an activity or a message SHALL open the printer.

#### Scenario: Start with a link
- **WHEN** the link comes before the printers are loaded
- **THEN** the app opens the printer after it is loaded
