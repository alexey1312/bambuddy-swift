## Decisions

- **The system keeps the choice.**
  The app asks the system for the current icon each time the settings open, and it saves nothing.
- **The person selects a holiday icon.**
  The system shows a message after each change, so a change without a person would surprise.
- **One mark for all icons.**
  Each icon has the three layers. A holiday changes the opening, the size of the layers or the thing on the top.
- **The pictures of the page are in the app, not in the shared module.**
  The widgets, the watch and Android do not need them.
- **The menu of the icon has four items at most.**
  A running print is more important than the choice of the icon, so it takes that place.

## Cost

Xcode adds pictures of 1024 pixels for iOS 18 to each document of Icon Composer.
No build setting removes them.
`ASSETCATALOG_COMPILER_OPTIMIZATION = space` makes them a little smaller.
