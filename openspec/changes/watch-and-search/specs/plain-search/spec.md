## ADDED Requirements

### Requirement: Search with a sentence
The app SHALL find old prints by material, color, time, result, date and favorite mark in one text.

#### Scenario: Sentence
- **WHEN** a person writes "blue PETG parts under 2 hours"
- **THEN** the list has only blue PETG prints with a time of 2 hours or less
- **AND** the screen shows the three parts, and a tap removes one of them

#### Scenario: Name of a model
- **WHEN** the text has no such condition
- **THEN** the server searches for the text, as before

#### Scenario: Large history
- **WHEN** the history has more than 1000 prints
- **THEN** the app looks at the newest 1000 and says so

### Requirement: Help of the language model
The app SHALL use only a language model on the device, and the search SHALL work without one.

#### Scenario: Described color
- **WHEN** a person writes "the color of the sea" and the device has a model
- **THEN** the model selects the nearest color, and the rules read all other conditions

#### Scenario: Sentence without a color
- **WHEN** the text describes no color
- **THEN** the app does not ask the model, because the model invents conditions
