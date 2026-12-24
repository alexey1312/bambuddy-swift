#!/usr/bin/env python3
"""Checks five rules that no linter knows.

1. The core has no interface: its modules import no UI framework.
2. Each text of the interface is in the catalog and has all languages.
3. The web view reads only the address of the page: no scripts, no content, no cookies, no downloads.
4. The module for Android names its platforms: Skip ignores the code in `#if !os(macOS)`.
5. A confirmation uses `question(_:onCancel:)`: Skip closes the dialog before it calls the button.
"""

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CORE = ["ReflexKit", "ReflexServer", "BambuddyAPI", "BambuddyDemo", "BambuddyCore"]
FORBIDDEN = {"SwiftUI", "UIKit", "AppKit", "WatchKit", "Combine", "ActivityKit", "SkipFuse", "SkipFuseUI", "Observation"}
LANGUAGES = ["ru", "kk"]
CATALOG = ROOT / "Sources/LayerbayUI/Resources/Localizable.xcstrings"
KEY = re.compile(r'\bL\(\s*"((?:[^"\\]|\\.)*)"')
VALUE = re.compile(r"%\d")

errors = []
for module in CORE:
    for path in (ROOT / "Sources" / module).rglob("*.swift"):
        for name in re.findall(r"^\s*(?:@\w+\s+)*import\s+(\w+)", path.read_text(), re.M):
            if name in FORBIDDEN:
                errors.append(f"{path.relative_to(ROOT)}: the core must not import {name}")

strings = json.loads(CATALOG.read_text())["strings"]
used = set()
for module in ["LayerbayUI", "LayerbayTV", "LayerbayWatch", "LayerbayWidget"]:
    for path in (ROOT / "Sources" / module).rglob("*.swift"):
        for key in KEY.findall(path.read_text()):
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
        elif sorted(VALUE.findall(value)) != sorted(VALUE.findall(key)):
            errors.append(f"catalog: \"{key}\" has different values in {language}")

# The app shows the site of a different owner. See Sources/LayerbayUI/Maker/SiteView.swift.
BEYOND = re.compile(
    r"evaluateJavaScript|callAsyncJavaScript|WKUserScript|addUserScript|ScriptMessage|addJavascriptInterface"
    r"|httpCookieStore|getCookie|HTTPCookieStorage|WKDownload\b|createPDF|createWebArchive|takeSnapshot|javascript:"
)
for path in (ROOT / "Sources").rglob("*.swift"):
    text = path.read_text()
    if re.search(r"^\s*import (WebKit|android\.webkit)", text, re.M):
        for word in sorted(set(BEYOND.findall(text))):
            errors.append(f"{path.relative_to(ROOT)}: the web view must not use {word}")

# Skip makes no Android view and no environment value from such code. The app then has an empty place or stops.
for path in (ROOT / "Sources/LayerbayUI").rglob("*.swift"):
    for name in re.findall(r"#(?:if|elseif)\b.*!os\((?!Android\))(\w+)\)", path.read_text()):
        errors.append(f"{path.relative_to(ROOT)}: Skip ignores `#if !os({name})`. Write the list of platforms with os(Android)")

    for start in re.finditer(r"\.(?:confirmationDialog|alert)\(", path.read_text()):
        if "isPresented: question(" not in path.read_text()[start.end() : start.end() + 200]:
            errors.append(f"{path.relative_to(ROOT)}: use question(_:onCancel:) for the binding of a dialog")

print("\n".join(errors) or f"The core is clean. The catalog has {len(strings)} texts.")
sys.exit(bool(errors))
