## ADDED Requirements

### Requirement: Sign-in with a phone
The Apple TV app SHALL accept a connection from an iPhone or iPad that read its QR code.

#### Scenario: The phone is connected
- **WHEN** the user reads the code with the camera and confirms in the app
- **THEN** the Apple TV opens the printers of the same server

#### Scenario: The phone has no server
- **WHEN** the app on the phone has no connection or shows the demo
- **THEN** the app asks the user to connect the phone first, and sends nothing

#### Scenario: The Apple TV does not reach the server
- **WHEN** the address of the phone does not work on the Apple TV
- **THEN** the Apple TV keeps its screen, and the phone shows the reason and lets the user change the address

### Requirement: Protection of the sign-in
The app SHALL send the sign-in only after a confirmation, and only encrypted for the device with the code.

#### Scenario: Confirmation
- **WHEN** the app opens from a code
- **THEN** it shows the number that is also on the Apple TV, and it sends nothing before the user confirms

#### Scenario: A different receiver
- **WHEN** a device without the key of the code receives the data
- **THEN** it cannot read the data, and the phone shows an error

#### Scenario: An address on the internet
- **WHEN** a link has an address outside the home network
- **THEN** the app ignores the link

### Requirement: Sign-out on the Apple TV
The Apple TV SHALL NOT end the session of the phone.

#### Scenario: Disconnect
- **WHEN** the user disconnects the Apple TV
- **THEN** the phone stays connected
