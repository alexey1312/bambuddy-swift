#!/usr/bin/env python3
"""Prints the middle point of the element with a text. The input is a uiautomator file."""

import re
import sys
import xml.etree.ElementTree as tree

wanted = sys.argv[1]
try:
    nodes = list(tree.fromstring(sys.stdin.read()).iter("node"))
except tree.ParseError:
    sys.exit(1)
found = [n for n in nodes if wanted in (n.get("text"), n.get("content-desc"))]
found += [n for n in nodes if wanted in n.get("text", "") or wanted in n.get("content-desc", "")]
if not found:
    sys.exit(1)
left, top, right, bottom = map(int, re.findall(r"\d+", found[0].get("bounds")))
print((left + right) // 2, (top + bottom) // 2)
