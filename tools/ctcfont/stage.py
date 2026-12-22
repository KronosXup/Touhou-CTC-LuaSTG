"""Render the licensed local font on the game's original stage plates."""

import io

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

STAGES = {f"{n}{r}" for n in "123" for r in "abcd"} | {"4", "6", "ex", "ex__"}
SCALE = 6
SAMPLE = Image.Resampling.LANCZOS


class Headings:
    def __init__(self, raw, chars):
        self.chars = set(chars)
        self.raw = raw
        self.fonts = {}
        self.overrides = set()

    def font(self, phantasm, em):
        if phantasm not in self.fonts:
            self.fonts[phantasm] = ImageFont.truetype(
                io.BytesIO(self.raw), round(em * SCALE), layout_engine=ImageFont.Layout.BASIC
            )
        return self.fonts[phantasm]

    def title(self, text, phantasm=False):
        if not text or len(text) > 8 or set(text) - self.chars:
            raise ValueError(f"Invalid stage title: {text}")
        # PH shares its lower margin with the English subtitle.
        scale = 0.89 if phantasm else 1
        em = 36.036 * scale
        baseline = 35.52 if phantasm else 38.63
        layers = []
        width = round(300 * em / 35.926 * SCALE)
        for border in (16, 1):
            mask = Image.new("L", (width, 49 * SCALE))
            draw = ImageDraw.Draw(mask)
            for i, char in enumerate(text):
                x = (23.5 + i * 34) * em / 35.926
                face = self.replacement if char in self.overrides else self
                draw.text(
                    (round(x * SCALE), round(baseline * SCALE)),
                    char,
                    font=face.font(phantasm, em),
                    fill=255,
                    anchor="ms",
                    stroke_width=border,
                )
            layers.append(mask.resize((300, 49), SAMPLE))
        glow, ink = layers
        glow = glow.filter(ImageFilter.GaussianBlur(1.12)).point(
            lambda x: min(255, int(x * 1.25)) if x > 2 else 0
        )
        surface = Image.new("RGBA", (300, 49), "white")
        surface.putalpha(glow)
        fill = Image.new("RGBA", surface.size, (1, 1, 1))
        fill.putalpha(ink.point(lambda v: v if v > 5 else 0))
        surface.alpha_composite(fill)
        return surface, (34, 108)


def restore_initial(image, original, tip):
    # All stages use the same flourish. PH exposes its complete alpha ramp.
    # Recover its tint from the last fully visible curve on this stage.
    edge = original.getpixel((35, 129))
    base = original.getpixel((35, 106))

    def coverage(a):
        return 255 * (a - base[3]) / (a * (255 - base[3]))

    rgb = [round(b + (p - b) / coverage(edge[3])) for p, b in zip(edge[:3], base[:3])]
    for j in range(tip.height):
        for i in range(tip.width):
            alpha = tip.getpixel((i, j))
            if alpha <= base[3]:
                continue
            pos = 37 + i, 129 + j
            bg = original.getpixel((37 + i, 106))
            ink = tuple(round(b + (c - b) * coverage(alpha)) for b, c in zip(bg, rgb)) + (alpha,)
            old = original.getpixel(pos)
            if old[3] == alpha and max(abs(a - b) for a, b in zip(old, ink)) <= 2:
                ink = old
            image.putpixel(pos, ink)


def restore_ph(image, original):
    # The h, A and P ascenders cross the lower rows of the Japanese glow.
    # Preserve their ink and reconstruct just the white rim at the overlap.
    bounds = (37, 140, 201, 162)
    part = original.crop(bounds)
    strokes = Image.new("L", part.size)
    for l, t, r in (
        (46, 150, 60),
        (74, 147, 96),
        (118, 154, 143),
        (154, 147, 171),
        (171, 149, 178),
        (191, 154, 201),
    ):
        for x in range(l, r):
            for y in range(t, 162):
                xy = x - 37, y - 140
                red, green, _, a = part.getpixel(xy)
                if a > 100 and (red < 176 or (red < 241 and red - green < 30)):
                    strokes.putpixel(xy, 255)
    halo = strokes.filter(ImageFilter.GaussianBlur(1.5)).point(lambda a: 255 if a > 13 else 0)
    halo = halo.filter(ImageFilter.GaussianBlur(1.04)).point(lambda a: min(255, int(a * 1.19)))
    white = Image.new("RGBA", part.size, "white")
    white.putalpha(halo)
    patch = image.crop(bounds)
    patch.alpha_composite(white)
    ink = strokes.filter(ImageFilter.MaxFilter(3))
    patch.paste(part, (0, 0), ink)
    # The t sits below a clean gap, including its upper-left halo.
    patch.paste(part.crop((6, 10, 17, 14)), (6, 10))
    # The lower rows are independent of the title.
    patch.paste(part.crop((0, 14, part.width, part.height)), (0, 14))
    image.paste(patch, bounds)
    return bounds, ink


def heading(base, stage, text, headings, tip):
    original = Image.open(io.BytesIO(base)).convert("RGBA")
    if original.size != (512, 512) or stage not in STAGES:
        raise ValueError(stage)
    image = original.copy()
    overlay, where = headings.title(text, stage == "ex__")
    right = 201 if stage == "ex__" else 316
    band = (37, 109, right, 154)
    strip = original.crop((37, 106, right, 107))
    image.paste(strip.resize((right - 37, 45), Image.Resampling.NEAREST), band)
    if stage == "ex__":
        subtitle, english = restore_ph(image, original)
    restore_initial(image, original, tip)
    # Leave the loop clear, tapering just the outer edge of the halo.
    guard = Image.new("L", overlay.size)
    x, y = where
    ImageDraw.Draw(guard).rectangle((0, 129 - y, 40 - x, 135 - y), fill=255)
    soft = guard.filter(ImageFilter.GaussianBlur(1.25))
    guard = ImageChops.lighter(guard, soft.point(lambda v: min(255, v * 2)))
    overlay.putalpha(ImageChops.multiply(overlay.getchannel("A"), ImageChops.invert(guard)))
    image.alpha_composite(overlay, where)
    if stage == "ex__":
        image.paste(original.crop(subtitle), subtitle, english)
    return image


def render(archive, face, selected, titles):
    def read(key):
        return archive.read("script/thc/image/stage/" + key + ".png")

    with Image.open(io.BytesIO(read("ex__"))) as source:
        tip = source.convert("RGBA").getchannel("A").crop((37, 129, 41, 136))
    for key, text in titles.items():
        if set(text) & selected:
            yield f"stage_{key}.png", heading(read(key), key, text, face, tip)
