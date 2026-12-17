"""Rasterize AR PL UKai CN for CTC. See ARPHICPL.TXT.

Arphic Technology Co., Ltd. (1994–1999) and Arne Goetje (2003–2007).
2026-12-17: select characters, rasterize three sizes and adjust the outlines.
"""

import hashlib
import io
import tarfile
from urllib.request import urlopen

from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONT_URL = "https://deb.debian.org/debian/pool/main/f/fonts-arphic-ukai/fonts-arphic-ukai_0.2.20080216.2.orig.tar.bz2"
ARCHIVE_SIZE = 9665579
ARCHIVE_SHA256 = "b4968d73519f4f8747e85548fb85d21b665da1bf1ba900a7c499976e6a8ae3d2"
FONT_SHA256 = "cfc758e69386a21bade8cb3b373fda20d7f2fac6e8904ced2ded98588b63e274"
FONT_ENTRY = "fonts-arphic-ukai-0.2.20080216.2/ukai.ttc"
JAPANESE_SIGNS = frozenset("♪囲壊変戻択撃様権録雑")
SAMPLE = Image.Resampling.LANCZOS
SCALE = 6


def download_font(path):
    try:
        with urlopen(FONT_URL, timeout=45) as stream:
            data = stream.read(ARCHIVE_SIZE + 1)
    except OSError as exc:
        raise OSError(
            "Could not download AR PL UKai. Use --font with a local ukai.ttc."
        ) from exc
    if len(data) != ARCHIVE_SIZE or hashlib.sha256(data).hexdigest() != ARCHIVE_SHA256:
        raise ValueError("Incorrect AR PL UKai archive")
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:bz2") as font_tar:
        member = font_tar.getmember(FONT_ENTRY)
        if not member.isfile():
            raise ValueError("Missing ukai.ttc")
        raw = font_tar.extractfile(member).read()
    if hashlib.sha256(raw).hexdigest() != FONT_SHA256:
        raise ValueError("Incorrect ukai.ttc")
    path.write_bytes(raw)
    return path.resolve()


class Lettering:
    def __init__(self, path):
        self.path = path.expanduser().resolve(strict=True)
        with self.path.open("rb") as stream:
            if hashlib.file_digest(stream, "sha256").hexdigest() != FONT_SHA256:
                raise ValueError(
                    "Expected the original AR PL UKai 0.2.20080216 ukai.ttc"
                )
        with TTFont(self.path, fontNumber=0) as face:
            self.codes = set(face.getBestCmap())
        self.sizes = {}

    def font(self, size):
        if size not in self.sizes:
            self.sizes[size] = ImageFont.truetype(
                str(self.path), size, index=0, layout_engine=ImageFont.Layout.BASIC
            )
        return self.sizes[size]

    def check(self, chars):
        missing = sorted(c for c in set(chars) if ord(c) not in self.codes)
        if missing:
            raise ValueError("Missing UKai glyphs: " + "".join(missing))


# Horizontal and vertical em, then outline width, in sixths of a pixel.
SIZES = {"normal": (100, 91, 7), "dialogue": (93, 89, 6), "caption": (75, 70, 6)}
KANA = {"normal": (83, 77), "dialogue": (76, 75), "caption": (60, 59)}

SQUARED = [round(k * k / 255) for k in range(256)]


def contrast(mask):
    return 255 * sum(mask.point(SQUARED).tobytes()) / max(1, sum(mask.tobytes()))


def align(mask, bounds, box, size):
    # Choose a subpixel origin for the whole glyph. The outline must fit
    # the same crop, and the advance and baseline stay on the game grid.
    l, t, r, b = box
    best = -1
    tile = None
    for dx in (0, -2, 2):
        for dy in (0, -2, 2):
            area = l + dx, t + dy, r + dx, b + dy
            if not (
                area[0] <= bounds[0]
                and area[1] <= bounds[1]
                and area[2] >= bounds[2]
                and area[3] >= bounds[3]
            ):
                continue
            candidate = mask.crop(area).resize(size, SAMPLE)
            score = contrast(candidate) - 0.22 * (dx * dx + dy * dy)
            if score > best:
                best, tile, ink = score, area, candidate
    if tile is None:
        raise ValueError("No valid glyph crop")
    ink = ink.filter(ImageFilter.UnsharpMask(radius=0.67, percent=115, threshold=3))
    strength = min(1, (194 - contrast(ink)) / 40)
    if strength > 0:
        # Separate adjacent strokes without widening the entire character.
        ink = ink.point(
            lambda a: round(
                a + strength * (a - 110) * 1.05 * (a / 127) * (2 - a / 127.5)
            )
        )
    return tile, ink


def strengthen_rim(original, wider, fraction):
    """Add dark coverage without changing the premultiplied foreground."""
    pixels = bytearray(original.tobytes())
    for j, value in enumerate(wider.getchannel("A").tobytes()):
        i = 4 * j
        alpha = pixels[i + 3]
        target = round(alpha + (value - alpha) * fraction)
        if target <= alpha:
            continue
        for k, dark in enumerate((8, 8, 10)):
            pixels[i + k] = round(dark + (pixels[i + k] - dark) * alpha / target)
        pixels[i + 3] = target
    return Image.frombytes("RGBA", original.size, bytes(pixels))


def glyph(face, char, style, width, height):
    if char.isspace():
        return Image.new("RGBA", (width, height), (255, 255, 255, 0))
    em, vertical, border = SIZES[style]
    if "ぁ" <= char <= "ヺ" or char == "ー":
        em, vertical = KANA[style]
    font = face.font(em)
    w, h = width * SCALE, round(height * SCALE * em / vertical)
    baseline = round((height / 2 - 0.8) * h / height + em * 0.394)
    pad = 5 * SCALE

    def fit(lo, hi, limit):
        limit = max(limit, hi - lo + 4)
        start = min(lo - 2, max(pad, hi + 2 - limit))
        return start, start + limit

    extra, amount = (0, 0)
    if "一" <= char <= "鿿" or char in "。、「」『』，！？：；（）":
        extra, amount = {"normal": (2, 0.85), "dialogue": (2, 0.95), "caption": (1, 1)}[
            style
        ]

    def paint(strength):
        mask = Image.new("L", (w + 2 * pad, h + 2 * pad))
        ImageDraw.Draw(mask).text(
            (pad + w // 2, pad + baseline),
            char,
            font=font,
            anchor="ms",
            fill=255,
            stroke_width=strength,
        )
        return mask

    def render(weight, gamma):
        base = paint(border + weight)
        bounds = base.getbbox()
        if not bounds:
            raise ValueError(f"Empty {style} glyph {char!r}")
        l, r = fit(bounds[0], bounds[2], w)
        t, b = fit(bounds[1], bounds[3], h)
        # Use one origin for both outlines. A larger rim must not move the ink.
        tile, ink = align(paint(weight), bounds, (l, t, r, b), (width, height))
        if not ink.getbbox():
            raise ValueError(f"Empty {style} glyph {char!r}")
        fill = Image.new("RGBA", (width, height), "white")
        fill.putalpha(ink.point(lambda a: round(255 * (a / 255) ** gamma)))

        def compose(mask):
            halo = mask.crop(tile).resize(fill.size, SAMPLE)
            edge = Image.new("RGBA", fill.size, (8, 8, 10))
            edge.putalpha(halo.point(lambda n: round(n * 0.96)))
            edge.alpha_composite(fill)
            return edge

        return compose(base), compose(paint(border + weight + extra)) if extra else None

    heavy, heavy_rim = render(1, 1.045)
    light, light_rim = render(0, 0.83)
    base = Image.blend(heavy, light, 0.32)
    if not extra:
        return base
    return strengthen_rim(base, Image.blend(heavy_rim, light_rim, 0.32), amount)
