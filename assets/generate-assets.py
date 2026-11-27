#!/usr/bin/env python3
"""Generate deterministic PROF OS v2 visual assets using the supplied logo."""
from __future__ import annotations

import hashlib
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parent
SOURCE_LOGO = ROOT / "source" / "prof-os-logo-original.png"
OUT = ROOT / "generated"
BASE = (11, 14, 20, 255)
PANEL = (18, 22, 31, 224)
WHITE = (241, 245, 249, 255)
MUTED = (148, 163, 184, 255)
CYAN = (56, 189, 248, 255)


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    candidates = [
        "/usr/share/fonts/truetype/montserrat/Montserrat-Bold.ttf" if bold else "/usr/share/fonts/truetype/montserrat/Montserrat-Regular.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ]
    for candidate in candidates:
        if Path(candidate).exists():
            return ImageFont.truetype(candidate, size)
    return ImageFont.load_default()


def load_brand_mark() -> Image.Image:
    """Extract the white mark from the supplied dark square, retaining its antialiased edges."""
    if not SOURCE_LOGO.is_file():
        raise FileNotFoundError(f"user-supplied logo source is missing: {SOURCE_LOGO}")
    with Image.open(SOURCE_LOGO) as opened:
        source = opened.convert("RGB")

    # The supplied file has a plain white strip above the charcoal logo field. Find its
    # lower edge by scanning the left border, where the logo itself does not intrude.
    strip_end = next(
        (y for y in range(source.height) if source.getpixel((0, y))[0] < 100),
        None,
    )
    if strip_end is None or source.height - strip_end < 2:
        raise ValueError("could not locate the dark logo field in the supplied source")

    # Skip the few antialiased transition rows at the strip's lower edge; they are
    # background only and otherwise become a faint full-width line in the alpha mask.
    field_start = min(source.height - 1, strip_end + 8)
    field = source.crop((0, field_start, source.width, source.height))
    gray = ImageOps.grayscale(field)
    background = gray.getpixel((0, min(8, gray.height - 1)))
    if background >= 100:
        raise ValueError("logo field does not have the expected dark background")

    # Convert the source's white-on-charcoal artwork into a clean white transparent mark.
    # The source background luminance maps to transparent; white maps to opaque.
    alpha = gray.point(
        lambda value: 0
        if value <= background + 1
        else min(255, round((value - background) * 255 / (255 - background)))
    )
    alpha = alpha.point(lambda value: 0 if value < 4 else value)
    bounds = alpha.getbbox()
    if bounds is None:
        raise ValueError("no white logo mark found in the supplied source")
    mark = Image.new("RGBA", field.size, (255, 255, 255, 0))
    mark.putalpha(alpha)
    return mark.crop(bounds)


def gradient(size: tuple[int, int]) -> Image.Image:
    width, height = size
    image = Image.new("RGBA", size, BASE)
    px = image.load()
    for y in range(height):
        for x in range(width):
            # Subtle navy vertical lift with deterministic cyan/indigo corner glow.
            t = y / max(1, height - 1)
            glow_c = max(0.0, 1.0 - math.hypot((x - width * 0.80) / width, (y - height * 0.12) / height) * 2.6)
            glow_i = max(0.0, 1.0 - math.hypot((x - width * 0.12) / width, (y - height * 0.88) / height) * 2.2)
            px[x, y] = (
                int(11 + 5 * t + 7 * glow_i),
                int(14 + 7 * t + 19 * glow_c),
                int(20 + 13 * t + 26 * glow_c + 12 * glow_i),
                255,
            )
    return image


def rounded_panel(layer: Image.Image, box: tuple[int, int, int, int], radius: int = 28) -> None:
    draw = ImageDraw.Draw(layer)
    draw.rounded_rectangle(box, radius=radius, fill=PANEL, outline=(255, 255, 255, 23), width=2)


def place_mark(layer: Image.Image, mark: Image.Image, cx: int, cy: int, target_width: int) -> None:
    target_height = max(1, round(mark.height * target_width / mark.width))
    resized = mark.resize((target_width, target_height), Image.Resampling.LANCZOS)
    layer.alpha_composite(resized, (round(cx - target_width / 2), round(cy - target_height / 2)))


def make_wallpaper(mark: Image.Image) -> None:
    size = (3840, 2160)
    image = gradient(size)
    glow = Image.new("RGBA", size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((2500, -500, 4500, 1100), fill=(56, 189, 248, 42))
    gd.ellipse((-700, 1300, 1500, 2900), fill=(99, 102, 241, 34))
    image = Image.alpha_composite(image, glow.filter(ImageFilter.GaussianBlur(160)))
    overlay = Image.new("RGBA", size, (0, 0, 0, 0))
    rounded_panel(overlay, (420, 420, 3420, 1740), 42)
    od = ImageDraw.Draw(overlay)
    od.line((620, 1510, 3220, 1510), fill=(255, 255, 255, 28), width=3)
    place_mark(overlay, mark, 760, 810, 236)
    od.text((1010, 690), "PROF OS", font=font(176, True), fill=WHITE)
    od.text((1020, 930), "v2  /  editorial glass workspace", font=font(54), fill=MUTED)
    od.text((620, 1570), "FOCUS  /  FLOW  /  CONTROL", font=font(38, True), fill=CYAN)
    image = Image.alpha_composite(image, overlay)
    image.save(OUT / "wallpaper-dark.png", "PNG", optimize=False)


def make_logo(mark: Image.Image) -> None:
    size = (512, 512)
    image = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle(
        (46, 46, 466, 466),
        radius=96,
        fill=(25, 25, 25, 255),
        outline=(255, 255, 255, 34),
        width=3,
    )
    place_mark(image, mark, 256, 256, 332)
    image.save(OUT / "logo.png", "PNG", optimize=False)


def make_banner(mark: Image.Image) -> None:
    size = (1920, 480)
    image = gradient(size)
    glow = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((1320, -250, 2150, 500), fill=(56, 189, 248, 55))
    image = Image.alpha_composite(image, glow.filter(ImageFilter.GaussianBlur(70)))
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    rounded_panel(layer, (64, 48, 1856, 432), 30)
    draw = ImageDraw.Draw(layer)
    place_mark(layer, mark, 250, 240, 184)
    draw.text((410, 160), "PROF OS", font=font(92, True), fill=WHITE)
    draw.text((414, 276), "A focused Linux workspace", font=font(36), fill=MUTED)
    draw.text((1450, 196), "v2", font=font(64, True), fill=CYAN)
    image = Image.alpha_composite(image, layer)
    image.save(OUT / "banner.png", "PNG", optimize=False)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    mark = load_brand_mark()
    make_wallpaper(mark)
    make_logo(mark)
    make_banner(mark)
    for name in ("wallpaper-dark.png", "logo.png", "banner.png"):
        data = (OUT / name).read_bytes()
        print(f"{name}: {len(data)} bytes, sha256={hashlib.sha256(data).hexdigest()}")
    print(f"source logo mark: {mark.width}x{mark.height} px")


if __name__ == "__main__":
    main()
