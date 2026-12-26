## ADDED Requirements

### Requirement: New version
The page of a printer SHALL show its firmware version and a newer version when the server knows one.
A person SHALL read the notes of the new version.

#### Scenario: Notes
- **WHEN** the notes are in English and the app has a different language
- **THEN** the app says that the text comes from Bambu Lab in English

#### Scenario: Check is off
- **WHEN** the owner of the server switched the firmware check off
- **THEN** the app shows the current version and says that the server does not look for a new one

#### Scenario: Version is not known
- **WHEN** the server does not get the newest version
- **THEN** the app does not say that the firmware is current

#### Scenario: Installation
- **WHEN** a newer version exists
- **THEN** the app tells the person to install it on the display of the printer
- **AND** it offers no button that installs or copies it
