# Rules for agents

Layerbay is a native client for a self-hosted Bambuddy server.
Read `openspec/changes/` for the behavior and `docs/design/DESIGN.md` for the appearance.

## Architecture

- The core is in `ReflexKit`, `BambuddyAPI`, `BambuddyDemo` and `BambuddyCore`. It imports no UI framework.
- Each screen has one model with `State`, `Action` and `Message`. Only `update` changes the state.
- A view reads `state` and calls `send`. It does nothing else with the model.
- Navigation is state of the core.
- Each model has an introspection node. A new action needs an entry in `Sources/BambuddyCore/Introspection.swift`.
- `LayerbayWidget` has the widgets and the Live Activity. It has no part in the Android app.
- `LayerbayUI` is the only module that Skip compiles. Do not import Skip in a different module.

## Work

- Start a new feature with an OpenSpec change. Run `mise run spec:validate`.
- Add a behavior test for each new behavior. Use the demo server, not the network.
- Run `mise run lint` and `mise run test` before a commit. See `docs/testing.md`.
- Put a text for the user in `L("…")`. Then add the text to `scripts/translations_ru.json` and `scripts/translations_kk.json`,
  and run `python3 scripts/update_catalog.py`.
- After a new version, a new function or a new screen, update the site in `site/`.
  Follow `.claude/skills/layerbay-site/SKILL.md`. CI fails when the version of the site is not the version of the app.
- Use the tokens for a color, a size and a distance. Do not write a number for them in a view.
- Write English in short sentences with the active voice. Write Markdown with semantic line breaks.

## Limits

- Bambuddy has the licence AGPL-3.0. Do not copy its code, its texts or its images. Use only its API.
- Do not put an address, a key or a name of a real server in the repository.
- Do not run the contract test against a server that is in use.
- A command that moves or heats a real printer needs the permission of its owner.
