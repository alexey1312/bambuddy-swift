"""Makes the app icons of each platform from docs/design/icon-1024.png and icon.svg."""

import io
import json
import pathlib
import re

from PIL import Image, ImageDraw
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
FULL = Image.open(ROOT / "docs/design/icon-1024.png")
MARK = (ROOT / "docs/design/icon.svg").read_text()
INFO = {"author": "xcode", "version": 1}


def contents(folder, **values):
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps({**values, "info": INFO}, indent=2) + "\n")


def catalog(app):
    path = ROOT / "Apps" / app / "Assets.xcassets"
    contents(path)
    return path


# iPhone, iPad and Mac
icons = catalog("Layerbay") / "AppIcon.appiconset"
images = [{"filename": "ios.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}]
for points in (16, 32, 128, 256, 512):
    for scale in (1, 2):
        side = points * scale
        canvas = Image.new("RGBA", (1024, 1024))
        shape = Image.new("L", (824, 824))
        ImageDraw.Draw(shape).rounded_rectangle((0, 0, 823, 823), 185, fill=255)
        canvas.paste(FULL.resize((824, 824), Image.LANCZOS), (100, 100), shape)
        images.append({
            "filename": f"mac-{side}.png", "idiom": "mac", "scale": f"{scale}x", "size": f"{points}x{points}",
        })
        contents(icons)
        canvas.resize((side, side), Image.LANCZOS).save(icons / f"mac-{side}.png")
contents(icons, images=images)
FULL.save(icons / "ios.png")

# Watch
icons = catalog("LayerbayWatch") / "AppIcon.appiconset"
contents(icons, images=[{"filename": "watch.png", "idiom": "universal", "platform": "watchos", "size": "1024x1024"}])
FULL.save(icons / "watch.png")

# Apple TV: the mark is one layer in front of the background
layers = re.sub(r"<rect[^>]*/>", "", MARK)
with sync_playwright() as p:
    browser = p.chromium.launch(channel="chrome")
    page = browser.new_page(viewport={"width": 1536, "height": 1536})
    page.set_content(f"<style>*{{margin:0}}svg{{width:1536px;height:1536px;display:block}}</style>{layers}")
    mark = Image.open(io.BytesIO(page.screenshot(omit_background=True)))
    browser.close()


def tv(size, front, back):
    image = Image.new("RGBA", size, "#102A2B" if back else (0, 0, 0, 0))
    if front:
        side = int(size[1] * 0.94)
        scaled = mark.resize((side, side), Image.LANCZOS)
        image.alpha_composite(scaled, ((size[0] - side) // 2, (size[1] - side) // 2))
    return image.convert("RGB") if back else image


brand = catalog("LayerbayTV") / "AppIcon.brandassets"
assets = []
for name, width, height, scales in [("App Icon", 400, 240, (1, 2)), ("App Icon - App Store", 1280, 768, (1,))]:
    stack = brand / f"{name}.imagestack"
    contents(stack, layers=[{"filename": "Front.imagestacklayer"}, {"filename": "Back.imagestacklayer"}])
    for layer in ("Front", "Back"):
        contents(stack / f"{layer}.imagestacklayer")
        folder = stack / f"{layer}.imagestacklayer" / "Content.imageset"
        contents(folder, images=[{"filename": f"{s}x.png", "idiom": "tv", "scale": f"{s}x"} for s in scales])
        for scale in scales:
            tv((width * scale, height * scale), layer == "Front", layer == "Back").save(folder / f"{scale}x.png")
    assets.append({
        "filename": f"{name}.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": f"{width}x{height}",
    })
for name, role, width in [("Top Shelf Image", "top-shelf-image", 1920), ("Top Shelf Image Wide", "top-shelf-image-wide", 2320)]:
    folder = brand / f"{name}.imageset"
    contents(folder, images=[{"filename": f"{s}x.png", "idiom": "tv", "scale": f"{s}x"} for s in (1, 2)])
    for scale in (1, 2):
        tv((width * scale, 720 * scale), True, True).save(folder / f"{scale}x.png")
    assets.append({"filename": f"{name}.imageset", "idiom": "tv", "role": role, "size": f"{width}x720"})
contents(brand, assets=assets)

# Android: an adaptive icon. The visible circle is the middle 66 of 108 points.
res = ROOT / "Android/app/src/main/res"
for density, scale in [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)]:
    folder = res / f"mipmap-{density}"
    side = int(108 * scale)
    inner = int(side * 0.68)
    front = Image.new("RGBA", (side, side))
    front.alpha_composite(mark.resize((inner, inner), Image.LANCZOS), ((side - inner) // 2, (side - inner) // 2))
    front.save(folder / "ic_launcher_foreground.png")
    single = Image.new("RGBA", (side, side), "white")
    single.putalpha(front.getchannel("A"))
    single.save(folder / "ic_launcher_monochrome.png")
    Image.new("RGB", (side, side), "#102A2B").save(folder / "ic_launcher_background.png")
    FULL.resize((int(48 * scale), int(48 * scale)), Image.LANCZOS).save(folder / "ic_launcher.png")
