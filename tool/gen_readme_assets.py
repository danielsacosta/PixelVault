#!/usr/bin/env python3
"""Generates the README brand assets from the app's own tokens and logo.

    python3 tool/gen_readme_assets.py

Writes into .github/assets/:
  logo.svg     the brand prism (same geometry as PrismPainter and the launcher icon)
  banner.png   prism + PIXELVAULT wordmark in Pixelify Sans, on the app background
  social.png   the same at 1280x640, for GitHub's social preview (Settings)
And app/web/: the landing's favicon and app icons (the prism on the app background).
And app/maestro/readme/photo.png: the pixel-art photo the screenshot flow hides
a message in (made here, so it carries no third-party rights).
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / ".github/assets"
FONT = ROOT / "app/assets/fonts"

# PvColors (app/lib/core/theme/colors.dart)
BG = "#0E0D12"
GRID = "#1B1924"
SURFACE2 = "#1F1C29"
INK = "#EDEBF2"
MUTED = "#A9A4B8"
ACCENT = "#A493FF"
ACCENT_LIGHT = "#C6BCFF"
ACCENT_DIM = "#6A5FB0"
SAND = "#C9C2B0"


def prism_rects(u):
    """(color, x, y, w, h): five ink rows in a staircase, four accent steps on the diagonal."""
    rects = []
    for row in range(5):
        rects.append((INK, 0, row * u, (row + 1) * u, u))
        if row < 4:
            rects.append((ACCENT, (row + 1) * u, row * u, u, u))
    return rects


def logo_svg():
    u, pad = 16, 16
    size = 5 * u + 2 * pad
    body = "\n".join(
        f'  <rect x="{pad + x}" y="{pad + y}" width="{w}" height="{h}" fill="{c}"/>' for c, x, y, w, h in prism_rects(u)
    )
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {size} {size}" width="{size}" height="{size}" '
        f'shape-rendering="crispEdges">\n  <rect width="{size}" height="{size}" rx="20" fill="{BG}"/>\n{body}\n</svg>\n'
    )


def hex_rgb(h):
    return tuple(int(h[i : i + 2], 16) for i in (1, 3, 5))


def banner(w=1280, h=400):
    img = Image.new("RGB", (w, h), BG)
    d = ImageDraw.Draw(img)
    # The app's background grid, faint.
    for x in range(0, w, 24):
        d.line([(x, 0), (x, h)], fill=GRID)
    for y in range(0, h, 24):
        d.line([(0, y), (w, y)], fill=GRID)
    # Scattered "message bits" leaving the prism diagonal, like the seal animation.
    rnd = random.Random(7)
    for _ in range(70):
        x = rnd.randrange(0, w // 24) * 24
        y = rnd.randrange(0, h // 24) * 24
        if 150 < x < 1150 and h / 2 - 110 < y < h / 2 + 110:
            continue
        d.rectangle([x + 8, y + 8, x + 15, y + 15], fill=rnd.choice([ACCENT_DIM, ACCENT_DIM, ACCENT, SURFACE2]))
    u = 36
    px, py = 170, (h - 5 * u) // 2
    for c, x, y, rw, rh in prism_rects(u):
        d.rectangle([px + x, py + y, px + x + rw - 1, py + y + rh - 1], fill=c)
    title = ImageFont.truetype(str(FONT / "PixelifySans-SemiBold.ttf"), 112)
    sub = ImageFont.truetype(str(FONT / "PixelifySans-Regular.ttf"), 34)
    tx = px + 5 * u + 70
    text, spacing = "PIXELVAULT", 10
    x = tx
    for ch in text:
        d.text((x, h / 2 - 82), ch, font=title, fill=INK)
        x += d.textlength(ch, font=title) + spacing
    d.text((tx + 4, h / 2 + 54), "Esconde lo que importa dentro de lo cotidiano.", font=sub, fill=MUTED)
    return img


def photo():
    """A pixel-art night coast with a lighthouse, in the app's palette: 240x180, scaled x5."""
    w, h = 240, 180
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    top, mid, low = hex_rgb("#151226"), hex_rgb("#3A2F73"), hex_rgb("#C98BB0")
    horizon = 112
    for y in range(horizon):
        t = y / horizon
        a, b, k = (top, mid, t / 0.6) if t < 0.6 else (mid, low, (t - 0.6) / 0.4)
        c = tuple(round(a[i] + (b[i] - a[i]) * k) for i in range(3))
        # Ordered dithering bands, the pixel look.
        if y % 6 in (0, 3) and 0.05 < t < 0.95:
            c = tuple(min(255, v + 6) for v in c)
        d.line([(0, y), (w, y)], fill=c)
    rnd = random.Random(3)
    for _ in range(90):
        x, y = rnd.randrange(w), rnd.randrange(70)
        d.point((x, y), fill=rnd.choice([INK, ACCENT_LIGHT, MUTED]))
    # Moon.
    cx, cy, r = 176, 40, 15
    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r, cx + r + 1):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                d.point((x, y), fill=hex_rgb("#F1E9D2") if (x - cx + 5) ** 2 + (y - cy - 3) ** 2 > 30 else hex_rgb("#DCD2B8"))
    # Far hills.
    for x in range(w):
        y = horizon - 14 - int(8 * math.sin(x / 19) + 5 * math.sin(x / 7 + 1))
        d.line([(x, y), (x, horizon)], fill=hex_rgb("#2A2350"))
    # Sea with moon glitter.
    for y in range(horizon, h):
        t = (y - horizon) / (h - horizon)
        c = tuple(round(a + (b - a) * t) for a, b in zip(hex_rgb("#2D2660"), hex_rgb("#0F0D1C")))
        d.line([(0, y), (w, y)], fill=c)
    for y in range(horizon + 2, h, 3):
        spread = 4 + (y - horizon) // 2
        for _ in range(3):
            x = cx + rnd.randint(-spread, spread)
            d.line([(x, y), (x + rnd.randint(2, 6), y)], fill=hex_rgb("#E6D9B8") if rnd.random() < 0.5 else hex_rgb("#8F80D8"))
    # Cliff and lighthouse.
    d.polygon([(0, 120), (30, 104), (64, 100), (92, 110), (104, 180), (0, 180)], fill=hex_rgb("#141022"))
    d.rectangle([44, 58, 55, 101], fill=INK)
    for y in range(64, 100, 10):
        d.rectangle([44, y, 55, y + 4], fill=hex_rgb("#B64E6E"))
    d.rectangle([42, 50, 57, 57], fill=hex_rgb("#141022"))
    d.rectangle([45, 51, 54, 56], fill=hex_rgb("#FFE9A8"))
    d.polygon([(41, 50), (49, 43), (58, 50)], fill=hex_rgb("#B64E6E"))
    # The beam.
    beam = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(beam).polygon([(55, 52), (w, 64), (w, 86), (55, 55)], fill=(255, 233, 168, 40))
    img = Image.alpha_composite(img.convert("RGBA"), beam).convert("RGB")
    return img.resize((w * 5, h * 5), Image.NEAREST)


def icon(size, pad):
    """The prism on the app background, [pad] of the side left around it."""
    img = Image.new("RGB", (size, size), hex_rgb(BG))
    d = ImageDraw.Draw(img)
    u = (size - 2 * pad) // 5
    o = (size - 5 * u) // 2
    for c, x, y, w, h in prism_rects(u):
        d.rectangle([o + x, o + y, o + x + w - 1, o + y + h - 1], fill=hex_rgb(c))
    return img


def web_icons():
    web = ROOT / "app/web"
    icon(32, 3).save(web / "favicon.png", optimize=True)
    for n in (192, 512):
        icon(n, n // 8).save(web / f"icons/Icon-{n}.png", optimize=True)
        # Maskable: the launcher may crop to a circle, so keep it in the safe zone.
        icon(n, n // 4).save(web / f"icons/Icon-maskable-{n}.png", optimize=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "logo.svg").write_text(logo_svg())
    banner().save(OUT / "banner.png", optimize=True)
    banner(h=640).save(OUT / "social.png", optimize=True)
    dest = ROOT / "app/maestro/readme"
    dest.mkdir(parents=True, exist_ok=True)
    photo().save(dest / "photo.png", optimize=True)
    web_icons()


if __name__ == "__main__":
    main()
