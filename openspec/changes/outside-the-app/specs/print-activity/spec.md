## ADDED Requirements

### Requirement: Activity of a print
The iPhone SHALL show an activity for each active print while the user permits it.

#### Scenario: Small change
- **WHEN** the progress stays in the same percent and the end moves by less than two minutes
- **THEN** the app does not update the activity

#### Scenario: End
- **WHEN** the print ends
- **THEN** the activity shows the result and disappears later

#### Scenario: Sign-out
- **WHEN** the user disconnects the server
- **THEN** all activities disappear
