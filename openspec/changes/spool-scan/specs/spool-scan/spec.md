## ADDED Requirements

### Requirement: Spool by a QR code
The app SHALL find a spool by the QR code of a label from the server.

#### Scenario: Known spool
- **WHEN** the camera reads the code of a spool that is in the inventory
- **THEN** the app shows the spool, what is left and its place

#### Scenario: Label with a different address
- **WHEN** the address of the code is not the address of the open server
- **THEN** the app shows the spool with this number and the address of the label

#### Scenario: Removed spool
- **WHEN** the code has a number that the inventory does not have
- **THEN** the app says that the server has no such spool

#### Scenario: Different code
- **WHEN** the camera reads a code that is not from a label
- **THEN** the scanner says so and continues

### Requirement: Spool by an NFC tag
The app SHALL find a spool by the number of an NFC tag on a phone with a reader.

#### Scenario: Known tag
- **WHEN** a spool has the number of the tag
- **THEN** the app shows this spool

#### Scenario: Original tag on Android
- **WHEN** the phone reads a short number, and a spool has a number of the printer with this start
- **THEN** the app shows this spool

#### Scenario: Unknown tag
- **WHEN** no spool has the number of the tag
- **THEN** the person can select a spool, and the server saves the tag for it

#### Scenario: Tag of a different spool
- **WHEN** the server says that the tag belongs to a different spool
- **THEN** the app asks before it moves the tag

### Requirement: Slot after a scan
A person SHALL be able to put the found spool into a slot without the form of the spool.

#### Scenario: Slot
- **WHEN** a person selects a slot for the found spool
- **THEN** the app follows the same rules as on the form of the spool

### Requirement: Scanner without a camera or a reader
The scanner SHALL say what does not work and what the person can do.

#### Scenario: No permission
- **WHEN** the person did not permit the camera
- **THEN** the scanner says so, and NFC works without the camera
