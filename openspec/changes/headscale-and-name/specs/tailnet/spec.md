## ADDED Requirements

### Requirement: Own control server
The app SHALL use the control server of the user when the user enters its address.

#### Scenario: Sign-in through Headscale
- **WHEN** the user enters the address of a Headscale server and selects "Connect through Tailscale"
- **THEN** the app opens the page of this server for the sign-in

#### Scenario: The address is not correct
- **WHEN** the text is not an address
- **THEN** the app shows an error and starts no connection

### Requirement: Servers with other names
The app SHALL send the requests to a server with a different name through the network only after the user connects to it there.

#### Scenario: The name gives no answer
- **WHEN** a server name without `.ts.net` gives no answer
- **THEN** the connection screen offers "Connect through Tailscale"
