## ADDED Requirements

### Requirement: Device in the app
The Android app SHALL reach a server in a Tailscale or Headscale network without a VPN of the system.

#### Scenario: Sign-in
- **WHEN** a person selects the connection through Tailscale for an address of the network
- **THEN** the browser opens the page of the sign-in, and the app connects after it

#### Scenario: New start
- **WHEN** the app starts again after a sign-in
- **THEN** the requests to the server go through the network without a new sign-in

#### Scenario: Other server
- **WHEN** the open server is not in the network
- **THEN** its requests do not need the device

#### Scenario: End
- **WHEN** a person disconnects the app from the network
- **THEN** the app deletes the keys of the device

### Requirement: Build without the library
The Android app SHALL build and work without the library of Tailscale.

#### Scenario: No library
- **WHEN** the APK has no library
- **THEN** the app shows no controls for Tailscale
