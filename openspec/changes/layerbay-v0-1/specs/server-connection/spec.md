## ADDED Requirements

### Requirement: Server address
The app SHALL accept a server address with or without a scheme, a port and a path.
The app SHALL remove a final slash and a final `/api/v1` from the address.
Without a scheme, the app SHALL use `http` for a private address and `https` for all other names.
A private address is a name without a dot, a name in `.local`, `.lan` or `.home.arpa`,
a loopback, private or link-local IP address, or an address in `100.64.0.0/10`.

#### Scenario: Local address without a scheme
- **WHEN** the user enters `192.168.1.20:8000`
- **THEN** the app connects to `http://192.168.1.20:8000`

#### Scenario: Public name without a scheme
- **WHEN** the user enters `prints.example.com/bambuddy/`
- **THEN** the app connects to `https://prints.example.com/bambuddy`

#### Scenario: Text that is not an address
- **WHEN** the user enters `not an address`
- **THEN** the app shows an error near the address field
- **AND** the app sends no request

### Requirement: Sign-in method from the server
The app SHALL read `/auth/status` before it asks for credentials.
The app SHALL ask only for the credentials that the server needs.

#### Scenario: Server without authentication
- **WHEN** the server reports that authentication is off
- **THEN** the app opens the printer list and asks for no credentials

#### Scenario: Server with authentication
- **WHEN** the server reports that authentication is on
- **THEN** the app offers a user name with a password, and an API key

### Requirement: Password and authenticator code
The app SHALL sign in with a user name and a password.
If the server asks for a second factor, the app SHALL ask for a code before it opens the printer list.

#### Scenario: Correct password
- **WHEN** the server accepts the user name and the password
- **THEN** the app stores the session token and opens the printer list

#### Scenario: Second factor
- **WHEN** the server answers that it requires a second factor with the method `totp`
- **THEN** the app asks for an authenticator code
- **AND** the correct code opens the printer list

#### Scenario: Incorrect code
- **WHEN** the server refuses the code
- **THEN** the app shows the reason and accepts a different code without a new password

#### Scenario: Challenge cookie
- **WHEN** the sign-in answer sets the cookie `2fa_challenge`
- **THEN** the app sends this cookie with the code and keeps it only in memory

#### Scenario: Incorrect password
- **WHEN** the server refuses the credentials
- **THEN** the app shows the reason, keeps the user name and removes the password

### Requirement: API key
The app SHALL sign in with an API key and SHALL verify the key before it opens the printer list.

#### Scenario: Incorrect key
- **WHEN** the server refuses the key
- **THEN** the app shows an error and does not store the key

### Requirement: Storage of the session
The app SHALL store the address and the credential in the protected storage of the platform.
The app SHALL NOT store the password.
The app SHALL NOT write a password, a token, an API key or a server address in a log.

#### Scenario: Next start
- **WHEN** the user starts the app after a successful sign-in
- **THEN** the app opens the printer list without a new sign-in

#### Scenario: Sign out
- **WHEN** the user signs out
- **THEN** the app asks the server to end the session and does not wait for the answer
- **AND** the app removes the stored credential and opens the connection screen with the last address

### Requirement: Expired session
The app SHALL open the sign-in screen when the server refuses the stored credential with the answer 401.
The answer 401 to a sign-in request or to a camera request SHALL NOT end the session,
because these requests use a different secret.
A lack of a permission SHALL NOT end the session.

#### Scenario: Token is not valid
- **WHEN** a request with the stored credential gets the answer 401
- **THEN** the app removes the credential and asks the user to sign in again

#### Scenario: Permission is missing
- **WHEN** a command gets the answer 403
- **THEN** the app shows that the account has no permission and keeps the session
