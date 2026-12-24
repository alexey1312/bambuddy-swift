#!/usr/bin/env python3
"""Sends the progress of each print to the Layerbay app in steps of 5 percent.

Bambuddy itself sends the progress at 25, 50 and 75 percent only. This program reads the printers
and gives the steps in between to Bambuddy as a message of a connected app. Bambuddy sends it through
the channel "Layerbay", which the app made. So this program never knows the address of a phone.

It needs only Python. The settings come from the environment:

BAMBUDDY_URL      for example http://127.0.0.1:8000
BAMBUDDY_API_KEY  a key with the permissions "Read status" and "Send notifications" only
"""

import json
import os
import signal
import sys
import threading
import urllib.error
import urllib.request

STEP = 5
CHANNEL = "Layerbay"
# Bambuddy sends these steps itself.
OWN_STEPS = {25, 50, 75}
SECONDS_PRINTING = 30
SECONDS_IDLE = 60


class Bambuddy:
    def __init__(self, url, key):
        self.url = url.rstrip("/") + "/api/v1/"
        self.key = key

    def call(self, path, body=None):
        request = urllib.request.Request(
            self.url + path,
            data=None if body is None else json.dumps(body).encode(),
            headers={"X-API-Key": self.key, "Content-Type": "application/json"},
        )
        with urllib.request.urlopen(request, timeout=20) as answer:
            return json.load(answer)

    def printers(self):
        """The name and the status of each active printer that answers."""
        for printer in self.call("printers/"):
            if printer.get("is_active", True):
                yield printer["name"], self.call(f"printers/{printer['id']}/status")

    def channels(self):
        return self.call("notifications/app-message/channels")

    def send(self, message):
        self.call("notifications/app-message", {"title": CHANNEL, "message": json.dumps(message)})


def number(value):
    return value if isinstance(value, (int, float)) and not isinstance(value, bool) else None


class Progress:
    """Remembers the last step of each printer and finds the next message."""

    def __init__(self):
        self.seen = {}

    def message(self, name, status):
        state = str(status.get("state") or "").upper()
        if not status.get("connected") or state not in ("RUNNING", "PAUSE"):
            # An offline printer keeps its entry: it can come back with the same print.
            if status.get("connected"):
                self.seen.pop(name, None)
            return None
        job = status.get("subtask_name") or status.get("current_print") or name
        progress = min(max(number(status.get("progress")) or 0, 0), 100)
        step = int(progress // STEP) * STEP
        old = self.seen.get(name)
        self.seen[name] = (job, step, state)
        # After a start of this program, the first look at a print sends nothing.
        if state != "RUNNING" or old is None or old[0] != job:
            return None
        continues = old[2] == "PAUSE"
        if not continues and (step <= old[1] or step in OWN_STEPS or step == 100):
            return None
        message = {"layerbay": 1, "printer": name, "job": job, "progress": int(progress)}
        for field, source in (("minutes", "remaining_time"), ("layer", "layer_num"), ("layers", "total_layers")):
            value = number(status.get(source))
            if value and value > 0:
                message[field] = int(value)
        return message

    @property
    def is_printing(self):
        return bool(self.seen)


def refusal(channels):
    """Why no message goes out now, or None. A different channel would get a message for each step."""
    others = sorted({item["name"] for item in channels if item["name"] != CHANNEL})
    if others:
        return f"Switch off \"Messages from connected apps\" for: {', '.join(others)}"
    if not channels:
        return "No phone has the messages without a delay. Switch them on in the Layerbay app"
    return None


def look(server, progress, log):
    messages = [message for name, status in server.printers() if (message := progress.message(name, status))]
    if not messages:
        return
    reason = refusal(server.channels())
    if reason:
        log(reason)
        return
    for message in messages:
        server.send(message)
        # The log has no name of a print.
        log(f"Sent {message['progress']} percent")


def main():
    url, key = os.environ.get("BAMBUDDY_URL"), os.environ.get("BAMBUDDY_API_KEY")
    if not url or not key:
        sys.exit("Set BAMBUDDY_URL and BAMBUDDY_API_KEY")
    end = threading.Event()
    for name in (signal.SIGTERM, signal.SIGINT):
        signal.signal(name, lambda *_: end.set())
    last = None

    def log(text):
        nonlocal last
        # The same problem returns with each look, so it appears one time.
        if text != last:
            print(text, flush=True)
        last = text

    server, progress = Bambuddy(url, key), Progress()
    log("Started")
    while not end.is_set():
        try:
            look(server, progress, log)
        except urllib.error.HTTPError as error:
            log(f"Bambuddy refused the request: HTTP {error.code}")
        except (OSError, ValueError, KeyError, TypeError) as error:
            log(f"Bambuddy does not answer: {type(error).__name__}")
        end.wait(SECONDS_PRINTING if progress.is_printing else SECONDS_IDLE)


if __name__ == "__main__":
    main()
