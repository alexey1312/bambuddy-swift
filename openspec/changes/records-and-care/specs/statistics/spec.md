## ADDED Requirements

### Requirement: Statistics of a period
The app SHALL show the print time, the filament, and the results of a week, a month or a year.

#### Scenario: Period
- **WHEN** the person selects a year
- **THEN** the bars show twelve months

#### Scenario: Success
- **WHEN** three prints are complete, one failed and one was stopped
- **THEN** the success rate is 75 percent

#### Scenario: One day
- **WHEN** the person taps a bar
- **THEN** the app shows the date, the time and the filament of this bar

#### Scenario: No prints
- **WHEN** the period has no print
- **THEN** the page says so and shows no empty chart
