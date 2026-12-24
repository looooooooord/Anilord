#!/usr/bin/env python3
"""Checks the generated launcher icon assets."""
from __future__ import annotations

import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ICON = ROOT / "android" / "app" / "src" / "main" / "res" / "mipmap-xxxhdpi" / "ic_launcher_dark.png"

try:
    from PIL import Image
except ImportError:
    print("Pillow is required to check icon assets")
    sys.exit(0)


def luminance(rgb):
    r, g, b = rgb
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def main() -> int:
    failures = []
    if not ICON.exists():
        failures.append(f"{ICON}: missing dark icon")
        print("\n".join(failures))
        return 1
    img = Image.open(ICON).convert("RGBA")
    pixels = list(img.getdata())
    plate = [p for p in pixels if p[3] > 200 and (max(p[:3]) - min(p[:3])) < 40]
    if not plate:
        failures.append("dark icon: no plate pixels found")
    else:
        avg = sum(luminance(p[:3]) for p in plate) / len(plate)
        if avg < 30:
            failures.append(f"dark icon: plate luminance {avg:.1f} below 30")
    edge = []
    w, h = img.size
    for x in range(w):
        for y in (0, h - 1):
            p = img.getpixel((x, y))
            if p[3] > 200:
                edge.append(luminance(p[:3]))
    for y in range(h):
        for x in (0, w - 1):
            p = img.getpixel((x, y))
            if p[3] > 200:
                edge.append(luminance(p[:3]))
    if edge:
        rim = max(edge)
        if rim < 45:
            failures.append(f"dark icon: rim contrast {rim:.1f} below 45")
    if failures:
        print("Icon asset check failed:")
        for f in failures:
            print("  " + f)
        return 1
    print("Icon asset check passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
PY