#!/usr/bin/env python3
"""Checks two rules that no linter knows.

1. The core has no interface: its modules import no UI framework.
2. Each text of the interface is in the catalog and has all languages.
"""

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CORE = ["ReflexKit", "ReflexServer", "BambuddyAPI", "BambuddyDemo", "BambuddyCore"]
FORBIDDEN = {"SwiftUI", "UIKit", "AppKit", "WatchKit", "Combine", "ActivityKit", "SkipFuse", "SkipFuseUI", "Observation"}
LANGUAGES = ["ru"]
CATALOG = ROOT / "Sources/LayerbayUI/Resources/Localizable.xcstrings"
KEY = re.compile(r'\bText\.app\(\s*"((?:[^"\\]|\\.)*)"|\bL\(\s*"((?:[^"\\]|\\.)*)"')

errors = []
for module in CORE:
    for path in (ROOT / "Sources" / module).rglob("*.swift"):
        for name in re.findall(r"^\s*(?:@\w+\s+)*import\s+(\w+)", path.read_text(), re.M):
            if name in FORBIDDEN:
                errors.append(f"{path.relative_to(ROOT)}: the core must not import {name}")

strings = json.loads(CATALOG.read_text())["strings"]
used = set()
for module in ["LayerbayUI", "LayerbayTV", "LayerbayWatch"]:
    for path in (ROOT / "Sources" / module).rglob("*.swift"):
        for groups in KEY.findall(path.read_text()):
            key = next(g for g in groups if g)
            used.add(key)
            if key not in strings:
                errors.append(f"{path.relative_to(ROOT)}: the catalog does not have \"{key}\"")
for key, entry in strings.items():
    if key not in used:
        errors.append(f"catalog: no source uses \"{key}\"")
    for language in LANGUAGES:
        value = entry.get("localizations", {}).get(language, {}).get("stringUnit", {}).get("value", "")
        if not value:
            errors.append(f"catalog: \"{key}\" has no text for {language}")
        elif sorted(re.findall(r"%(?:\d\$)?[@d]", value)) != sorted(re.findall(r"%(?:\d\$)?[@d]", key)):
            errors.append(f"catalog: \"{key}\" has different values in {language}")

print("\n".join(errors) or f"The core is clean. The catalog has {len(strings)} texts.")
sys.exit(bool(errors))
