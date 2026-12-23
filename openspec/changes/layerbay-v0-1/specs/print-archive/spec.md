## ADDED Requirements

### Requirement: Archive list
The app SHALL show the old prints with the newest first, in pages of 30, with image, name, result, time and filament.

#### Scenario: End of a page
- **WHEN** the user reaches the end of the list and the server has more prints
- **THEN** the app loads the next page and shows no print two times

### Requirement: Search
The app SHALL search by text on the server when the text has 2 or more characters.
A search SHALL show the best 50 results of the server and SHALL have no next page.
A search SHALL start 300 milliseconds after the last character, and an old answer SHALL NOT replace a newer one.

#### Scenario: Fast typing
- **WHEN** the user enters `be` and then `benchy` before the first answer
- **THEN** the list shows the result for `benchy`

#### Scenario: One character
- **WHEN** the user enters one character
- **THEN** the app shows the complete archive and sends no search

### Requirement: Favorite mark
The app SHALL set or remove the favorite mark with the exact new value, so a second attempt gives the same result.

#### Scenario: Server refuses the mark
- **WHEN** the user marks a print as a favorite and the server answers 500
- **THEN** the app shows the old mark again and an error

### Requirement: Print again
The app SHALL add an old print to the queue of a printer that the user selects.
The user SHALL see the name of the print and of the printer before the confirmation,
and a text that the print starts by itself when the printer is free.

#### Scenario: Confirmation
- **WHEN** the user confirms the print on a printer
- **THEN** the app creates a queue item with this print and this printer

#### Scenario: File for a different model
- **WHEN** the server refuses the item because the file is for a different model
- **THEN** the app shows the reason of the server
