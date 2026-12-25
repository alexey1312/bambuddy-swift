# Sign-in on an Apple TV with an iPhone

The Apple TV shows a QR code on its connection screen. The camera of an iPhone or iPad opens it in Layerbay.
After a confirmation, the phone gives its server and its session to the Apple TV.

## How it works

1. `LocalPairingHost` listens on a free port while the connection screen is visible, and makes a new key.
   The code has the address in the home network, the port and the public key: `layerbay://tv?h=…&p=…&k=…`.
2. The phone shows six digits from the key. The user compares them with the Apple TV and confirms.
3. `LocalPairingSender` sends its own new public key and then the session.
   The keys come from X25519 and HKDF-SHA256, and ChaCha20-Poly1305 encrypts the data.
4. The Apple TV asks the server for the printers. Only a good answer opens the main screen.
   The phone gets the result, also encrypted, and the user can enter a different address.

## Limits

- The two devices must be in the same network, and the network must permit a connection between them.
- The Apple TV has no Tailscale inside, so it needs an address that works at home.
- The two devices use the same session. A sign-out on the phone ends it on both,
  a sign-out on the Apple TV does not.
- The Android app has no such function.
