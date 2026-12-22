"""Build the three marks of a Han glyph at their native sizes."""

import io
import json
from pathlib import Path

import layout
from fit import separate
from PIL import ImageFont
from rim_guard import rim_coverage

PREVIOUS = set(json.loads(Path(__file__).with_name("hints.json").read_text(encoding="utf-8")))


class Face:
    def __init__(self, raw):
        self.raw = raw
        self._sizes = {}

    def font(self, em):
        if em not in self._sizes:
            self._sizes[em] = ImageFont.truetype(
                io.BytesIO(self.raw), em, layout_engine=ImageFont.Layout.BASIC
            )
        return self._sizes[em]

    def cell(self, ch, style, w, h):
        cell = layout.render(self, ch, style, w, h)
        cell = layout.center_gap(cell, ch, style)
        if ch not in PREVIOUS or ch in "静摇":
            cell = layout.ink_hint(cell, ch, style)
        cell = separate(cell, ch, style)
        return rim_coverage(cell) if style == "caption" else cell


def retain_fringe(before, after):
    """Keep subvisible fringe noise stable where an enlarged neighbour samples it."""
    w, h = after.size
    for y in range(h):
        for x in range(w) if y == 0 or y == h - 1 else (0, w - 1):
            a = before.getpixel((x, y))
            b = after.getpixel((x, y))
            if max(a[3], b[3]) <= 6 and abs(a[3] - b[3]) <= 1:
                after.putpixel((x, y), a)
    return after
