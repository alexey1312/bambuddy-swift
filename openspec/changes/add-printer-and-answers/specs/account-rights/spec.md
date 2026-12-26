## ADDED Requirements

### Requirement: Rights of the credential
The app SHALL read the rights of the account or the API key after the connection and when it opens a function that needs a right.
A server without a sign-in permits each function.
The app SHALL NOT store the rights on the device.

#### Scenario: Server without a sign-in
- **WHEN** the server has no sign-in
- **THEN** the app offers each function and does not ask for the rights

#### Scenario: Rights are not known
- **WHEN** the server gives no list of rights
- **THEN** the app offers the function, and an answer 403 shows the page about the missing right

#### Scenario: New right
- **WHEN** the administrator gives the account a right and the person opens the function again
- **THEN** the function is available without a new sign-in

### Requirement: Function that an API key cannot use
The app SHALL show such a function and SHALL explain why it is not available.

#### Scenario: API key
- **WHEN** a person with an API key selects "Add printer"
- **THEN** the app says that the server does not permit this with an API key
- **AND** it offers a sign-in with an account and the web page of the server
- **AND** it sends no request to search for or to create a printer

#### Scenario: Account without the right
- **WHEN** a person with an account without the right selects "Add printer"
- **THEN** the app says that the administrator of the server can give this right

### Requirement: Remembered account next to an API key
A person with an API key SHALL sign in with an account one time, with an authenticator code when the server asks for it.
The app SHALL keep the user name and the session of the account in the protected storage of the platform.
The app SHALL NOT store the password, and it SHALL NOT log the account.
The app SHALL use the account only for requests that the API key cannot do.

#### Scenario: Second printer
- **WHEN** the person signed in to add a printer and adds a second one after a restart of the app
- **THEN** the form opens without a new sign-in

#### Scenario: Other requests
- **WHEN** the app has an API key and a remembered account
- **THEN** the list, the control of a printer, the widgets and the watch use the API key

#### Scenario: Session of the account ends
- **WHEN** the server refuses the session of the account with the answer 401
- **THEN** the app asks for the password and shows the user name
- **AND** the connection with the API key stays

#### Scenario: Sign-in is cancelled
- **WHEN** the person cancels the sign-in
- **THEN** the connection with the API key stays, and the app stores no account

#### Scenario: This account has no right
- **WHEN** the account also has no right for the function
- **THEN** the app says so and does not remember this account

#### Scenario: Forget the account
- **WHEN** the person selects "Forget this account" or disconnects from the server
- **THEN** the app ends the session on the server and removes the account from the device

#### Scenario: Connection with an account
- **WHEN** the app is connected with an account that has the right
- **THEN** the function opens without a second sign-in

### Requirement: Lock of the account
A person SHALL switch on a question for Face ID, Touch ID or the device code before the app uses the remembered account.
The switch SHALL be off at the start.

#### Scenario: Question is refused
- **WHEN** the switch is on and the person does not pass the question
- **THEN** the app sends no request with the account, and all other functions work

#### Scenario: Device without a lock
- **WHEN** the device has no Face ID, no Touch ID and no code
- **THEN** the app does not offer the switch
