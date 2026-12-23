## MODIFIED Requirements

### Requirement: No tracking
The code of the app SHALL send requests only to the server that the user entered.
The app SHALL contain no analytics and no advertising.
The section "MakerWorld" loads a site of a different owner in a web view.
The app SHALL load this site only after the user opens the section.

#### Scenario: Normal use
- **WHEN** a behavior test opens all sections with a transport that records the requests
- **THEN** all recorded requests go to the host of the server

#### Scenario: Section not opened
- **WHEN** the user does not open the section "MakerWorld"
- **THEN** the app makes no web view and sends no request to the site
