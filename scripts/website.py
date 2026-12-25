#!/usr/bin/env python3
"""Makes and checks the site of Layerbay. It needs only Python.

website.py build   writes the site to .artifacts/site
website.py check   compares the site with the app and looks for mistakes
website.py serve   builds the site and shows it at http://localhost:8123

`site/site.json` has the values that change with a release:
version       the version of the app; the check compares it with Skip.env and Apps/Project.swift
address       the public address of the site
appStore      null before the publication, then the address on apps.apple.com
notReleased   words that must not be on the page before their function is available to people
"""

import functools
import html.parser
import http.server
import json
import pathlib
import re
import shutil
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
SPOOLS = ["lagoon", "ocean", "tangerine", "lemon", "cherry"]


def luminance(color):
    channels = [int(color[i : i + 2], 16) / 255 for i in (1, 3, 5)]
    linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]


def ratio(one, two):
    high, low = sorted((luminance(one), luminance(two)), reverse=True)
    return (high + 0.05) / (low + 0.05)


def mix(color, other, share):
    parts = [(int(color[i : i + 2], 16), int(other[i : i + 2], 16)) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(a + (b - a) * share):02X}" for a, b in parts)


def readable(color, surfaces, end, minimum, step):
    """The rule "Filament color and contrast" of docs/design/DESIGN.md."""
    share = 0.0
    while share < 1:
        result = mix(color, end, share)
        if all(ratio(result, surface) >= minimum for surface in surfaces):
            return result
        share += step
    return end


def tokens_css(tokens):
    color, contrast = tokens["color"], tokens["contrast"]

    def names(scheme):
        return "".join("--" + re.sub("([A-Z])", r"-\1", k).lower() + f":{v};" for k, v in color[scheme].items())

    def spool(name, scheme):
        raw, own = color["filament"][name], color[scheme]
        dark = scheme == "dark"
        glow = mix(own["group"] if dark else own["base"], raw, 0.16 if dark else 0.24)
        surfaces = [own["base"], own["group"], glow]
        accent = own["accent"]
        if name != "lagoon" or any(ratio(accent, s) < contrast["text"] for s in surfaces):
            start = raw if name != "lagoon" else accent
            accent = readable(start, surfaces, "#FFFFFF" if dark else "#000000", contrast["text"], contrast["adjustmentStep"])
        return f"--filament:{raw};--glow:{glow};--accent:{accent};"

    def scheme_css(scheme):
        chosen = "".join(f":root:has(#spool-{n}:checked){{{spool(n, scheme)}}}" for n in SPOOLS)
        return f":root{{{names(scheme)}{spool('lagoon', scheme)}}}{chosen}"

    radius = "".join(f"--radius-{k}:{v}px;" for k, v in tokens["radius"].items())
    spools = "".join(f"--spool-{n}:{color['filament'][n]};" for n in SPOOLS)
    font = f"--font:{tokens['type']['apple'].replace('system-ui, sans-serif', tokens['type']['android'])};"
    motion = f"--sweep:{tokens['motion']['durationMs']['sweep']}ms;--change:{tokens['motion']['durationMs']['change']}ms;"
    return (
        "/* Made by scripts/website.py from docs/design/tokens.json. */\n"
        f":root{{color-scheme:light dark;{radius}{spools}{font}{motion}--enter:{tokens['motion']['enter']};}}\n"
        f"{scheme_css('light')}\n@media (prefers-color-scheme:dark){{{scheme_css('dark')}}}\n"
    )


def fill(template, values):
    def block(match):
        return match[3] if bool(values[match[2]]) == (match[1] == "#") else ""

    text = re.sub(r"\{\{([#^])(\w+)\}\}(.*?)\{\{/\2\}\}", block, template, flags=re.S)
    return re.sub(r"\{\{(\w+)\}\}", lambda m: str(values[m[1]]), text)


def build(out, root=ROOT):
    if out.exists():
        shutil.rmtree(out)
    values = json.loads((root / "site/site.json").read_text())
    shutil.copytree(root / "site", out, ignore=shutil.ignore_patterns("site.json", ".DS_Store"))
    (out / "index.html").write_text(fill((root / "site/index.html").read_text(), values))
    (out / "tokens.css").write_text(tokens_css(json.loads((root / "docs/design/tokens.json").read_text())))
    shutil.copy(root / "docs/design/icon.svg", out / "icon.svg")
    shutil.copy(root / "docs/images/cover.png", out / "images/cover.png")


def app_versions(root=ROOT):
    places = {
        "Skip.env": r"^MARKETING_VERSION = (\S+)$",
        "Apps/Project.swift": r'"MARKETING_VERSION": "([^"]+)"',
    }
    found = {}
    for name, pattern in places.items():
        match = re.search(pattern, (root / name).read_text(), re.M)
        found[name] = match[1] if match else None
    return found


class Page(html.parser.HTMLParser):
    """Collects the files that the browser loads, the anchors, and the images without a size or a text."""

    def __init__(self):
        super().__init__()
        self.loads, self.anchors, self.ids, self.poor = [], [], set(), []

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        self.ids.add(a.get("id"))
        if tag == "a" and (a.get("href") or "").startswith("#"):
            self.anchors.append(a["href"][1:])
        if tag == "link" and a.get("rel") != "canonical":
            self.loads.append(a.get("href"))
        if a.get("src"):
            self.loads.append(a["src"])
        self.loads += [part.split()[0] for part in (a.get("srcset") or "").split(",") if part.strip()]
        if tag == "img" and not ("alt" in a and a.get("width") and a.get("height")):
            self.poor.append(a.get("src"))


def problems(root=ROOT):
    values = json.loads((root / "site/site.json").read_text())
    errors = []
    for name, version in app_versions(root).items():
        if version != values["version"]:
            errors.append(
                f"the site describes {values['version']}, but {name} has {version}. "
                "Follow .claude/skills/layerbay-site/SKILL.md",
            )
    store = values["appStore"]
    if store is not None and not store.startswith("https://apps.apple.com/"):
        errors.append("site.json: appStore must be null or an address on apps.apple.com")
    with tempfile.TemporaryDirectory() as folder:
        out = pathlib.Path(folder) / "site"
        build(out, root)
        text = (out / "index.html").read_text()
        for word in values["notReleased"]:
            if word.lower() in text.lower():
                errors.append(f'index.html: "{word}" is in notReleased, so the page must not name it')
        if store is None and "apps.apple.com" in text:
            errors.append("index.html: a link to the App Store, but the app is not published")
        page = Page()
        page.feed(text)
        loads = page.loads
        for sheet in out.glob("*.css"):
            loads += re.findall(r"url\(\s*['\"]?([^'\")]+)", sheet.read_text())
        for item in loads:
            if re.match(r"(\w+:)?//|\w+:", item):
                errors.append(f"the page loads {item}: all files must come from the site itself")
            elif not (out / item).is_file():
                errors.append(f"the file {item} is missing")
        errors += [f"index.html: no target for #{name}" for name in page.anchors if name not in page.ids]
        errors += [f"index.html: {src} needs alt, width and height" for src in page.poor]
    return errors


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else "check"
    out = ROOT / ".artifacts/site"
    if command == "check":
        errors = problems()
        print("\n".join(errors) or "The site is correct and has the version of the app.")
        sys.exit(1 if errors else 0)
    if command not in ("build", "serve"):
        sys.exit(__doc__)
    build(out)
    print(out)
    if command == "serve":
        handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=out)
        print("http://localhost:8123")
        http.server.ThreadingHTTPServer(("127.0.0.1", 8123), handler).serve_forever()


if __name__ == "__main__":
    main()
