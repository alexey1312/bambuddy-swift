## ADDED Requirements

### Requirement: Selection of the language
The settings SHALL offer the language of the system, English, Russian and Kazakh.
The app SHALL use the selected language for texts, dates and numbers immediately.

#### Scenario: Selection
- **WHEN** the person selects a language
- **THEN** all visible texts change without a restart

#### Scenario: After a sign-out
- **WHEN** the person selects a language, disconnects and starts the app again
- **THEN** the app has the selected language
