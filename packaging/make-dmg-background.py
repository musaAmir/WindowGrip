#!/usr/bin/env python3
"""Draw the installer window background (640x400 pt, 1x + 2x) in the website's palette.

Finder draws the two icons and their black labels on top; positions match release.sh.
Run from the repository root:  python3 packaging/make-dmg-background.py
"""
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parent
W, H = 640, 400
BG, INK, MUTED = "#f8f7f4", "#242527", "#5f615c"
SF = "/System/Library/Fonts/SFNS.ttf"
APP_X, APPS_X, ICON_Y = 160, 480, 200  # Icon centres, also used by release.sh.


def font(size, weight):
    f = ImageFont.truetype(SF, size)
    # Axes: width, optical size, grade, weight.
    f.set_variation_by_axes([100, min(max(size / 2, 17), 96), 400, weight])
    return f


def draw(scale):
    img = Image.new("RGB", (W * scale, H * scale), BG)
    d = ImageDraw.Draw(img)
    s = lambda v: round(v * scale)

    def centred(text, y, size, weight, fill):
        f = font(s(size), weight)
        width = d.textlength(text, font=f)
        d.text(((W * scale - width) / 2, s(y)), text, font=f, fill=fill)

    centred("Install WindowGrip", 40, 24, 650, INK)
    centred("Drag WindowGrip into your Applications folder.", 76, 14, 400, MUTED)

    # Arrow between the icons.
    y = ICON_Y - 8
    x0, x1 = APP_X + 86, APPS_X - 86
    d.line([(s(x0), s(y)), (s(x1 - 4), s(y))], fill=INK, width=s(3))
    d.polygon([(s(x1 + 4), s(y)), (s(x1 - 12), s(y - 9)), (s(x1 - 12), s(y + 9))], fill=INK)

    centred("Then open it and allow Accessibility when macOS asks.", 334, 13, 400, MUTED)
    return img


for scale, name in ((1, "background.png"), (2, "background@2x.png")):
    draw(scale).save(OUT / name, dpi=(72 * scale, 72 * scale))
subprocess.run(["tiffutil", "-cathidpicheck", str(OUT / "background.png"), str(OUT / "background@2x.png"),
                "-out", str(OUT / "dmg-background.tiff")], check=True)
for name in ("background.png", "background@2x.png"):
    (OUT / name).unlink()
print(OUT / "dmg-background.tiff")
