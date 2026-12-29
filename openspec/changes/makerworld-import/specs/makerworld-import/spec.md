## ADDED Requirements

### Requirement: The site in the app
The app SHALL have the section "MakerWorld" on iPhone, iPad, Mac and Android, with the site `makerworld.com` in a web view.
The section SHALL be the main path to an import. The share and the link field SHALL stay available.
Apple TV and Apple Watch SHALL NOT have this section.

#### Scenario: Page of a model
- **WHEN** the address of the page becomes `https://makerworld.com/en/models/123-name`
- **THEN** the app shows the native button "Save to Bambuddy"

#### Scenario: Change without a page load
- **WHEN** the site changes the address through the History API from one model to a different model
- **THEN** the button belongs to the new model

#### Scenario: Page that is not a model
- **WHEN** the address of the page is not a model
- **THEN** the app shows no button

#### Scenario: Selected print profile
- **WHEN** the address contains `#profileId-456` and the person selects the button
- **THEN** the card opens with the profile 456 selected

#### Scenario: Other site
- **WHEN** a link on the page goes to a host that is not of MakerWorld or of the Bambu Lab sign-in
- **THEN** the browser of the system opens the link

#### Scenario: No sign-in on the site
- **WHEN** the person has no sign-in on the site
- **THEN** the person can look at models and can open the card

#### Scenario: Site not available
- **WHEN** the site does not load
- **THEN** the section shows the error, a button to try again and the link field

### Requirement: Boundary of the web view
The app SHALL read only the address of the page.
The app SHALL NOT add a script or a script interface to the site, read its content or read its cookies.
The web view SHALL NOT download a file; the Bambuddy server downloads it.

#### Scenario: Download on the site
- **WHEN** the person selects a download on the site
- **THEN** the web view cancels it and the app offers "Save to Bambuddy"

#### Scenario: Check of the boundary
- **WHEN** a source file of the web view uses a script function, a script interface or a cookie store
- **THEN** the lint command fails

### Requirement: Link input
The app SHALL accept a MakerWorld link from the share sheet on iPhone, iPad and Mac, from a share on Android, and from a link field.
The app SHALL accept only links of `makerworld.com`.

#### Scenario: Text with a link
- **WHEN** a person shares a text that contains a `makerworld.com` model link
- **THEN** the app shows the card of this model

#### Scenario: Chinese site
- **WHEN** a person enters a link of `makerworld.com.cn`
- **THEN** the app says that the server does not accept this site, and sends no request

#### Scenario: Share before the first connection
- **WHEN** a person shares a link and the app has no server
- **THEN** the extension asks the person to connect to a server in the app first

### Requirement: Connection only to Bambuddy
The code of the app SHALL send requests only to the Bambuddy server. The web view loads the site for the person.
The code of the app SHALL NOT search MakerWorld, read its pages or repeat an import without an action of a person.

#### Scenario: Images
- **WHEN** the card shows an image of the model
- **THEN** the image comes through the image proxy of the server

#### Scenario: One action
- **WHEN** a person selects "Save to Bambuddy" one time
- **THEN** the app sends one import request, and an error causes no automatic repetition

### Requirement: Model card
The card SHALL show image, name, author, license, plates, filaments and compatibility when the answer contains them.
The card SHALL mark a model that the library has.
The card SHALL work without a sign-in to Bambu Cloud.

#### Scenario: Unknown answer format
- **WHEN** the answer has no author and a license in an unknown format
- **THEN** the card shows the other data, says that the license is unknown and permits the import

#### Scenario: Link to one plate
- **WHEN** the link contains a profile
- **THEN** the card selects this profile

#### Scenario: Model in the library
- **WHEN** the server reports files from this model
- **THEN** the card shows "In your library"

### Requirement: Save to the library
The app SHALL import the selected profile into the library of the server.

#### Scenario: First import
- **WHEN** a person saves a model and the server can download it
- **THEN** the app shows the name of the new file and the next steps

#### Scenario: Repeated import
- **WHEN** the server answers that the file exists
- **THEN** the app says that the file was already in the library and shows the same next steps

### Requirement: Bambu Cloud sign-in
The app SHALL offer the sign-in to Bambu Cloud when the server cannot download.
The app SHALL accept a code by email and a code from an authenticator app.
The app SHALL NOT save the password.

#### Scenario: No sign-in
- **WHEN** a person selects "Save to Bambuddy" and the server has no Bambu Cloud token
- **THEN** the app explains the reason and offers the sign-in, and the card stays open

#### Scenario: Expired sign-in
- **WHEN** the import answers 401 and the status says that the sign-in is expired
- **THEN** the app offers the Bambu Cloud sign-in and keeps the session with Bambuddy

### Requirement: Import errors
Each import error SHALL show its reason, a next step and "Open on MakerWorld".

#### Scenario: Paid or private model
- **WHEN** the server answers 403
- **THEN** the app shows the reason of the server and "Open on MakerWorld"

#### Scenario: CAPTCHA or limit
- **WHEN** the server answers 502
- **THEN** the app says that MakerWorld does not answer the server now and that the person can try later

### Requirement: From the file to the print
The app SHALL offer slicing only when the server has a slicer.
The app SHALL add only a sliced file to the queue.

#### Scenario: Server with a slicer
- **WHEN** a person slices the file and the job is complete
- **THEN** the app offers "Add to the queue" for the sliced file

#### Scenario: Second model during the slicing
- **WHEN** a person shares a second model while the server slices the first one
- **THEN** the card of the second model never offers the file of the first one

#### Scenario: Second tap before the answer
- **WHEN** a person selects "Slice" again before the server answers
- **THEN** the server gets one slice job

#### Scenario: Slicing fails
- **WHEN** the slice job fails
- **THEN** the app shows the reason, and the imported file stays in the library

#### Scenario: Server without a slicer on the Mac
- **WHEN** the server has no slicer and the person uses a Mac
- **THEN** the app offers "Open in Bambu Studio"

#### Scenario: Server without a slicer on a phone
- **WHEN** the server has no slicer and the person uses a phone or a tablet
- **THEN** the app says that the file is in the library and shows no slicing button

### Requirement: Recent imports
The app SHALL show the recent imports of the server on iPhone, iPad, Mac, Android and Apple TV.
Apple TV and Apple Watch SHALL NOT offer an import.

#### Scenario: Apple TV
- **WHEN** the server has recent imports and a person opens them on the TV
- **THEN** the TV shows image and name, and no import button

### Requirement: Import in the demo
The demo server SHALL simulate the card, an import, a repeated import, a missing sign-in, a 403 and a CAPTCHA.
Tests SHALL use the demo server or recorded answers and SHALL NOT connect to MakerWorld or Bambu Cloud.

#### Scenario: Demo without a network
- **WHEN** a person pastes the example link in the demo
- **THEN** the card and the import work without a network

#### Scenario: Section in the demo
- **WHEN** a person opens the section "MakerWorld" in the demo
- **THEN** the app shows the example model and does not load the site
