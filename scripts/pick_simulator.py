#!/usr/bin/env python3
"""Prints the newest simulator type or runtime for a name. The input is the JSON of simctl."""

import json
import re
import sys

kind, name = sys.argv[1:]
data = json.load(sys.stdin)
if kind == "type":
    found = [d["identifier"] for d in data["devicetypes"] if re.search(name, d["name"])]
    found.sort(key=lambda text: [int(n) for n in re.findall(r"\d+", text)])
else:
    found = [r["identifier"] for r in data["runtimes"] if r["platform"] == name and r["isAvailable"]]
if not found:
    sys.exit(f"No simulator {kind} for {name}")
print(found[-1])
