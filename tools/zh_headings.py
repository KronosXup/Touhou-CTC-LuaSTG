"""Render the Qinggu Li title subset at CTC's original 34 px advance."""

import io

from PIL import Image, ImageDraw, ImageFilter, ImageFont
from qinggu import font_bytes
from zh_hans import SOURCE, load

SCALE = 6
SAMPLE = Image.Resampling.LANCZOS


class Headings:
    def __init__(self, titles):
        data = load(SOURCE / "headings.json")
        self.chars = data["medians"].keys() | {"、"}
        missing = set("".join(titles.values())) - self.chars
        if missing:
            raise ValueError("Missing heading strokes: " + "".join(sorted(missing)))
        self.raw = font_bytes(data["medians"])
        self.fonts = {}

    def title(self, text, phantasm=False):
        if not text or len(text) > 8 or set(text) - self.chars:
            raise ValueError(f"Invalid stage title: {text}")
        # PH shares its lower margin with the English subtitle.
        scale = 0.89 if phantasm else 1
        em = 36.036 * scale
        baseline = 35.52 if phantasm else 38.63
        if phantasm not in self.fonts:
            self.fonts[phantasm] = ImageFont.truetype(
                io.BytesIO(self.raw),
                round(em * SCALE),
                layout_engine=ImageFont.Layout.BASIC,
            )
        layers = []
        width = round(300 * em / 35.926 * SCALE)
        for border in (16, 1):
            mask = Image.new("L", (width, 49 * SCALE))
            draw = ImageDraw.Draw(mask)
            for i, char in enumerate(text):
                x = (23.5 + i * 34) * em / 35.926
                draw.text(
                    (round(x * SCALE), round(baseline * SCALE)),
                    char,
                    font=self.fonts[phantasm],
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
