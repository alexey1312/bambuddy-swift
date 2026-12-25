## ADDED Requirements

### Requirement: Sign-in to Tailscale

The app SHALL offer the sign-in to Tailscale only for an address of a Tailscale network.
The app SHALL open the page of the sign-in in the browser one time.

#### Scenario: The address is in a Tailscale network

- **WHEN** the user enters an address that ends in `.ts.net`
- **THEN** the connection screen shows "Connect through Tailscale"

#### Scenario: The sign-in is complete

- **WHEN** the user completes the sign-in in the browser
- **THEN** the app connects to the server without a second tap

### Requirement: Limits of the connection

The app SHALL send only the requests to an address of Tailscale through this connection.

#### Scenario: A server in the home network

- **WHEN** the address of the server is `192.168.1.20`
- **THEN** the app connects to it directly

### Requirement: End of the connection

The app SHALL delete the keys of the device when the user leaves the Tailscale network.

#### Scenario: The user leaves

- **WHEN** the user selects "Leave the Tailscale network"
- **THEN** the app removes its device from the network and deletes the saved keys
