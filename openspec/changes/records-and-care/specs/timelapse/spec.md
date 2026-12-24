## ADDED Requirements

### Requirement: Timelapse
The app SHALL play the timelapse of an old print.

#### Scenario: Account
- **WHEN** the person uses an account
- **THEN** the player gets a media token and not the token of the session

#### Scenario: No timelapse
- **WHEN** a print has no timelapse
- **THEN** the app shows no button for it
