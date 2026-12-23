#!/usr/bin/env python3
"""Prints the newest runtime of a platform and its newest device with a name. The input is `simctl list runtimes -j`."""

import json
import re
import sys

platform, name = sys.argv[1:]


def numbers(text):
    return [int(number) for number in re.findall(r"\d+", text)]


runtimes = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == platform and r["isAvailable"]]
for runtime in sorted(runtimes, key=lambda r: numbers(r["version"]), reverse=True):
    devices = [d for d in runtime["supportedDeviceTypes"] if re.search(name, d["name"])]
    if devices:
        device = max(devices, key=lambda d: numbers(d["name"]))
        print(device["identifier"], runtime["identifier"])
        break
else:
    sys.exit(f"No simulator {name} for {platform}")
