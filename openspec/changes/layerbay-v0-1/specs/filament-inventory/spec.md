## ADDED Requirements

### Requirement: Spool list
The app SHALL show each spool that is not archived with color, material, brand, remaining weight and location.
The remaining weight SHALL be the label weight minus the used weight, and not less than zero.

#### Scenario: Used weight is above the label weight
- **WHEN** a spool of 1000 g has 1040 g of used weight
- **THEN** the app shows 0 g

### Requirement: Low stock
The app SHALL mark a spool as low when its remaining part is below its limit.
Without a limit on the spool, the app SHALL use the limit of the server settings,
and 20 percent when the account cannot read the settings.
The user SHALL be able to show only the low spools.

#### Scenario: Spool with its own limit
- **WHEN** a spool has the limit 10 percent and 15 percent remains
- **THEN** the app does not mark the spool as low

### Requirement: Color has a name
The app SHALL show the color name or the material next to each color sample.

#### Scenario: Spool without a color name
- **WHEN** a spool has a color value but no color name
- **THEN** the app shows the material and the color value as text
