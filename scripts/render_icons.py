"""Renders the icons and the mark to PNG files. The paths come from docs/design/index.html."""

import io
import json
import pathlib
import re

from PIL import Image
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = ROOT / "Sources/LayerbayUI/Resources/Module.xcassets"
PAGE = (ROOT / "docs/design/index.html").read_text()
BLOCK = PAGE[PAGE.index("const paths="):]
PATHS = dict(re.findall(r"(\w+):'([^']+)'", BLOCK[: BLOCK.index("\n}")]))
HEART = "M12 21C5 16 2 12 2 8a5 5 0 0 1 10-1.500A5 5 0 0 1 22 8c0 4-3 8-10 13Z"
GEAR = (
    "M10.3 5.1L10.5 2.7L13.5 2.7L13.7 5.1L15.7 5.9L17.5 4.4L19.6 6.5L18.1 8.3L18.9 10.3L21.3 10"
    ".5L21.3 13.5L18.9 13.7L18.1 15.7L19.6 17.5L17.5 19.6L15.7 18.1L13.7 18.9L13.5 21.3L10.5 21"
    ".3L10.3 18.9L8.3 18.1L6.5 19.6L4.4 17.5L5.9 15.7L5.1 13.7L2.7 13.5L2.7 10.5L5.1 10.3L5.9 8"
    ".3L4.4 6.5L6.5 4.4L8.3 5.9ZM12 8.800a3.200 3.200 0 1 0 0 6.400 3.200 3.200 0 0 0 0-6.400Z"
)
NAMES = {
    "printers": "printers", "queue": "queue", "archive": "archive", "filament": "filament", "chevron": "chevron",
    "down": "down", "up": "up", "more": "more", "warning": "warning", "check": "done", "light": "light",
    "speed": "speed", "pause": "pause", "stop": "stop", "play": "play", "clock": "clock", "nozzle": "nozzle",
    "bed": "bed", "chamber": "chamber", "layers": "layers", "server": "server", "repeatprint": "repeat",
    "gear": "gear", "close": "close", "camera": "camera", "plate": "focus", "minus": "minus", "plus": "plus",
}
SOLID = {"pause", "stop", "play", "heartfilled"}


def write(name, data, template):
    folder = ASSETS / f"{name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    (folder / f"{name}.png").write_bytes(data)
    contents = {"images": [{"filename": f"{name}.png", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}
    if template:
        contents["properties"] = {"template-rendering-intent": "template"}
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


with sync_playwright() as p:
    browser = p.chromium.launch(channel="chrome")
    page = browser.new_page()

    def render(svg, size):
        page.set_viewport_size({"width": size, "height": size})
        page.set_content(f"<style>*{{margin:0}}svg{{width:{size}px;height:{size}px;display:block}}</style>{svg}")
        return page.screenshot(omit_background=True)

    drawings = {name: PATHS[source] for name, source in NAMES.items()}
    drawings["gear"] = GEAR
    drawings["heart"] = drawings["heartfilled"] = HEART
    drawings["remove"] = "M4 6h16M9 6V3h6v3M6 6l1 15h10l1-15M10 10v7M14 10v7"
    drawings |= {
        "eye": "M2 12c3-5 6.500-7 10-7s7 2 10 7c-3 5-6.500 7-10 7s-7-2-10-7ZM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6Z",
        "expand": "M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5",
        "globe": "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18ZM3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18",
        "link": "M10 14 14 10M8 11l-3 3a3.500 3.500 0 0 0 5 5l3-3M16 13l3-3a3.500 3.500 0 0 0-5-5l-3 3",
        "save": "M12 3v12M7 10l5 5 5-5M4 20h16",
        "back": "m15 4-8 8 8 8",
        "home": "M4 11 12 4l8 7v9h-5v-6H9v6H4Z",
        "outside": "M10 5H5v14h14v-5M14 4h6v6M20 4l-9 9",
        "models": "M12 3 20 7.500v9L12 21l-8-4.500v-9ZM4 7.500l8 4.500 8-4.500M12 12v9",
        "history": "M4 5v5h5M4.500 10a8 8 0 1 1-.5 4M12 8v4.500l3 2",
        "power": "M9 3v5M15 3v5M6 8h12v3a6 6 0 0 1-12 0ZM12 17v4",
        "care": "M20 7a5 5 0 0 1-7 5l-7 8-3-3 8-7a5 5 0 0 1 6-7l-3 3 1 3 3 1Z",
        "video": "M3 5h18v14H3ZM10 9l5 3-5 3Z",
        "skip": "M4 5h16v14H4ZM4 19 20 5",
        "move": "M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3",
        "slice": "M4 7h16M4 12h10M4 17h16M17 10l3 2-3 2",
    }
    for name, path in drawings.items():
        fill = "#000" if name in SOLID else "none"
        svg = (
            f'<svg viewBox="0 0 24 24" fill="{fill}" stroke="#000" stroke-width="1.8" stroke-linecap="round" '
            f'stroke-linejoin="round"><path d="{path}"/></svg>'
        )
        write(f"icon_{name}", render(svg, 96), True)

    mark = (ROOT / "docs/design/icon.svg").read_text()
    write("Mark", render(mark, 288), False)

    # The app icons are squares without round corners: each system cuts its own shape.
    full = re.sub(r'\brx="[^"]*"', "", mark)
    (ROOT / "docs/design/icon-1024.png").write_bytes(b"")
    data = render(full, 1024)
    Image.open(io.BytesIO(data)).convert("RGB").save(ROOT / "docs/design/icon-1024.png")
    browser.close()
