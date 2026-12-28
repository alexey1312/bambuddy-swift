"""Renders the header and the search results card of the App Store page, and checks them.

Usage: render_store_cards.py [VERSION]. The files are in store/cards/VERSION.
The limits are from Apple, "Creative assets specifications" (read on 2026-12-28):
https://developer.apple.com/help/app-store-connect/reference/app-information/creative-assets-specifications/
.artifacts/store-cards has the same pictures with the frame of the safe area, only for a check.
"""

import io
import pathlib
import sys

from PIL import Image, ImageDraw
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
FOLDER = ROOT / "store/cards" / (sys.argv[1] if len(sys.argv) > 1 else "0.11.0")
CHECK = ROOT / ".artifacts/store-cards"
# element, file, size, safe area (x, y, width, height)
CARDS = [
    ("header", "header.png", (3840, 1646), (1097, 493, 1646, 661)),
    ("search", "search-results.png", (3840, 2560), (836, 765, 2168, 1030)),
]
BOXES = """card => [...card.querySelectorAll('[data-safe]')].map(e => {
  const a = e.getBoundingClientRect(), b = card.getBoundingClientRect()
  return [e.dataset.safe, a.left - b.left, a.top - b.top, a.right - b.left, a.bottom - b.top]
})"""

CHECK.mkdir(parents=True, exist_ok=True)
errors = []
with sync_playwright() as p:
    browser = p.chromium.launch(channel="chrome")
    page = browser.new_page(viewport={"width": 3840, "height": 4206})
    page.goto((FOLDER / "cards.html").as_uri())
    page.wait_for_function("[...document.images].every(i => i.complete && i.naturalWidth)")
    for element, name, size, (x, y, width, height) in CARDS:
        card = page.locator(f"#{element}")
        Image.open(io.BytesIO(card.screenshot())).convert("RGB").save(FOLDER / name, optimize=True)
        picture = Image.open(FOLDER / name)
        if picture.size != size or picture.mode != "RGB" or "transparency" in picture.info:
            errors.append(f"{name}: {picture.size} {picture.mode}, expected {size} RGB")
        frame = picture.copy()
        draw = ImageDraw.Draw(frame)
        draw.rectangle((x, y, x + width, y + height), outline="red", width=6)
        for what, left, top, right, bottom in card.evaluate(BOXES):
            draw.rectangle((left, top, right, bottom), outline="blue", width=3)
            if left < x or top < y or right > x + width or bottom > y + height:
                errors.append(f"{name}: {what} is out of the safe area: {left:.0f} {top:.0f} {right:.0f} {bottom:.0f}")
        frame.save(CHECK / name)
        print(name, picture.size, picture.mode, (FOLDER / name).stat().st_size, "bytes")
    browser.close()
sys.exit("\n".join(errors) or 0)
