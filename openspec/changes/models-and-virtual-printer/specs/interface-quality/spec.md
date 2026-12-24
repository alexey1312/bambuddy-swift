## MODIFIED Requirements

### Requirement: No tracking
The code of the app SHALL send requests only to the server that the user entered.
The app SHALL contain no analytics and no advertising.
The page "MakerWorld" of the section "Models" loads a site of a different owner in a web view.
The app SHALL load this site only after the user selects the page.

#### Scenario: Normal use
- **WHEN** a behavior test opens all sections with a transport that records the requests
- **THEN** all recorded requests go to the host of the server

#### Scenario: Page not selected
- **WHEN** the user opens the section "Models" and stays in the library
- **THEN** the app makes no web view and sends no request to the site
