## ADDED Requirements

### Requirement: Model for the queue
An action SHALL put a sliced model in the queue, and this model SHALL wait until a person starts it.

#### Scenario: Free printer
- **WHEN** the person asks for a model and the printer is free
- **THEN** the queue has the model with a manual start, and the printer does not start

#### Scenario: Wrong printer
- **WHEN** the model is not for the named printer
- **THEN** the answer says so, and the queue does not change

#### Scenario: Several printers
- **WHEN** the person names no printer and several can take the model
- **THEN** the answer asks for the printer, and the queue does not change

### Requirement: Filament left
An action SHALL tell the filament that is left for a material, a color or a brand.

#### Scenario: Two spools
- **WHEN** two spools agree with the words
- **THEN** the answer has the sum and the number of spools

### Requirement: Old prints
An action SHALL tell the number of the prints that agree with the words, and the last one.

#### Scenario: Large history
- **WHEN** no print agrees and the server has more prints than the app looked at
- **THEN** the answer speaks only about the newest prints

### Requirement: Limits for Siri
Siri SHALL have no action that starts or stops a print, or changes a temperature.

#### Scenario: Locked phone
- **WHEN** the phone is locked and the request changes something
- **THEN** the person unlocks the phone first
