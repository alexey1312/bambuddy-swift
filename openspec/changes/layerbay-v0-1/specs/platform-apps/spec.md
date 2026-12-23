## ADDED Requirements

### Requirement: Phone and tablet
The iPhone, iPad and Android app SHALL have the sections Printers, Queue, Archive, Filament and Settings.
The app SHALL work in portrait and in landscape and SHALL NOT lock the orientation.

#### Scenario: Wide window
- **WHEN** the window is 700 points wide or wider
- **THEN** the printer list uses more than one column

### Requirement: Mac
The Mac app SHALL have the same sections in a sidebar and SHALL offer keyboard shortcuts for the sections and for refresh.

#### Scenario: Keyboard
- **WHEN** the user presses Command-2
- **THEN** the app shows the queue

### Requirement: Apple TV
The TV app SHALL show all printers as a wall of camera images. No text SHALL be smaller than 24 points.
The TV app SHALL open one printer on the full screen and SHALL offer pause, resume, stop and light.

#### Scenario: Stop with the remote
- **WHEN** the user selects stop
- **THEN** the app asks for a confirmation with the focus on cancel

### Requirement: Apple Watch
The watch app SHALL show the printers and one printer in detail, and SHALL offer pause, resume, stop and light.
The watch app SHALL connect to the server directly.
The watch app SHALL get the connection from the iPhone app. Without it, the watch app SHALL offer the demo.

#### Scenario: Connection from the iPhone
- **WHEN** the user signs in on the iPhone and the watch app is installed
- **THEN** the watch app opens the printers without a sign-in on the watch

### Requirement: Android
The Android app SHALL use the same core and the same screen source files as the iPhone app.

#### Scenario: Android build
- **WHEN** CI builds the Android app
- **THEN** the build makes an APK that starts on an emulator and shows the demo printers
