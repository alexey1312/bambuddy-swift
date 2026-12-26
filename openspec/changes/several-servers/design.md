## Context

The session in the keychain is the only thing that the widget, the watch, Siri, the share sheet
and the extension for messages know about a server.

## Decisions

**One server is selected, and all parts of the app follow it.**
The numbers of printers start at 1 on each server.
Two servers at the same time need a server in each link, message, activity and command.
One selected server keeps these parts correct.

**The list is a second item in the protected storage.**
The selected session stays where it is, so an update of the app needs no migration.
The first start puts the saved session into the list.

**The account next to an API key moves with its server.**

**The messages move to the selected server.**
The app removes its webhook from the old server and adds it to the new one, without a test message.
If the new server refuses this, the settings show the reason and the messages come with a delay.

**A change removes the visible messages and activities.**
Their buttons have only the number of a printer.
On the new server, the same number is a different printer.

**"Disconnect" forgets the server. A session that the server ended does not.**
After an ended session the server stays in the list with the note "Sign-in needed".

**With one server, nothing changes on the screen**, except the button "Add a server" in the settings.

**Tailscale does not change.** One network of Tailscale serves all addresses in it.

**The watch gets the selected server from the phone.** It has no list of its own.
