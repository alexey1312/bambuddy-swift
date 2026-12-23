## ADDED Requirements

### Requirement: Languages
The app SHALL have English and Russian texts and SHALL follow the language of the system.
A text that a user sees SHALL come from the string catalog.

#### Scenario: Missing translation
- **WHEN** a key has no Russian text
- **THEN** the lint command fails

### Requirement: Accessibility
Each control SHALL have a name for the screen reader.
Text SHALL have a contrast of 4.5:1 or more, and a control border or symbol 3:1 or more, in light and dark mode.
The app SHALL show a state with a symbol and a word, not only with a color.

#### Scenario: Large text (a person checks the screenshots)
- **WHEN** the user selects the largest accessibility text size
- **THEN** no control is outside the screen and no text covers a different text

#### Scenario: Reduced motion
- **WHEN** the user selects reduced motion
- **THEN** the print picture, the spool and the first screen show their last state without motion

### Requirement: Motion shows the print
The object that prints SHALL be the part of the screen with continuous motion.
Continuous motion SHALL run only while the printer prints, except on the first screen.
All other motion SHALL answer an action of the user or a change of the printer.

#### Scenario: Pause
- **WHEN** the printer pauses
- **THEN** the point on the last layer, the spool and the light of the filament stop

#### Scenario: First screen
- **WHEN** the user opens the app without a server
- **THEN** a vase prints layer by layer three times, and the last vase stays

#### Scenario: New layer
- **WHEN** the server reports a new layer
- **THEN** the picture fills to the new progress, and no timer changes it between the reports

### Requirement: Design tokens
Views SHALL use the colors, spaces and radii of the design system.
A test SHALL verify the contrast of each text pair of the design system.

#### Scenario: Color pair with low contrast
- **WHEN** a token change makes a text pair lower than 4.5:1
- **THEN** the token test fails

### Requirement: No tracking
The app SHALL send requests only to the server that the user entered.
The app SHALL contain no analytics and no advertising.

#### Scenario: Normal use
- **WHEN** a behavior test opens all sections with a transport that records the requests
- **THEN** all recorded requests go to the host of the server
