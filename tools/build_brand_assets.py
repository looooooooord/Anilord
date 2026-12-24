"""Build the transparent brand mark and every launcher/splash density.

The source artwork is the red feather on a white rounded square. The white is
removed with a colour-to-alpha estimate on the green/blue channels (the mark is
pure red), which keeps the anti-aliased edge instead of producing a halo, then
the result is un-premultiplied so the edge pixels keep their saturation.
"""

from __future__ import annotations

import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
BRAND = os.path.join(ROOT, "assets", "branding")

BLACK = (11, 11, 11, 255)
WHITE = (255, 255, 255, 255)
# The dark launcher plate is a lifted charcoal, not pure black: on a black
# wallpaper the icon keeps an edge and the red mark stays readable. About 15%
# lightness, tinted toward the brand colour, with a subtle lighter rim added
# when the icons are composited below.
CHARCOAL = (40, 36, 38, 255)


def cut_white(source: Image.Image) -> Image.Image:
    source = source.convert("RGBA")
    width, height = source.size
    pixels = source.load()
    out = Image.new("RGBA", source.size, (0, 0, 0, 0))
    target = out.load()

    # Only red counts: white, and the black plate behind the rounded square,
    # both have equal channels and must vanish. The most saturated pixel
    # defines the fully opaque colour.
    span = 1
    for y in range(0, height, 2):
        for x in range(0, width, 2):
            r, g, b, a = pixels[x, y]
            if a == 0:
                continue
            span = max(span, r - max(g, b))

    for y in range(height):
        for x in range(width):
            r, g, b, a = pixels[x, y]
            if a == 0:
                continue
            alpha = (r - max(g, b)) / span
            if alpha <= 0.01:
                continue
            alpha = min(1.0, alpha)
            # Un-premultiply against white so the edge keeps the mark colour.
            nr = int(round(min(255.0, max(0.0, (r - (1 - alpha) * 255) / alpha))))
            ng = int(round(min(255.0, max(0.0, (g - (1 - alpha) * 255) / alpha))))
            nb = int(round(min(255.0, max(0.0, (b - (1 - alpha) * 255) / alpha))))
            target[x, y] = (nr, ng, nb, int(round(alpha * a)))
    return out


def trimmed(mark: Image.Image) -> Image.Image:
    box = mark.getbbox()
    return mark.crop(box)


def fitted(mark: Image.Image, canvas: int, fraction: float) -> Image.Image:
    """Centres the mark in a transparent square at a share of its width."""
    inner = max(1, int(round(canvas * fraction)))
    scale = inner / max(mark.width, mark.height)
    resized = mark.resize(
        (max(1, round(mark.width * scale)), max(1, round(mark.height * scale))),
        Image.LANCZOS,
    )
    out = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
    out.alpha_composite(
        resized,
        ((canvas - resized.width) // 2, (canvas - resized.height) // 2),
    )
    return out


def on_color(mark: Image.Image, canvas: int, fraction: float, color: tuple[int, int, int, int]) -> Image.Image:
    from PIL import ImageDraw
    plate = Image.new("RGBA", (canvas, canvas), color)
    # A subtle lighter rim keeps the plate readable on black wallpapers.
    rim = tuple(min(255, c + 18) for c in color[:3]) + (color[3],)
    draw = ImageDraw.Draw(plate)
    draw.rectangle((0, 0, canvas - 1, canvas - 1), outline=rim, width=max(1, canvas // 48))
    plate.alpha_composite(fitted(mark, canvas, fraction))
    return plate


def on_black(mark: Image.Image, canvas: int, fraction: float) -> Image.Image:
    return on_color(mark, canvas, fraction, BLACK)


def silhouette(mark: Image.Image, canvas: int, fraction: float) -> Image.Image:
    layer = fitted(mark, canvas, fraction)
    white = Image.new("RGBA", layer.size, (255, 255, 255, 255))
    white.putalpha(layer.getchannel("A"))
    return white


def save(image: Image.Image, path: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    image.save(path, optimize=True)


def main() -> None:
    source = Image.open(os.path.join(BRAND, "logo.png"))
    mark = trimmed(cut_white(source))

    # Transparent master at 1024 with a calm 6% breathing room.
    master = fitted(mark, 1024, 0.9)
    save(master, os.path.join(BRAND, "logo_mark.png"))

    # App-side splash mark: the trimmed mark exactly, so the Flutter splash
    # renders it at the same 158dp the native splash uses.
    save(fitted(mark, 1024, 1.0), os.path.join(BRAND, "splash_mark.png"))
    save(fitted(mark, 1024, 0.72), os.path.join(BRAND, "splash.png"))
    save(fitted(mark, 1024, 0.56), os.path.join(BRAND, "icon_foreground.png"))

    densities = {
        "mdpi": 1.0,
        "hdpi": 1.5,
        "xhdpi": 2.0,
        "xxhdpi": 3.0,
        "xxxhdpi": 4.0,
    }

    for name, scale in densities.items():
        # Legacy launcher icon: the mark on the deep black brand plate.
        legacy = int(48 * scale)
        save(
            on_black(mark, legacy, 0.66),
            os.path.join(RES, f"mipmap-{name}", "ic_launcher.png"),
        )
        # Theme variants for the LightIcon / DarkIcon activity aliases.
        save(
            on_color(mark, legacy, 0.66, WHITE),
            os.path.join(RES, f"mipmap-{name}", "ic_launcher_light.png"),
        )
        save(
            on_color(mark, legacy, 0.66, CHARCOAL),
            os.path.join(RES, f"mipmap-{name}", "ic_launcher_dark.png"),
        )

        # Adaptive layers are 108dp, the mark stays inside the 66dp safe zone.
        layer = int(108 * scale)
        save(
            fitted(mark, layer, 0.52),
            os.path.join(RES, f"mipmap-{name}", "ic_launcher_foreground.png"),
        )
        save(
            silhouette(mark, layer, 0.52),
            os.path.join(RES, f"mipmap-{name}", "ic_launcher_monochrome.png"),
        )

        # Legacy splash bitmap: 288dp canvas, the mark at 158dp.
        splash = int(288 * scale)
        save(
            fitted(mark, splash, 158 / 288),
            os.path.join(RES, f"drawable-{name}", "splash.png"),
        )
        save(
            fitted(mark, splash, 158 / 288),
            os.path.join(RES, f"drawable-{name}", "android12splash.png"),
        )
        # Android 12+ uses one transparent icon for both modes; the background
        # colour comes from values / values-night colors.xml.
        save(
            fitted(mark, splash, 158 / 288),
            os.path.join(RES, f"drawable-night-{name}", "android12splash.png"),
        )


if __name__ == "__main__":
    main()
    print("brand assets written")
