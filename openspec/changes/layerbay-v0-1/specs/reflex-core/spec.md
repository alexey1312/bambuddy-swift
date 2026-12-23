## ADDED Requirements

### Requirement: Core without UI
The core SHALL contain all screen logic, navigation and data access.
The core SHALL NOT import SwiftUI, UIKit, AppKit, Combine, Observation or Skip.

#### Scenario: Import check
- **WHEN** a core file imports a forbidden module
- **THEN** the lint command fails

#### Scenario: Linux build
- **WHEN** CI builds and tests the core on Linux
- **THEN** all core tests pass

### Requirement: One writer of the state
A screen model SHALL change its state only in its `update` function.
A view SHALL read `state` and SHALL call only `send`.

#### Scenario: Action from a view
- **WHEN** a view sends an action
- **THEN** the model calls `update` one time and publishes the new state one time
- **AND** each later message of an effect is a separate update

### Requirement: Introspection
Each screen model SHALL have a node with a name, the state as JSON, the actions and the child in focus.
A node SHALL call only `send` and SHALL contain no logic.
A node SHALL NOT show a password, a token or an API key.

#### Scenario: Focused screen
- **WHEN** a tool asks for the focused screen
- **THEN** the answer has the state and the actions of the deepest visible screen

#### Scenario: Password on the sign-in screen
- **WHEN** the user entered a password
- **THEN** the node shows only that the password field is not empty

### Requirement: Command-line host
The `reflex` tool SHALL serve the app without UI, print the focused screen and send actions to it.
The tool SHALL listen on a Unix socket or on 127.0.0.1 only.

#### Scenario: Operation without a simulator
- **WHEN** a developer runs `reflex do openPrinter '{"id":1}'` and then `reflex ls`
- **THEN** the tool prints the printer detail screen

### Requirement: No introspection in a Release app
A Release build SHALL NOT contain the introspection server.

#### Scenario: Release build
- **WHEN** CI builds the app in the Release configuration
- **THEN** the binary has no symbol of the introspection server

### Requirement: Behavior tests
Behavior tests SHALL use the real models and SHALL replace only the network, the storage and the clock.
A test that tries a real network request SHALL fail.

#### Scenario: Live update test
- **WHEN** the simulated server sends a status message
- **THEN** the test reads the new state from the focused node
