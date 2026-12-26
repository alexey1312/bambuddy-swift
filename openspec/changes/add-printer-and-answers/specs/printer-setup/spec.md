## ADDED Requirements

### Requirement: Search by the server
The app SHALL ask the server to search for printers and SHALL show the progress and each found printer.
The app SHALL NOT search the network of the phone.

#### Scenario: Server in a container
- **WHEN** the server operates in a container
- **THEN** the app scans the subnet that the person sees and can change
- **AND** it does not use SSDP

#### Scenario: Server without a container
- **WHEN** the server does not operate in a container
- **THEN** the app starts the search with SSDP and needs no subnet

#### Scenario: Scan starts late
- **WHEN** the first answer says that no scan is in progress and that zero addresses are complete
- **THEN** the app reads the progress again before it says that the scan is complete

#### Scenario: Incorrect subnet
- **WHEN** the text is not an IPv4 subnet, or it has more than 1024 addresses
- **THEN** the app shows an error near the field and sends no request

#### Scenario: Nothing found
- **WHEN** the scan is complete without a printer
- **THEN** the app names the subnet, tells the person to check the power and the network, and offers the form

#### Scenario: Printer that the server has
- **WHEN** the address of a found printer belongs to a printer of the server
- **THEN** the list marks it as added, and the person cannot select it

#### Scenario: Screen closes
- **WHEN** the person leaves the screen during a search
- **THEN** the app stops the search on the server

### Requirement: Form for a printer
The app SHALL ask for a name, an address, a serial number and an access code.
It SHALL explain where the display of the printer shows the serial number and the code.

#### Scenario: Found printer
- **WHEN** the person selects a found printer
- **THEN** the form has its name, address, model and serial number

#### Scenario: Serial number is not known
- **WHEN** the server gives a serial number that starts with `unknown-`
- **THEN** the field for the serial number is empty

#### Scenario: Only the code is missing
- **WHEN** the search gave the name, the address and the serial number
- **THEN** the app shows them as one card and asks only for the code
- **AND** the person can open all fields

#### Scenario: Serial number in small letters
- **WHEN** the person enters the serial number with small letters or spaces at the ends
- **THEN** the app sends capital letters without these spaces

### Requirement: Check before the creation
The app SHALL check the connection from the server to the printer before it creates the printer.
It SHALL name the first cause and the next step in the language of the app.

#### Scenario: All correct
- **WHEN** the check accepts the serial number and the code
- **THEN** the app creates the printer, and the printer is in the list

#### Scenario: Printer does not answer
- **WHEN** the control port of the printer is closed
- **THEN** the app shows a page that tells the person to check the power and the address of the printer
- **AND** the page offers a new check with the same data
- **AND** it creates no printer

#### Scenario: Incorrect code
- **WHEN** the printer refuses the access code
- **THEN** the app empties and marks the field of the code and keeps the other fields

#### Scenario: Stop
- **WHEN** the person stops the check
- **THEN** the form comes back with its data, and the app creates no printer
- **AND** the app offers no stop after the creation started

#### Scenario: No clear cause
- **WHEN** the control port is open, but the connection fails without a reason
- **THEN** the app tells the person to check the serial number, the code and the LAN mode of the printer

#### Scenario: Warning only
- **WHEN** the credentials are correct, but the port for files or for the camera is closed
- **THEN** the app creates the printer and tells the person which function can fail

#### Scenario: Same serial number
- **WHEN** the server has a printer with this serial number
- **THEN** the app says so and creates no second printer

#### Scenario: Answer is lost
- **WHEN** the connection to the server ends during the creation
- **THEN** the app reads the printers of the server before it offers a second try

### Requirement: Access code
The app SHALL keep the access code of a printer only in memory and only while the form is open.
The app SHALL NOT store the code, write it in a log, show it in the introspection or repeat it in an error.

#### Scenario: Printer is added
- **WHEN** the server saved the printer
- **THEN** the app has no copy of the code

#### Scenario: Form closes
- **WHEN** the person closes the form and opens it again
- **THEN** the field of the code is empty

#### Scenario: Server repeats the values
- **WHEN** the server refuses the form and its answer contains the code
- **THEN** the error in the app does not contain the code

#### Scenario: List of printers contains a code
- **WHEN** the server sends access codes in the list of printers
- **THEN** the app ignores them

#### Scenario: Address without encryption
- **WHEN** the address of the server is public and has no encryption
- **THEN** the form shows a warning before the person enters the code
