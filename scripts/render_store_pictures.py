"""Draws the pictures of the App Store page for the Mac and the Apple TV.

Usage: render_store_pictures.py VERSION PLATFORM (mac or tv). See docs/app-store.md.
The screens come from store_pictures_mac.sh or store_pictures_tv.sh, in .artifacts/apple/store-PLATFORM.
The result is in store/pictures/VERSION/PLATFORM/LANGUAGE.
"""

import io
import json
import pathlib
import sys

from PIL import Image
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
SIZES = {"tv": (3840, 2160), "mac": (2880, 1800)}
version, platform = sys.argv[1:]
size = SIZES[platform]
source = ROOT / "store/pictures"
cards = json.loads((source / version / f"{platform}.json").read_text())
errors = []
with sync_playwright() as p:
    page = p.chromium.launch(channel="chrome").new_page(viewport={"width": size[0], "height": size[1]})
    for language, folder in {"en": "en-US", "ru": "ru"}.items():
        out = source / version / platform / folder
        out.mkdir(parents=True, exist_ok=True)
        for number, card in enumerate(cards, 1):
            screen = ROOT / f".artifacts/apple/store-{platform}/{language}/{card['file']}.png"
            page.goto((source / "cards.html").as_uri())
            page.evaluate("a => draw(...a)", [card, language, platform, screen.as_uri()])
            page.wait_for_function("[...document.images].every(i => i.complete && i.naturalWidth)")
            page.wait_for_timeout(300)
            right, wide = page.evaluate(
                "() => { const e = document.querySelector('h1'); return [e.getBoundingClientRect().right, e.scrollWidth - e.clientWidth] }"
            )
            name = f"{number}-{card['file'].split('-', 1)[1]}.png"
            if right > size[0] or wide > 0:
                errors.append(f"{language} {name}: the title does not fit")
            # The App Store refuses a picture with transparency.
            Image.open(io.BytesIO(page.screenshot())).convert("RGB").save(out / name)
sys.exit("\n".join(errors) or 0)
