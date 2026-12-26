# Sign-in on an Apple TV with an iPhone

The Apple TV shows a QR code on its connection screen. The camera of an iPhone or iPad opens it in Layerbay.
After a confirmation, the phone gives its server and its session to the Apple TV.

## How it works

1. `LocalPairingHost` listens on a free port while the connection screen is open.
   The key and the port stay the same until a phone signs in, also after a short interruption or a visit to the home screen.
   Without a network, the screen says so, and the code appears when the network comes.
   The code has the address in the home network, the port and the public key: `layerbay://tv?h=…&p=…&k=…`.
2. The phone shows six digits from the key. The user compares them with the Apple TV and confirms.
3. `LocalPairingSender` sends its own new public key and then the session.
   The keys come from X25519 and HKDF-SHA256, and ChaCha20-Poly1305 encrypts the data.
4. The Apple TV asks the server for the printers. Only a good answer opens the main screen.
   A server without an answer gets three tries in 24 seconds, because a VPN that sleeps often loses its first connection.
   The phone gets the result, also encrypted.
   It asks for a different address only when the Apple TV did not reach the server.
5. The first sign-in on a phone starts the question of iOS about the local network.
   `LocalPairingSender` waits up to 72 seconds for the connection, so the person has time to read it.

## Limits

- The two devices must be in the same network, and the network must permit a connection between them.
- Layerbay on the Apple TV has no Tailscale inside.
  An address of Tailscale works only with the Tailscale app on the Apple TV. Without it, use the home address.
- The two devices use the same session. A sign-out on the phone ends it on both,
  a sign-out on the Apple TV does not.
- The Android app has no such function.
