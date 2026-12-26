## Context

These facts come from the behavior of the API of Bambuddy 1.4.1.

- `GET /projects/` gives each project with its counts and up to five prints. The newest change is first.
- `GET /projects/{id}/archives` gives 100 prints per page, and only prints that the account may see.
  The counts of the project contain all prints, so the two numbers can differ.
- The list of parts (`/projects/{id}/bom`) holds things to get, for example screws:
  a needed number, a number that is there, a price and a link. It is not a list of printed parts.
  The progress of printed parts comes from the goals of the project.
- `PATCH /projects/{id}/bom/{item}` takes the complete new number, not a difference.
- `add-archives` ignores a print that the account may not change, and it gives the number of changed prints.
- A print belongs to one project at most. A new project replaces the old one.
- The items of `GET /projects/{id}/queue` have no names, and the items of `GET /queue/` have no project.
  The app joins the two answers. It cannot show the project of an item in the queue.
- An item of the queue can go into a project, but the server has no request that removes it.
- `PATCH` removes the parent with zero. It ignores `null`.
- The costs of a project with sub-projects have a second set of numbers that contains all of them.
- The server sends no event when a project changes.
- A project has a status (active, completed, archived) and a priority. A sub-project has a parent.
  The server refuses a circle of parents.
- `PATCH` ignores `null` for the name, the notes, the color and the first two goals.
  It clears the tags, the date, the budget, the link and the number of sets with `null`.
  So the app can set the goal for prints to a new number, but it cannot remove this goal.
- `DELETE` keeps the prints, the items of the queue and the files. The sub-projects go to the parent of the project.
- The picture accepts JPEG, PNG, GIF and WebP, and it needs a media token for an account.
- A folder of the library belongs to a project (`PATCH /library/folders/{id}`), not a single file.
  A change of a folder needs the right for the library.
- A copy from a template takes the parts with zero parts that are there.
- An export is a ZIP file with the files or a JSON file without them. An import makes a new project each time.

## Decisions

**0. A failed print is not progress.** The server counts each print for the goal of prints.
The app subtracts the failed ones, because a person waits for a good print.

**1. The page is in "Models".** A project is a thing to make, and "Models" has the things to make.
Alternative: "History". A project also has prints that are not made yet.
Alternative: a sixth section. A phone has space for five.

**2. Printed parts and parts to get are separate on the screen.**
"Printed" shows the goals with the progress. "Parts to get" is the list of parts.
One mixed list would show screws and prints with the same progress.

**3. Buttons for plus and minus, and a tap for "I have all".**
The app waits 0.6 seconds after the last tap and then sends one request with the complete number.
After a refusal, the row shows the number of the server.
Before the request the app has the last number that it read. Another person can change it at the same time;
the last change wins. This is the behavior of the server, and the next read shows the result.

**4. The prints use the row and the page of the history.** No new detail page.

**5. A link opens in the browser, and only with `http` or `https`.** The app shows the host first.

**6. The app reads a project again** when the page opens, after a change, after a print ends, and on a pull.

**7. The form sends only the changed fields,** as the form of a spool does.
A goal that the server cannot remove has the note "The server keeps a goal. Set a new number."
A form with changes asks before it closes.

**8. Delete is in the form and asks first.** The question names what stays: the prints and the files.
"Archive" is the first offer, because a person can take it back.

**9. The export goes to the share sheet of the system.** The app asks if the file contains the models.
It deletes its copy after the share sheet closes.

## State and actions

- `ProjectsModel`: `refresh`, `filter`, `open`, `close`, `showMorePrints`, `openPrint`, `changePart`, `completePart`,
  `openLink`, `makeTemplate`, `useTemplate`, `export`, `importFile`, `linkFolder`, `dismissError`.
- `ProjectFormModel`: `edit`, `selectPicture`, `save`, `requestDelete`, `confirmDelete`, `closeForm`, `discardChanges`.
- `PartForm` in `ProjectsModel`: `addPart`, `editPart`, `savePart`, `deletePart`.
- `PrintProjectModel`: `choose`, `select`, `confirmMove`, `removeFromProject`. `ArchiveModel` only shows the result.
- `ModelsPage` gets the case `projects`.

## Screens

```text
 Models  [Library|MakerWorld|Projects]     Desk lamp
+-------------------------------+   +-------------------------------+
| [img] Desk lamp               |   | Printed   ######---- 6 of 10  |
|       ######----  6 of 10     |   +-------------------------------+
| [img] Drawer handles          |   | Parts to get            2 / 3 |
|       ##########  complete    |   | M3x12 screw   [-] 8 / 12 [+]  |
+-------------------------------+   | LED strip         1 / 1   ok  |
                                    +-------------------------------+
                                    | Prints                        |
                                    | [img] Lamp base     yesterday |
                                    +-------------------------------+
```
