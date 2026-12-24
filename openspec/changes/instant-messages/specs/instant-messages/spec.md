## ADDED Requirements

### Requirement: Setup in the app
A person SHALL switch the messages without a delay on and off in the settings of the app.

#### Scenario: On
- **WHEN** the person switches them on
- **THEN** the service knows the phone, Bambuddy has a webhook, and a test message arrives

#### Scenario: Open app
- **WHEN** a message arrives while the app is open
- **THEN** the phone shows it

#### Scenario: Failed test message
- **WHEN** Apple or the service refuses the test message
- **THEN** the switch stays off and the app shows the reason

#### Scenario: No permission on the server
- **WHEN** Bambuddy refuses the webhook
- **THEN** the switch stays off, the app shows the reason, and the service forgets the phone

#### Scenario: Off or sign-out
- **WHEN** the person switches the messages off or disconnects the server
- **THEN** the webhook and the phone are removed

### Requirement: Events
The service SHALL send a message for a finished, failed or paused print and for a problem of a printer.

#### Scenario: Language
- **WHEN** the app has the language Russian
- **THEN** the message is in Russian

#### Scenario: Activity
- **WHEN** a print starts while the app is closed
- **THEN** the phone shows an activity

### Requirement: Small steps
The optional helper SHALL send the progress in steps of 5 percent through Bambuddy.

#### Scenario: Step
- **WHEN** a print goes from 34 to 35 percent
- **THEN** the activity shows 35 percent, and no message arrives

#### Scenario: Different channel
- **WHEN** a different channel of Bambuddy takes messages of connected apps
- **THEN** the helper sends nothing and names this channel in its log

### Requirement: Privacy
The service SHALL NOT store or log the name of a print or a printer.

#### Scenario: Stored data
- **WHEN** a phone got an event
- **THEN** the storage of the service has no name and no secret in clear text

### Requirement: Protection
The service SHALL limit the requests of each phone and the new phones of each address.

#### Scenario: Wrong secret
- **WHEN** a request has a wrong secret
- **THEN** the service refuses it and sends nothing
