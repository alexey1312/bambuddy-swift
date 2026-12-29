"""Makes the icons that a person can select on an iPhone, as documents of Icon Composer, and their pictures.

Run it on a Mac with Xcode:
mise x uv -- uv run --no-project --with shapely==2.1.2 --with pillow python3 scripts/render_alternate_icons.py

The unit is 1/256 of the icon, as in docs/design/icon.svg. Each icon is the same mark:
a top layer with an opening, and two layers below it, in one isometric view.
"""

import json
import math
import pathlib
import shutil
import subprocess

from PIL import Image
from shapely.geometry import Polygon, LineString, Point, box
from shapely.ops import unary_union
from shapely import affinity as A

APP = pathlib.Path(__file__).resolve().parent.parent / "Apps/Layerbay"
OUT = APP / "Icons"
NAMES = []
K = 4
CX = 128


# --- files -----------------------------------------------------------------
def path(g):
    g = g.simplify(0.04)
    d = ""
    for p in g.geoms if hasattr(g, "geoms") else [g]:
        for r in [p.exterior, *p.interiors]:
            d += "M" + "L".join(f"{x * K:.1f} {y * K:.1f}" for x, y in list(r.coords)[:-1]) + "Z"
    return d


def svg(g, c):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><path fill="{c}" fill-rule="evenodd" d="{path(g)}"/></svg>\n'


def rgb(h):
    return "srgb:" + ",".join(f"{int(h[i : i + 2], 16) / 255:.5f}" for i in (1, 3, 5)) + ",1.00000"


def doc(name, bg, groups, dark=("#16201F", "#080D0D"), tr=0.12):
    """groups: front to back. A layer is (shape, color) or (shape, color, {'dark': color, 'tinted': color, 'glass': bool}).
    The Tinted and the Clear appearance use the lightness of 'tinted'."""
    assert len(groups) <= 4, name
    NAMES.append(name)
    d = OUT / ("AppIcon.icon" if name == "classic" else f"AppIcon-{name}.icon")
    shutil.rmtree(d, ignore_errors=True)
    (d / "Assets").mkdir(parents=True)
    G = []
    for i, g in enumerate(groups):
        L = []
        for j, (geo, c, *o) in enumerate(g):
            o = o[0] if o else {}
            f = f"{i}-{j}.svg"
            (d / "Assets" / f).write_text(svg(geo, c))
            l = {"name": f"{i}-{j}", "image-name": f, "glass": o.get("glass", True)}
            s = [{"appearance": a, "value": {"solid": rgb(o[a])}} for a in ("dark", "tinted") if a in o]
            if s:
                l["fill-specializations"] = s
            L.append(l)
        G.append(
            {
                "name": f"G{i}",
                "layers": L,
                "lighting": "individual",
                "specular": True,
                "shadow": {"kind": "neutral", "opacity": 0.4},
                "translucency": {"enabled": tr > 0, "value": tr},
            }
        )
    lin = lambda p: {"linear-gradient": [rgb(p[0]), rgb(p[1])]}
    (d / "icon.json").write_text(
        json.dumps(
            {
                "fill-specializations": [{"value": lin(bg)}, {"appearance": "dark", "value": lin(dark)}],
                "groups": G,
                "supported-platforms": {"squares": "shared"},
            },
            indent=2,
        )
        + "\n"
    )


# --- the mark ----------------------------------------------------------------
R = 9.5


def diamond(cy, hw, hh):
    return Polygon([(CX - hw, cy), (CX, cy - hh), (CX + hw, cy), (CX, cy + hh)])


def slab(cy, hw=85, hh=43.5, r=R, k=9):
    """A full layer. The front and the back corner are round, the side corners have the radius of a line end."""
    p = diamond(cy, hw, hh)
    side = [
        Polygon([(CX + s * hw, cy), (CX + s * hw * 0.5, cy - hh * 0.5), (CX + s * hw * 0.5, cy + hh * 0.5)])
        for s in (-1, 1)
    ]
    return unary_union([p.buffer(-k).buffer(k, quad_segs=24), *side]).buffer(r, quad_segs=24)


def edge(cy, hw=85, hh=43.5, r=R):
    """The visible front edge of a lower layer."""
    q = [(CX - 9 + 18 * t / 12, cy + hh - 4.6 + 2.5 * (1 - (t / 6 - 1) ** 2)) for t in range(13)]
    return LineString([(CX - hw, cy), *q, (CX + hw, cy)]).buffer(r, quad_segs=24)


OPEN = (41, 20)  # half width and half height of the opening
TOP, MID, LOW = slab(91), edge(127), edge(163)


def iso(g, cy, s):  # a drawing in -1..1, laid flat on a layer
    return A.translate(A.affine_transform(g, [42.5 * s, -42.5 * s, 19.5 * s, 19.5 * s, 0, 0]), CX, cy)


def put(g, x, y, sx, sy=None):
    return A.translate(A.scale(g, sx, sy or sx, origin=(0, 0)), x, y)


def seat(g, cy, hw=OPEN[0], hh=OPEN[1]):
    """Put an object into the opening: the front edges of the opening hide its foot."""
    return g.intersection(unary_union([box(0, 0, 256, cy), diamond(cy, hw, hh)]))


def curve(*seg):
    """A shape from cubic curves on the right side. The left side is its mirror. It starts and ends on the axis."""
    P = [seg[0]]
    for a, b, c in seg[1:]:
        s = P[-1]
        P += [
            tuple(
                (1 - t) ** 3 * s[i] + 3 * (1 - t) ** 2 * t * a[i] + 3 * (1 - t) * t * t * b[i] + t**3 * c[i]
                for i in (0, 1)
            )
            for t in [n / 20 for n in range(1, 21)]
        ]
    return Polygon(P + [(-x, y) for x, y in P[-2:0:-1]])


def soft(g, r):
    return g.buffer(-r).buffer(2 * r, quad_segs=16).buffer(-r, quad_segs=16)


# A lower and tighter stack, for an object that stands in the opening
LT = 124
LTOP = slab(LT, 80, 41).difference(diamond(LT, *OPEN))
LMID, LLOW = edge(154, 80, 41), edge(184, 80, 41)

# The lightness of the three layers in the Tinted and the Clear appearance. It is the same in each icon.
T1, T2, T3 = ({"tinted": c} for c in ("#FFFFFF", "#CFCFCF", "#A6A6A6"))


def plain(name, bg, c, night=None, **k):
    n = [{"dark": x} for x in night] if night else [{}] * 3
    doc(
        name,
        bg,
        [[(TOP.difference(diamond(91, *OPEN)), c[0], T1 | n[0])], [(MID, c[1], T2 | n[1])], [(LOW, c[2], T3 | n[2])]],
        **k,
    )


# --- everyday ------------------------------------------------------------------
plain("classic", ("#17494A", "#0B2324"), ("#A7F6DE", "#4EDBC1", "#18AA96"))
plain("carbon", ("#2B2F33", "#0C0E10"), ("#5EEAD0", "#A3ACB4", "#737C85"))
plain(
    "paper",
    ("#FFFFFF", "#DDE7E5"),
    ("#08695D", "#128C7C", "#2FA593"),
    night=("#F2FAF8", "#A9D3CB", "#6FA89E"),
    dark=("#1B2B2A", "#0A1413"),
)
plain("tangerine", ("#FF8A3A", "#D9430F"), ("#FFF6E9", "#FFDDB0", "#FFC078"), dark=("#3A1B0C", "#170A04"))
plain("multicolor", ("#2A2350", "#120E28"), ("#FFD84D", "#FF5D70", "#35C3F0"))


# --- holidays --------------------------------------------------------------------
def star(n=5, b=0.5):
    return Polygon(
        [
            (
                (1 if i % 2 == 0 else b) * math.cos(math.radians(i * 180 / n - 90)),
                (1 if i % 2 == 0 else b) * math.sin(math.radians(i * 180 / n - 90)),
            )
            for i in range(2 * n)
        ]
    )


# Tree: three layers that become smaller. A gap, not a transparency, separates them.
t1, t2, t3 = slab(88, 29, 16, 8, 6), slab(123, 55, 29, 8, 6), slab(167, 82, 42, 8, 6)
step = lambda a, b: soft(a.difference(b.buffer(7)), 2.5)
doc(
    "newYearTree",
    ("#24508C", "#0C1D3E"),
    [
        [(put(star().buffer(0.14, quad_segs=8), CX, 40, 18), "#FFD75A", T1)],
        [(t1, "#C4F7D8", T1)],
        [(step(t2, t1), "#5ADB99", T2)],
        [(step(t3, t2), "#27B273", T3)],
    ],
    dark=("#14284A", "#070F20"),
)


# Snow: the snowflake is the opening
def flake(w):
    L = []
    for i in range(6):
        t = math.radians(60 * i + 30)
        d = (math.cos(t), math.sin(t))
        L.append(LineString([(0, 0), d]))
        for s in (-1, 1):
            u = t + math.radians(s * 55)
            L.append(
                LineString([(d[0] * 0.6, d[1] * 0.6), (d[0] * 0.6 + 0.3 * math.cos(u), d[1] * 0.6 + 0.3 * math.sin(u))])
            )
    return unary_union(L).buffer(w, quad_segs=8)


snow = unary_union(
    [
        Point(x, y).buffer(r, quad_segs=24)
        for x, y, r in ((52, 46, 7), (204, 46, 7), (84, 26, 4.5), (172, 26, 4.5), (40, 212, 5.5), (216, 212, 5.5))
    ]
)
doc(
    "newYearSnow",
    ("#3E8FD8", "#123C7C"),
    [
        [(TOP.difference(iso(flake(0.11), 91, 1)), "#FFFFFF")],
        [(MID, "#C5E6FF", T2)],
        [(LOW, "#8CC8FA", T3)],
        [(snow, "#FFFFFF")],
    ],
    dark=("#12305C", "#071428"),
)
# Valentine: the heart is the opening
heart = Polygon(
    [
        (
            16 * math.sin(t) ** 3 / 17,
            -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) / 17,
        )
        for t in [2 * math.pi * i / 120 for i in range(120)]
    ]
).buffer(0)
doc(
    "valentine",
    ("#FF6C8D", "#B8123F"),
    [
        [(TOP.difference(iso(A.rotate(heart, -45, origin=(0, 0)), 91, 0.92)), "#FFF4F6", T1)],
        [(MID, "#FFCBD6", T2)],
        [(LOW, "#FFA3B6", T3)],
    ],
    dark=("#4A1123", "#1B060D"),
)
# Nauryz: a tulip grows out of the opening
petals = soft(
    curve(
        (0, 1),
        ((0.7, 1), (1.02, 0.55), (0.95, 0)),
        ((0.92, -0.35), (0.95, -0.65), (1.02, -0.92)),
        ((0.75, -0.8), (0.52, -0.6), (0.42, -0.36)),
        ((0.32, -0.64), (0.18, -0.86), (0, -1)),
    ),
    0.05,
)
leaf = lambda s: A.translate(
    A.rotate(A.scale(Point(0, 0).buffer(1, quad_segs=32), 8.5, 25), s * 36, origin=(0, 0)), CX + s * 17, LT - 17
)
green = seat(unary_union([box(CX - 5, 60, CX + 5, 160), leaf(1), leaf(-1)]), LT)
doc(
    "nauryz",
    ("#2FC3DC", "#07718F"),
    [
        [(put(petals, CX, 50, 31, 29), "#FF4B4B", {"tinted": "#FFFFFF"})],
        [(green, "#12804A", {"tinted": "#6E6E6E"})],
        [(LTOP, "#FFF3C4", T1)],
        [(LMID, "#FFD85F", T2), (LLOW, "#F9B934", T3)],
    ],
    dark=("#0B3540", "#05171D"),
)
# Halloween: the face is the opening, and the layer has a stalk
tri = lambda s: Polygon([(s * 10, -4), (s * 22, -24), (s * 39, -4)])
mouth = Polygon(
    [(-50, 3), (-26, 11), (-19, 4), (-8, 14), (8, 14), (19, 4), (26, 11), (50, 3), (30, 23), (0, 33), (-30, 23)]
)
stalk = soft(Polygon([(120, 52), (121, 34), (114, 24), (127, 18), (136, 33), (137, 52)]), 2)
doc(
    "halloween",
    ("#5A2E91", "#1D0D38"),
    [
        [(TOP.difference(A.translate(unary_union([tri(-1), tri(1), mouth]).buffer(1), CX, 90)), "#FFA63D", T1)],
        [(stalk, "#7ED957", T2)],
        [(MID, "#F98420", T2)],
        [(LOW, "#E0620F", T3)],
    ],
    dark=("#2A1748", "#0C0617"),
)
# Birthday: a candle stands in the opening
flame = soft(curve((0, -1), ((0.12, -0.5), (0.74, -0.15), (0.68, 0.4)), ((0.64, 0.8), (0.35, 1), (0, 1))), 0.04)
candle = seat(box(CX - 9, 58, CX + 9, 160).buffer(2), LT)
doc(
    "birthday",
    ("#8C6BFF", "#3A1FA8"),
    [
        [(put(flame, CX, 35, 19, 20), "#FFD75A", T1)],
        [(candle, "#59DBFF", {"tinted": "#8A8A8A"})],
        [(LTOP, "#FFEAF2", T1)],
        [(LMID, "#FF9CC2", T2), (LLOW, "#FFE9C2", T3)],
    ],
    dark=("#21174D", "#0C0820"),
)
# Easter: an egg stands in the opening. The layers are darker than the egg in each appearance
e0 = Polygon(
    [
        (36 * math.cos(t) * (1 + 0.14 * math.sin(t)), -50 * math.sin(t))
        for t in [2 * math.pi * i / 160 for i in range(160)]
    ]
)
egg = seat(A.translate(A.scale(e0, 1, 1, origin=(0, 0)), CX, 100), LT)
zig = lambda y, h: egg.intersection(
    LineString([(84 + i * 2, y + 5 * math.sin(i / 44 * math.pi * 6)) for i in range(45)]).buffer(h)
)
doc(
    "easter",
    ("#A9DE8E", "#2F8545"),
    [
        [
            (zig(78, 5.5), "#FF5F93", {"glass": False, "tinted": "#777777"}),
            (zig(104, 5.5), "#2F9DE4", {"glass": False, "tinted": "#777777"}),
            (egg, "#FFFBF0", T1),
        ],
        [(LTOP, "#FFD95C", {"tinted": "#BEBEBE"})],
        [(LMID, "#FFBC42", T3)],
        [(LLOW, "#F59A2C", {"tinted": "#8E8E8E"})],
    ],
    dark=("#1D4226", "#08140A"),
)


# --- the pictures for the page in the settings ---------------------------------------
xcode = pathlib.Path(subprocess.check_output(["xcode-select", "-p"], text=True).strip()).parent
tool = xcode / "Applications/Icon Composer.app/Contents/Executables/ictool"
for name in NAMES:
    folder = APP / f"Assets.xcassets/Icon-{name}.imageset"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    source = OUT / ("AppIcon.icon" if name == "classic" else f"AppIcon-{name}.icon")
    for rendition, file in (("Default", "light"), ("Dark", "dark")):
        subprocess.run(
            [
                tool,
                source,
                "--export-image",
                "--output-file",
                folder / f"{file}.png",
                "--platform",
                "iOS",
                "--rendition",
                rendition,
                "--width",
                "64",
                "--height",
                "64",
                "--scale",
                "3",
            ],
            check=True,
            stdout=subprocess.DEVNULL,
        )
        # The tool writes 16 bits for each color. A picture of this size does not need them.
        Image.open(folder / f"{file}.png").convert("RGBA").save(folder / f"{file}.png", optimize=True)
    images = [
        {"filename": "light.png", "idiom": "universal", "scale": "3x"},
        {
            "appearances": [{"appearance": "luminosity", "value": "dark"}],
            "filename": "dark.png",
            "idiom": "universal",
            "scale": "3x",
        },
    ]
    (folder / "Contents.json").write_text(
        json.dumps({"images": images, "info": {"author": "xcode", "version": 1}}, indent=2) + "\n"
    )
