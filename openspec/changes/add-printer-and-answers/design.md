## Context

These facts come from the behavior of the API of Bambuddy 1.4.1.

| Request | Right | API key |
| --- | --- | --- |
| `GET /auth/me` | None | Gives the real rights of the key in `permissions` |
| `GET /discovery/info`, `POST /discovery/scan`, `GET /discovery/scan/status`, `GET /discovery/printers` | `discovery:scan` | Always 403 |
| `POST /discovery/start` (SSDP) | `discovery:scan` | Always 403 |
| `POST /printers/diagnostic`, `POST /printers/` | `printers:create` | Always 403 |
| `POST /printers/{id}/hms/execute-action` | `printers:control` | Permitted with the scope for printer control |

- A server without a sign-in answers 401 to `/auth/me`. It permits all requests.
- `POST /discovery/scan` answers before the scan starts, so its first `running` can be `false`.
- The scan reads at most 1024 addresses and gives no error for an incorrect subnet.
- A found printer without a known serial number has a serial that starts with `unknown-`.
- In a container with its own network, `subnets` holds the network of the container and not the home network.
- The check and the creation each try the connection for up to 8 seconds. The check also tests ports before that.
- `POST /printers/` saves nothing when the connection fails.
  Its error has the code `printer_connection_failed` and no cause. The check gives the cause.
- `GET /printers/` contains the access code of each printer for an administrator and for a server without a sign-in.
- A refusal with the status 422 can repeat the values of the form, and one of them is the access code.
- `execute-action` waits 2.5 seconds. It answers 502 when the printer sends nothing back.
- The server accepts some actions but sends no command for them: they belong to the display or to a slicer.

## Decisions

**1. The app reads the rights and does not guess.**
`AccountRights` has the cases `everything` (no sign-in on the server) and `list` (from `/auth/me`).
It is unknown until the answer arrives. An unknown right does not hide a function: the server decides.
Alternative: wait for the answer 403. A person then fills in a form for nothing.
Alternative: hide the function. A person then looks for it in vain.

**2. The app remembers an account next to the API key.**
The API key and the account are both complete ways to connect.
A function that no API key can use asks for an account one time. The app then keeps this account next to the key.
The key stays the credential for all other requests, for the widgets and for the watch.
The app uses the account only for the requests that the key cannot do.
It stores the user name and the session of the account in the protected storage, and never the password.

The server ends a session after 24 hours, or after up to 30 days when its owner selects this.
The app then asks only for the password, and for the code when the server needs one.
The password field has the type for the password manager of the system, so Face ID can fill it.

A switch in the settings asks for Face ID, Touch ID or the device code before the app uses the remembered account.
It is off at the start. "Forget this account" ends the session on the server and removes it from the device.

| Alternative | Advantage | Cost |
| --- | --- | --- |
| **Remember the account next to the key (selected by the owner)** | One sign-in, and the key keeps its work | A second secret in the protected storage |
| Sign in for each step | No second secret | Password and code for each operation |
| The account replaces the key | One credential | The widgets and the watch stop when the session ends |
| Store the password too | No question after 24 hours | The app promises today that it never stores a password |

An answer 401 to the account ends only the session of the account, and never the connection with the key.
The switch needs a small boundary for the system question. The first version has it on the iPhone, iPad and Mac.
On Android the switch follows when a check on an emulator proves the library for it.

**3. The search goes through the server.**
The app needs no permission for the local network, and the search works through Tailscale.
On a server in a container the app uses `scan`, on a different server it uses SSDP for 10 seconds.
The app shows an editable subnet for `scan`.
It suggests the subnet of the server address when this is a private IPv4 address of a home network,
then a subnet from `/discovery/info` outside of `172.16.0.0/12`.
Without a suggestion the field is empty, because an incorrect subnet looks like "no printer".

**4. Check first, then create.**
"Check and add" calls the check. If the credentials pass, the app creates the printer.
Alternative: only create. This is one request less, but the server then gives no cause.
Both requests use the slow session of the transport (180 seconds). The normal limit of 15 seconds is too short.
After a lost answer to the creation, the app reads the printers and compares the serial number before a second try.
`GET /printers/` gives this number; the app compares it in memory and does not keep it in its state.

**5. The access code exists only in the form.**
It is in memory until the printer is saved, the form closes or the app goes to the background for 5 minutes.
It is never in the storage, in the introspection, in an error text, in a log or in a state that a widget reads.
The client type for the request has no `Codable` state and a description without the value.
The decoder of `GET /printers/` ignores `access_code`. The app shows its own text for the status 422.
On a public address without encryption, the form shows the same warning as the sign-in.

**6. The app offers only answers that it knows and that the server sends to the printer.**

| Group | Values of the server | In the app |
| --- | --- | --- |
| Continue | `RESUME_PRINTING`, `RESUME_PRINTING_PROBELM_SOLVED`, `PROBLEM_SOLVED_RESUME`, `FILAMENT_LOAD_RESUME`, `PROCEED`, `DBL_CHECK_RESUME` | One main button |
| Continue with a defect | `RESUME_PRINTING_DEFECTS` | Asks first |
| Ignore | `IGNORE_RESUME`, `IGNORE_NO_REMINDER_NEXT_TIME`, `DONT_REMIND_NEXT_TIME` | Asks first |
| Stop | `STOP_PRINTING` | The question of the normal stop |
| Filament | `CONTINUE`, `RETRY_FILAMENT_EXTRUDED`, `RETRY_PROBLEM_SOLVED`, `DBL_CHECK_RETRY`, `FILAMENT_EXTRUDED`, `DBL_CHECK_DONE` | "Try again" or "Done" |
| End the filament change | `ABORT` | Asks first |
| Confirm | `OK_BUTTON`, `DBL_CHECK_OK`, `NO_REMINDER_NEXT_TIME` | Normal button |
| Equipment | `REFRESH_NOZZLE`, `STOP_DRYING`, `DISABLE_PURIFICATION` | Normal button |
| Fire alarm sound | `TURN_OFF_FIRE_ALARM` | Asks first: look at the printer |
| Camera | `JUMP_TO_LIVEVIEW` | Opens the camera in the app, sends nothing |
| Not shown | `CHECK_ASSISTANT`, `OK_JUMP_RACK`, `REMOVE_CLOSE_BTN`, `LOAD_VIRTUAL_TRAY`, `CANCLE`, `DBL_CHECK_CANCEL`, each new value | Nothing |

The names with a spelling error are the values of the API.
Alternative: show each value, as text of the server. Then a button can do nothing or do an unknown thing.
Two values with the same button text give one button: the first value of the server wins.

**7. An answer is a `PrinterCommand`.**
It follows the rule for a command in progress, and a stop can replace it.
The result is visible when the problem is gone or when the phase of the print changes.
A problem can stay after a confirmation, an equipment command or the end of the alarm sound.
For these answers, the acknowledgement of the printer is the result.

## State and actions

- `AccountRights` in `MainModel`; each screen model gets it as a message.
- `AccountModel`: `setUsername`, `setPassword`, `signIn`, `setAuthenticatorCode`, `verify`, `setLock`, `forget`, `cancel`.
  The introspection shows only if a value exists.
- `PrinterSetupModel`: steps `search`, `form`, `checking`, `result`, `noRight`.
  Actions: `open`, `setSubnet`, `search`, `stopSearch`, `select`, `enterByHand`, `setName`, `setAddress`,
  `setSerial`, `setCode`, `submit`, `back`, `openServerPage`, `close`.
  The introspection node shows `hasCode`, not the code.
- `PrinterDetailModel`: `answer(problem, action)`, `confirmAnswer`, `cancelAnswer`.
- `PrinterProblem` gets `answers`, `job` and `hasFullCode`. The answer needs a full code of 8 or 16 hexadecimal digits.

## Screens

```text
 Printers  [+]            Add a printer              New printer
+--------------+      +--------------------+     +--------------------+
| no printers  |      | Search in network  |     | Name    [ H2S    ] |
| [Add printer]| ---> | [192.168.1.0/24 ]  | --> | Address [192.168.] |
+--------------+      | ####------ 96/254  |     | Serial  [        ] |
                      |  H2S  192.168.1.40 |     | Code    [ ****** ] |
                      | Enter by hand    > |     | Where do I find it?|
                      +--------------------+     | [ Check and add  ] |
                                                 +--------------------+
 Problem on the page of a printer
+--------------------------------------+
| ! The filament ended in the slot A2  |
| [ Problem solved, continue ]         |
| [ Stop the print ]   Hide message    |
+--------------------------------------+
```

## Risks

- The server ends a command without a reason in some states. The app then says that the printer did not confirm it.
- The simulated printer of the contract test has no real problems. A real printer must confirm each group.
