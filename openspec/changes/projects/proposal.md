## Why

A project in Bambuddy keeps the prints and the parts of one object together.
In the app these prints are only single lines of the history, and the list of parts is not visible in a shop or at the workbench.

This is stage 3 of 4. It needs `account-rights` from `add-printer-and-answers`, and the upload from `spools-and-files` for pictures and imports.

## What Changes

- "Models" gets a third page, "Projects", with the progress of each project.
- A person makes, changes, completes, archives and deletes a project.
  A project has a name, a color, a picture, notes, tags, a link, a date, a priority, a budget and goals.
- A project shows its prints, its queue, its files, its costs, its sub-projects and its events.
- A person makes, changes and deletes parts to get, and counts the parts that they have.
- A person adds an old print or a folder of the library to a project, and removes it.
- A person adds an item of the queue to a project. The server has no request that removes the item.
- A person makes a template from a project and a project from a template.
- A person exports a project to a file and imports one.

The work has three pull requests: the project with its prints and parts, then planning, then templates and files.

## Not included

- Labels for the parts of a project.
- Projects on the Apple TV, on the watch and in a widget.

## Capabilities

### New Capabilities

- `projects`
- `project-editing`
- `project-files`

## Impact

- Tested contract: Bambuddy 1.4.1.
- An API key reads projects with the scope for the status. A change needs the scope for projects.
- Platforms: iPhone, iPad, Mac and Android.
