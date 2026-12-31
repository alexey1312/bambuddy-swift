## ADDED Requirements

### Requirement: Layers of a sliced file

The app SHALL show the lines of plastic of a sliced file on the iPhone, iPad and Mac.
The app SHALL NOT change the file, and SHALL NOT start a print from this screen.

#### Scenario: Open

- **WHEN** a person selects "View layers" on the card of a sliced file
- **THEN** the screen shows the model with all layers, their number and the height

#### Scenario: File without G-code

- **WHEN** a file is not sliced
- **THEN** its card has no way to the layers

#### Scenario: After a slice

- **WHEN** the server finished a slice
- **THEN** "View layers" is next to "Print"

#### Scenario: Several plates

- **WHEN** a file has two plates and a person selects the second one
- **THEN** the screen loads the layers of the second plate

### Requirement: Selection of a layer

The app SHALL offer a vertical slider at the right side of the drawing, and a step of one layer.
The slider SHALL also be a map of the print: the plastic of the layers, its types or filaments, and the supports.
It SHALL show the number of the layer, the number of all layers and the height.

#### Scenario: Slider

- **WHEN** a person moves the slider to layer 12
- **THEN** the picture ends with layer 12, and the text shows its height

#### Scenario: A finger next to the handle

- **WHEN** a person moves a finger on the slider, but not on its handle
- **THEN** the movement starts from the selected layer

#### Scenario: Slow movement

- **WHEN** the finger is far to the left of its start
- **THEN** the layers change more slowly, and the screen shows "Slow"

#### Scenario: Short touch

- **WHEN** a person touches a place on the slider and does not move the finger
- **THEN** the screen goes to the layer of this place

#### Scenario: All layers

- **WHEN** a person selects "All layers"
- **THEN** the screen shows the model up to its last layer

#### Scenario: Limits

- **WHEN** a person goes one layer down on the first layer
- **THEN** the first layer stays

#### Scenario: First layer

- **WHEN** a person selects "First layer"
- **THEN** the screen shows only layer 1 from above, and all its lines are visible

#### Scenario: Supports

- **WHEN** a file has supports and a person selects "Supports"
- **THEN** the screen goes to the highest layer with supports and colors the lines by type

#### Scenario: No supports

- **WHEN** a file has no supports
- **THEN** the screen says "No supports"

### Requirement: Colors of the lines

The app SHALL color the lines by type or by filament.
The app SHALL hide a type or a filament on request.

#### Scenario: Filament

- **WHEN** a file has five filaments and a person selects the filament colors
- **THEN** each line has the color of its filament from the file

#### Scenario: Unknown type

- **WHEN** the G-code names a type that the app does not know
- **THEN** its lines are visible with the type "other"

#### Scenario: Hide the walls

- **WHEN** a person hides the outer walls
- **THEN** the picture has no outer walls until the person shows them again

### Requirement: Large files

The app SHALL show the progress of the download, and SHALL stop it when the person closes the screen.
The app SHALL NOT keep the G-code on the device after the reading.

#### Scenario: Progress

- **WHEN** the server sends a file of 30 MB
- **THEN** the screen shows the received and the full size

#### Scenario: Close

- **WHEN** a person closes the screen during the download
- **THEN** the download stops, and no part of the file stays on the device

#### Scenario: Error

- **WHEN** the connection ends during the download
- **THEN** the screen shows the reason and "Try again"

#### Scenario: Late answer

- **WHEN** a person closes a file and opens a different one before the first answer
- **THEN** the screen shows only the second file
