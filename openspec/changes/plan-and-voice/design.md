## Cost

`archives/slim` has the cost of the filament, the energy and the wear for each run.
The currency is in `settings/`. An account without this permission sees the numbers without a currency.
Without a cost on the server, the card does not exist.

## Forecast

```
 inventory/usage ─┐
 spools + archive ┼─► grams per day of each filament ─► stock / grams per day = days
 spools ──────────┘
```

- One filament is a material, a type, a brand and a color name. Two spools of it are one stock.
- The rate comes from the last 30 days. With a shorter history, the first use is the start, and 7 days is the least.
- The page shows a filament that ends within 30 days and that is not on the shopping list.

## Drying

`POST scheduled-dryings` with `start_after`. The server starts the drying, so the phone can be off.
The panel selects a delay in hours and shows the time of the start.

## Quiet hours

The phone gives its hours and its time zone to the push service.
In this time, a message has no sound and the level `passive`: it waits in the list.
A Live Activity changes as before.

## Siri and controls

The actions are in `Apps/Intents`, and the app and the extension both have them.
Their work is in `PrinterRemote` in the core, so it has tests without the system.
A pause and a continue need an unlocked phone. There is no action for a stop: it destroys a print.
