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
# A 3D printer: the frame with a hole, the beam with the nozzle, and three layers on the bed.
# The hole has the opposite direction of the other shapes.
PRINTER = (
    "M5.500 3H18.500A2.500 2.500 0 0 1 21 5.500V18.500A2.500 2.500 0 0 1 18.500 21H5.500A2.500 2.500 0 0 1 3 18.500V5.500"
    "A2.500 2.500 0 0 1 5.500 3ZM5.500 4.500A1 1 0 0 0 4.500 5.500V18.500A1 1 0 0 0 5.500 19.500H18.500A1 1 0 0 0 19.500 18.500"
    "V5.500A1 1 0 0 0 18.500 4.500ZM4 7H20V8.300H4ZM9.900 6H14.100V9.600L12.700 11.400H11.300L9.900 9.600Z"
    "M10.300 13H13.700V14.300H10.300ZM9 15.100H15V16.400H9ZM7.700 17.200H16.300V18.500H7.700Z"
)


def symbol(name, path):
    """Writes a symbol of Apple with one weight. It is as high as a square symbol of the system."""
    left = 1400
    guides, shapes = [], []
    # A size without a drawing is empty on the screen: the sidebar of an iPad uses the large one.
    for row, base, size in (("S", 696, 82), ("M", 1126, 104), ("L", 1556, 133)):
        top = round(base - 70.459, 3)
        scale = size / 18  # The drawing goes from 3 to 21.
        shift = f"translate({left - 3 * scale:.3f} {(base + top) / 2 - 12 * scale:.3f}) scale({scale:.4f})"
        guides += [
            f'<line id="Baseline-{row}" x1="263" x2="3036" y1="{base}" y2="{base}" stroke="#27AAE1"/>',
            f'<line id="Capline-{row}" x1="263" x2="3036" y1="{top}" y2="{top}" stroke="#27AAE1"/>',
            f'<line id="left-margin-Regular-{row}" x1="{left - 8}" x2="{left - 8}" y1="{base - 96}" y2="{base + 24}" stroke="#00AEEF"/>',
            f'<line id="right-margin-Regular-{row}" x1="{left + size + 8}" x2="{left + size + 8}" y1="{base - 96}" y2="{base + 24}" stroke="#00AEEF"/>',
        ]
        shapes.append(f'<g id="Regular-{row}"><path transform="{shift}" d="{path}"/></g>')
    lines, drawings = "\n  ".join(guides), "\n  ".join(shapes)
    svg = f"""<?xml version="1.0" encoding="UTF-8"?>
<svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="3300" height="2200">
 <g id="Notes"><text id="template-version" x="3036" y="1933">Template v.3.0</text></g>
 <g id="Guides">
  {lines}
 </g>
 <g id="Symbols">
  {drawings}
 </g>
</svg>
"""
    folder = ASSETS / f"{name}.symbolset"
    folder.mkdir(parents=True, exist_ok=True)
    (folder / f"{name}.svg").write_text(svg)
    contents = {"info": {"author": "xcode", "version": 1}, "symbols": [{"filename": f"{name}.svg", "idiom": "universal"}]}
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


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
    drawings["printers"] = PRINTER
    symbol("printer3d", PRINTER)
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
        "wifi": "M2.500 9a14 14 0 0 1 19 0M6 13a9 9 0 0 1 12 0M9.300 16.800a4 4 0 0 1 5.400 0M12 20.200h.01",
        "lock": "M6 11h12v9H6ZM8.500 11V7.500a3.500 3.500 0 0 1 7 0V11M12 14.500v2",
        "scan": "M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5M8 8h3v3H8ZM13 13h3v3h-3ZM14 8h2v2M8 14v2h2",
        "tag": "M6 10a4 4 0 0 1 0 4M10 7.500a8 8 0 0 1 0 9M14 5a13 13 0 0 1 0 14",
        "slice": "M4 7h16M4 12h10M4 17h16M17 10l3 2-3 2",
    }
    for name, path in drawings.items():
        fill = "#000" if name in SOLID or name == "printers" else "none"
        line = 0 if name == "printers" else 1.8
        svg = (
            f'<svg viewBox="0 0 24 24" fill="{fill}" stroke="#000" stroke-width="{line}" stroke-linecap="round" '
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
