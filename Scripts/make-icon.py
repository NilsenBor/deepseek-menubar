#!/usr/bin/env python3
"""Builds Resources/AppIcon.icns and Resources/icon-1024.png.

Usage: python3 Scripts/make-icon.py
Requires Pillow and the macOS iconutil tool.
"""

from __future__ import annotations

import shutil
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "Resources"
ICONSET = ROOT / "build" / "AppIcon.iconset"

SIZE = 1024
TOP_COLOR = (112, 144, 255)
BOTTOM_COLOR = (38, 58, 200)


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def cap_line(draw, points, width, fill):
    draw.line(points, fill=fill, width=width, joint="curve")
    radius = width / 2
    for x, y in (points[0], points[-1]):
        draw.ellipse([x - radius, y - radius, x + radius, y + radius], fill=fill)


def draw_yen(draw, fill, offset_y=0):
    width = 54
    meet = (512, 478 + offset_y)
    cap_line(
        draw,
        [(352, 300 + offset_y), meet, (672, 300 + offset_y)],
        width,
        fill,
    )
    cap_line(draw, [meet, (512, 742 + offset_y)], width, fill)
    for y in (554 + offset_y, 622 + offset_y):
        cap_line(draw, [(396, y), (628, y)], width, fill)


def make_icon():
    # Background: vertical gradient.
    background = Image.new("RGBA", (SIZE, SIZE))
    draw = ImageDraw.Draw(background)
    for y in range(SIZE):
        color = lerp(TOP_COLOR, BOTTOM_COLOR, y / (SIZE - 1))
        draw.line([(0, y), (SIZE, y)], fill=color + (255,))

    # Soft highlight in the upper-left.
    highlight = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ImageDraw.Draw(highlight).ellipse(
        [-180, -260, 760, 640], fill=(255, 255, 255, 60)
    )
    highlight = highlight.filter(ImageFilter.GaussianBlur(150))
    background = Image.alpha_composite(background, highlight)

    # Slight darkening at the bottom for depth.
    shade = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ImageDraw.Draw(shade).ellipse([-100, 760, 1124, 1400], fill=(0, 0, 0, 55))
    shade = shade.filter(ImageFilter.GaussianBlur(140))
    background = Image.alpha_composite(background, shade)

    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [100, 100, SIZE - 100, SIZE - 100], radius=185, fill=255
    )
    background.putalpha(mask)

    icon = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))

    # Shadow under the icon.
    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        [100, 132, SIZE - 100, SIZE - 92], radius=185, fill=(0, 0, 0, 85)
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(26))
    icon = Image.alpha_composite(icon, shadow)
    icon = Image.alpha_composite(icon, background)

    # Thin border and inner ring.
    frame = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    frame_draw = ImageDraw.Draw(frame)
    frame_draw.rounded_rectangle(
        [108, 108, SIZE - 108, SIZE - 108],
        radius=178,
        outline=(255, 255, 255, 45),
        width=4,
    )
    frame_draw.ellipse(
        [214, 214, SIZE - 214, SIZE - 214],
        outline=(255, 255, 255, 38),
        width=10,
    )

    # Symbol shadow.
    symbol_shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw_yen(ImageDraw.Draw(symbol_shadow), (0, 0, 0, 95), offset_y=14)
    symbol_shadow = symbol_shadow.filter(ImageFilter.GaussianBlur(14))

    symbol = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw_yen(ImageDraw.Draw(symbol), (255, 255, 255, 255))

    icon = Image.alpha_composite(icon, frame)
    icon = Image.alpha_composite(icon, symbol_shadow)
    icon = Image.alpha_composite(icon, symbol)
    return icon


def build_icns(master):
    if ICONSET.exists():
        shutil.rmtree(ICONSET)
    ICONSET.mkdir(parents=True)

    variants = {
        "icon_16x16.png": 16,
        "icon_16x16@2x.png": 32,
        "icon_32x32.png": 32,
        "icon_32x32@2x.png": 64,
        "icon_128x128.png": 128,
        "icon_128x128@2x.png": 256,
        "icon_256x256.png": 256,
        "icon_256x256@2x.png": 512,
        "icon_512x512.png": 512,
        "icon_512x512@2x.png": 1024,
    }
    for name, size in variants.items():
        master.resize((size, size), Image.LANCZOS).save(ICONSET / name)

    subprocess.run(
        [
            "iconutil",
            "-c",
            "icns",
            str(ICONSET),
            "-o",
            str(RESOURCES / "AppIcon.icns"),
        ],
        check=True,
    )
    shutil.rmtree(ICONSET)


def main():
    RESOURCES.mkdir(exist_ok=True)
    icon = make_icon()
    icon.save(RESOURCES / "icon-1024.png")
    build_icns(icon)
    print(f"Built: {RESOURCES / 'AppIcon.icns'}")


if __name__ == "__main__":
    main()
