#!/usr/bin/env python3
"""Writes the text catalog from the keys in the sources and from scripts/translations_*.json."""

import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
KEY = re.compile(r'\bL\(\s*"((?:[^"\\]|\\.)*)"')
translations = {
    language: json.loads((ROOT / f"scripts/translations_{language}.json").read_text()) for language in ["kk", "ru"]
}
keys = set()
for module in ["LayerbayUI", "LayerbayTV", "LayerbayWatch", "LayerbayWidget"]:
    for path in (ROOT / "Sources" / module).rglob("*.swift"):
        keys.update(KEY.findall(path.read_text()))


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


strings = {}
for key in sorted(keys):
    languages = {"en": unit(key)}
    for language, texts in translations.items():
        if key in texts:
            languages[language] = unit(texts[key])
    strings[key] = {"extractionState": "manual", "localizations": languages}
for language, texts in translations.items():
    for key in sorted(set(texts) - keys):
        print(f"not used in {language}: {key}")
catalog = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
path = ROOT / "Sources/LayerbayUI/Resources/Localizable.xcstrings"
path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n")
