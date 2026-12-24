# Helper for the progress

Bambuddy sends the progress of a print at 25, 50 and 75 percent.
This helper adds steps of 5 percent, so the Live Activity on the iPhone changes more often.
You do not need it for the messages about the end of a print.

```
helper ── reads ──► Bambuddy ◄── message of a connected app ── helper
                       │
                       └── webhook ──► layerbay-push ──► Apple ──► iPhone
```

## Setup

1. Switch on "Without a delay" in the settings of the Layerbay app.
2. In Bambuddy, open the notifications and look at the channel "Layerbay".
   "Messages from connected apps" must be on there and off for all other channels.
   Layerbay 0.4.2 switches it on by itself.
3. In Bambuddy, make an API key with the permissions "Read status" and "Send notifications" only.
4. Start the helper next to Bambuddy:

```yaml
services:
  layerbay-helper:
    image: python:3.14-alpine
    restart: unless-stopped
    network_mode: host
    environment:
      BAMBUDDY_URL: http://127.0.0.1:8000
      BAMBUDDY_API_KEY: ${LAYERBAY_HELPER_KEY}
    volumes:
      - ./layerbay_helper.py:/layerbay_helper.py:ro
    command: python3 -u /layerbay_helper.py
    user: "65534"
    read_only: true
    cap_drop: [ALL]
```

The helper reads the printers each 30 seconds during a print and each minute without one.
Its log has no name of a print.
