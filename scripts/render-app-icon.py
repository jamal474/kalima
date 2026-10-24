#!/usr/bin/env python3
"""Render the kalima app icon (light, dark, tinted) as 1024-px PNGs into the
asset catalog. Needs Pillow:  pip3 install pillow

    python3 scripts/render-app-icon.py

Edit the colours below, or the nudge, then re-run and rebuild.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT = ROOT / "Kalima/Resources/Fonts/DMSerifDisplay-Regular.ttf"
OUT = ROOT / "Kalima/Assets.xcassets/AppIcon.appiconset"

# File names are the ones AppIcon.appiconset/Contents.json already points at.
VARIANTS = {
    "MainIcon (1).png":   {"bg": "#6290C3", "glyph": "#FBF8F2", "dot": "#FF9F43"},  # light
    "MainIcon (1) 1.png": {"bg": "#121A24", "glyph": "#9DBDE6", "dot": "#FF9F43"},  # dark
    "MainIcon (1) 2.png": {"bg": "#000000", "glyph": "#E8E8E8", "dot": "#9C9C9C"},  # tinted
}
FONT_SIZE = 640      # of a 1024 canvas
BASELINE = 738       # optical centre: the dot makes "k." read low/left
NUDGE_X = 14

font = ImageFont.truetype(str(FONT), FONT_SIZE)
total = font.getlength("k.")
x0 = 512 - total / 2 + NUDGE_X
dot_x = x0 + (total - font.getlength("."))

for name, c in VARIANTS.items():
    im = Image.new("RGB", (1024, 1024), c["bg"])
    draw = ImageDraw.Draw(im)
    draw.text((x0, BASELINE), "k", font=font, fill=c["glyph"], anchor="ls")
    draw.text((dot_x, BASELINE), ".", font=font, fill=c["dot"], anchor="ls")
    im.save(OUT / name, optimize=True)
    print("wrote", OUT / name)
