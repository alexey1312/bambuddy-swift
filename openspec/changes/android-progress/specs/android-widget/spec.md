## ADDED Requirements

### Requirement: Printers on the home screen
The Android app SHALL have a widget with the state of the printers: the printer that needs the person first, then the prints.

#### Scenario: Print runs
- **WHEN** a print runs
- **THEN** the widget has its picture, its name, its progress and the time of the end

#### Scenario: Size
- **WHEN** the person makes the widget taller
- **THEN** it shows more printers, up to four

#### Scenario: Tap
- **WHEN** the person taps a printer
- **THEN** the app opens this printer

#### Scenario: No session
- **WHEN** the app has no server or shows the demo
- **THEN** the widget asks the person to connect the app

#### Scenario: No answer
- **WHEN** the server does not answer
- **THEN** the widget keeps the last state with the time of the last read

### Requirement: Widget without messages
The widget SHALL work when the messages are off, and SHALL then show no message.

#### Scenario: Messages are off
- **WHEN** the widget is on the home screen and the messages are off
- **THEN** the regular check reads the printers for the widget and gives no event
