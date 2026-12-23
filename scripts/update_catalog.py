#!/usr/bin/env python3
"""Writes the text catalog from the keys in the sources and from scripts/translations_ru.json."""

import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
KEY = re.compile(r'\bL\(\s*"((?:[^"\\]|\\.)*)"')
russian = json.loads((ROOT / "scripts/translations_ru.json").read_text())
keys = set()
for module in ["LayerbayUI", "LayerbayTV", "LayerbayWatch"]:
    for path in (ROOT / "Sources" / module).rglob("*.swift"):
        keys.update(KEY.findall(path.read_text()))


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


strings = {}
for key in sorted(keys):
    languages = {"en": unit(key)}
    if key in russian:
        languages["ru"] = unit(russian[key])
    strings[key] = {"extractionState": "manual", "localizations": languages}
for key in sorted(set(russian) - keys):
    print(f"not used: {key}")
catalog = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
path = ROOT / "Sources/LayerbayUI/Resources/Localizable.xcstrings"
path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n")
