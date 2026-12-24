## ADDED Requirements

### Requirement: Changes of a form
The form of a spool SHALL NOT lose a change without a question.

#### Scenario: Swipe
- **WHEN** a person changes a value and swipes the form down
- **THEN** the form stays open with the change

#### Scenario: Cancel
- **WHEN** a person changes a value and selects "Cancel"
- **THEN** the app asks, and it closes the form only after "Discard the changes"

#### Scenario: Back on Android
- **WHEN** a person changes a value, goes back and selects "Continue editing"
- **THEN** the form opens again with the change

#### Scenario: No change
- **WHEN** the form has no change
- **THEN** it closes without a question

### Requirement: One list of filament that ends soon
The list "Ends soon" SHALL have the spools of the forecast and the almost empty spools, each with its reason.

#### Scenario: Forecast
- **WHEN** the forecast says that a filament lasts 5 days
- **THEN** its spools are in the list with "Enough for 5 d"

#### Scenario: Almost empty
- **WHEN** a spool is below the limit and the forecast does not know it
- **THEN** it is in the list with "Low"

### Requirement: Dates in the language of the texts
The app SHALL write dates in the language of its texts.

#### Scenario: Language of one app on Android
- **WHEN** the device is English and Android has Russian only for this app
- **THEN** the texts and the dates are Russian
