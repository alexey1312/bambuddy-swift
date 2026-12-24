"""Renders docs/images/cover.png, the picture of the README and of the links to the repository.

First make the screen in the size of the cover:
RENDER_SCALE=3 RENDER_LANGUAGE=en RENDER_SCREENS=<folder> swift test --filter 'ScreenTests/printers\\('
Then run this script with the path of printer-1-dark.png.
"""

import pathlib
import sys

from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
FOLDER = ROOT / "docs/design/cover"
if len(sys.argv) > 1:
    (FOLDER / "screen.png").write_bytes(pathlib.Path(sys.argv[1]).read_bytes())

with sync_playwright() as p:
    browser = p.chromium.launch(channel="chrome")
    page = browser.new_page(viewport={"width": 1280, "height": 640}, device_scale_factor=2)
    page.goto((FOLDER / "index.html").as_uri())
    page.wait_for_function("document.images[0].complete")
    page.screenshot(path=ROOT / "docs/images/cover.png")
    browser.close()
