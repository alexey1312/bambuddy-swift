# Privacy policy of Layerbay

Date: 29 December 2026

Layerbay is a client for a Bambuddy server that you or a person you trust operates.
The app has no advertisements, no analytics and no tracking.

## Data on your device

The app saves the address of your server, your session or API key, and your settings.
They stay in the keychain of the device.
On the iPhone, the app also keeps the numbers of the prints that it already told you about.
"Disconnect" in the settings removes the session.
On the iPhone and iPad, the app gives the names of your printers and sliced models to the search of the device.
They stay on the device, and "Disconnect" removes them from the search.
The app sends your password only to your server, and it does not save the password.

An API key cannot add a printer. You can sign in with an account next to the key.
The app then also keeps the name and the session of this account in the keychain, but not the password.
"Forget this account" and "Disconnect" remove them. The watch and the Apple TV do not get them.
When you switch on the question for Face ID, the system checks your face. The app gets only the result.

When you add a printer, the app sends its access code to your server.
The app does not save the code. It forgets the code when you close the form.

## Data on your server

The printers, the pictures of the cameras, the files and the history are on your Bambuddy server.
The app reads and changes them there. The owner of the server decides about this data.

## Files that you send

You select a file, and the app sends it only to your Bambuddy server.
For the transfer, the app makes a temporary copy.
It deletes this copy after the transfer, and at its next start when the transfer had no end.

For the picture of a project, you select one photo, and the app gets only this photo.
It sends a new JPEG picture without the place and the time of the photo.

When you export a project, the app loads the file from your server to the device.
You decide where this file goes.
The app deletes its own copy when you close the dialog.

## Messages on Android

The Android app asks your server itself, and the phone makes the message.
No other service gets data for it.

## Messages without a delay

This function is off until you switch it on.
Your server then sends messages through the push service of Layerbay and through Apple.

- **The service keeps:** the push tokens of your device, the language of the app,
  your quiet hours with your time zone when you switch them on,
  and hashes of the names of your printers and of the secrets of the connection.
- **The service does not keep:** the names of prints and printers, and your address on the internet.
  The names pass through the service while it sends a message.
- **Time:** the service removes the data when you switch the function off,
  or when you do not start the app for 180 days.
- **Companies:** the service operates on Cloudflare, and Apple delivers the message.
  Their own privacy policies apply to their part.

## Sign-in on an Apple TV

You can give the connection of your iPhone or iPad to your Apple TV with a QR code.
After your confirmation, the two devices talk directly in your home network, and the data is encrypted.
The Apple TV gets the address and the name of your server and your session or API key.
No other service takes part.

## Tailscale inside the app

This function is off until you sign in to Tailscale in the app. The app is then a device in your Tailscale network.

- **Tailscale receives:** the name `layerbay`, the public key of this device, its addresses on the internet,
  and technical data about the device, such as its system version.
  Tailscale needs this data to connect your devices. Its own privacy policy applies.
- **The content stays private:** the encryption goes from your device to your server.
  Tailscale and the project Layerbay cannot read it.
- **The app keeps:** the private key of this device, in the storage of the app and not in a backup.
- **No logs:** the app does not send the logs of the library to Tailscale.
- **End:** "Leave the Tailscale network" in the settings ends the sign-in and deletes the key from the device.
  The entry can stay in the list of devices of your network. You can remove it there.
- **Own control server:** when you enter one, for example Headscale, it receives this data in place of Tailscale.
  Your devices can still use the relay servers of Tailscale. The content stays encrypted.

## Siri and Apple Intelligence

The app gives Siri and the Shortcuts app the names of your printers and of your sliced models, and the answer to your question.
Apple processes a request to Siri, and the privacy policy of Apple applies to it.
When the search in the history contains a described color, a language model on your device can read the text.
The text does not leave the device.

## MakerWorld

The page "MakerWorld" shows the site makerworld.com, which belongs to Bambu Lab.
The site loads only after you open the page. It has its own cookies, its own analytics and its own privacy policy.
The app reads only the address of the page.
You can remove the data of the site in the settings of the app.

## Children

The app is not made for children, and it does not knowingly collect data about them.

## Questions and changes

Ask a question in the [issues of the project](https://github.com/alexey1312/bambuddy-swift/issues).
Do not write private data there, because the issues are public.
Each change of this policy is visible in the history of this file.
