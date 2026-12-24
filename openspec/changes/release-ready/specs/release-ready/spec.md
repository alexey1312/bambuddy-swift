## ADDED Requirements

### Requirement: Privacy policy
The settings SHALL have a link to the privacy policy on each platform that can open a page.

#### Scenario: Link
- **WHEN** the person selects "Privacy policy" in the settings
- **THEN** the system opens the policy

### Requirement: Accessible sections
Each section SHALL be usable with a screen reader and with large text.

#### Scenario: Audit
- **WHEN** the audit of Apple examines a section
- **THEN** each control has a name and a sufficient size

### Requirement: Material for the store
The repository SHALL have the texts of the App Store in each language of the app that the store supports.

#### Scenario: Limits
- **WHEN** a text is longer than the limit of Apple
- **THEN** the check of the metadata fails
