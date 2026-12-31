## Why

After a slice, the button "Slice" changes to "Print", and the screen does not say more.
When a person closes the screen, the app stops to follow the job.
The server continues to slice, and the person does not learn the result or the error.

## What Changes

- After a slice, the screen shows the print time, the weight and the button "Show in the library".
- The app follows a job until its end, also after the screen closes.
- The result or the error then comes as a note at the start of each section.
- When a person opens the same file during its job, the screen shows this job again.

## Capabilities

### New Capabilities

- `slice-result`

## Impact

- The app follows a job only while the app runs. After an end of the app, the file is in the library.
- The server keeps a complete job for 30 minutes. After that time, the note sends the person to the library.
