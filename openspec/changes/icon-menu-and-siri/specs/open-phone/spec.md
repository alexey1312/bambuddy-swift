## ADDED Requirements

### Requirement: Problem on an open phone
The controls of a printer SHALL NOT cover a problem that has its own buttons.

#### Scenario: Filament ended
- **WHEN** a print has a pause because the filament ended
- **THEN** each button of the problem is visible, and the controls are below the problem

### Requirement: Words on an open phone
The word of a control SHALL stay in one line, except with an accessibility text size.

#### Scenario: Long word
- **WHEN** the language is Russian and the page has half of the screen
- **THEN** the word of the button "Resume" has no hyphen

### Requirement: Title next to a list
A list next to its page SHALL have the title of the section.

#### Scenario: Two printers
- **WHEN** an open phone shows the list and one printer
- **THEN** the title is the name of the section or of the server, not the name of the printer
