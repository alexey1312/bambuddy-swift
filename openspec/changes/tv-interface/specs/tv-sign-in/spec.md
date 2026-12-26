## ADDED Requirements

### Requirement: A code that stays valid
The Apple TV SHALL keep its code while the connection screen is open.

#### Scenario: Interruption
- **WHEN** the app becomes inactive or goes to the background and comes back
- **THEN** the code from before the interruption still works

#### Scenario: Interruption during the check
- **WHEN** the app stops to listen while it checks the server
- **THEN** the phone does not get the answer "accepted"

### Requirement: Several tries
The Apple TV SHALL try a server that gives no answer three times before it answers "unreachable".

#### Scenario: Slow start of a tunnel
- **WHEN** the first request fails and the second one passes
- **THEN** the phone gets the answer "accepted" for its first try

#### Scenario: Refused sign-in
- **WHEN** the server refuses the sign-in
- **THEN** the Apple TV answers immediately

#### Scenario: Check is visible
- **WHEN** the Apple TV checks the server
- **THEN** its screen says so

### Requirement: Address only when it is necessary
The phone SHALL ask for a different address only after the Apple TV did not reach the server.

#### Scenario: Address of Tailscale
- **WHEN** the phone uses an address of Tailscale
- **THEN** it shows no warning and sends this address

#### Scenario: Unreachable
- **WHEN** the Apple TV does not reach the address
- **THEN** the phone shows the address field, and it stays visible while the user types

### Requirement: Permission for the local network
The phone SHALL NOT count the time of the permission question as a missing answer.

#### Scenario: Question of the system
- **WHEN** the system asks for the permission and the user permits it
- **THEN** the sign-in continues without a second try

#### Scenario: No permission
- **WHEN** the phone has no permission for the local network
- **THEN** the app says where to switch it on
