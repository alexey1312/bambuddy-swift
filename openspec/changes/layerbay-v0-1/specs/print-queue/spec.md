## ADDED Requirements

### Requirement: Queue list
The app SHALL show the items that wait or print, in the order of the server, with printer, time, filament and the reason for a wait.

#### Scenario: Item waits for filament
- **WHEN** an item has not enough filament
- **THEN** the item shows this with a symbol and a text

### Requirement: Fresh queue
The app SHALL read the queue when the section opens, after each command, after a queue or print message on the WebSocket,
and each 30 seconds while the section is visible.
The app SHALL show the wait reason of the server without a translation, because the server gives it as text.

#### Scenario: Print starts
- **WHEN** the server sends the message `print_start` while the queue is visible
- **THEN** the app reads the queue again

### Requirement: Start an item
The app SHALL start an item that waits for a manual start.

#### Scenario: Manual start
- **WHEN** the user starts an item that waits for a manual start
- **THEN** the app sends the start command and reads the queue again

#### Scenario: Not enough filament
- **WHEN** the server refuses the start because of the filament
- **THEN** the app shows the reason and does not start the item
- **AND** the app does not offer to skip the check of the filament

### Requirement: Order of the queue
The app SHALL move an item that waits and SHALL send the new order of all items that wait.
The app SHALL read the queue again after the answer, because the server ignores an item that started in the meantime.

#### Scenario: Server refuses the order
- **WHEN** the server refuses the new order with the answer 403
- **THEN** the app shows the error and the order of the server

### Requirement: Remove an item
The app SHALL ask for a confirmation before it removes an item.
The app SHALL NOT remove an item that prints.

#### Scenario: Remove
- **WHEN** the user confirms the removal of an item that waits
- **THEN** the app deletes the item on the server and the item is not in the list
