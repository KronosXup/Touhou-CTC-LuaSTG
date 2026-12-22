"""Static CTC cell sampling. Uses the caller's font, with no system lookup."""

from PIL import Image, ImageDraw, ImageFilter

SAMPLE = Image.Resampling.LANCZOS
SCALE = 6


SIZES = {"normal": (95, 95, 7), "dialogue": (90, 90, 6), "caption": (70, 70, 6)}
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
            lambda a: round(a + strength * (a - 110) * 1.05 * (a / 127) * (2 - a / 127.5))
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
        extra, amount = {"normal": (2, 0.85), "dialogue": (2, 0.95), "caption": (1, 1)}[style]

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
