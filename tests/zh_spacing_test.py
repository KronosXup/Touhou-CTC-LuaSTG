"""Spacing checks with small synthetic masks and cache rows."""

import sys
import unittest
from importlib.util import find_spec
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))

from zh_hans import offsets, shift_cached

ENABLED = find_spec("PIL") and find_spec("fontTools")
if ENABLED:
    from PIL import Image, ImageDraw
    from ukai import strengthen_rim
    from zh_layout import extent, origins
    from zh_spacing import Ink, fit_latin, layout, measure, metrics


class TextCaches(unittest.TestCase):
    def test_no_drift_or_shared_mutation(self):
        row = [[0] * 3, [0, 20, 40], [0] * 3, [20] * 3, [21] * 3, [2] * 3, [1] * 3]
        cells = [row, row]
        shift_cached(cells, {"0": [[2, 1, -1]]})
        self.assertEqual(cells[0][5], [1, 3, 2])
        self.assertEqual(cells[0][6], [1, 0, 1])
        self.assertEqual(cells[1][5:], [[2] * 3, [1] * 3])

    def test_bad_offsets(self):
        for bad in ([[3, 1, 0]], [[1, -2, 0]], [[1, 0, 0.5]], [[1, 0, 1], [1, 0, -1]]):
            with self.assertRaises(ValueError):
                offsets(bad, 2)


@unittest.skipUnless(ENABLED, "Install the bitmap dependencies")
class InkSpacing(unittest.TestCase):
    def test_unequal_ink_widths(self):
        def shape(l, r):
            return Ink(l, r, l, r, 0, ((5, l, r),))

        shapes = [shape(2, 15), shape(3, 14), shape(4, 14)]
        run = [(15 * i, (i,)) for i in range(3)]

        def lookup(cell, k):
            return shapes[cell[0]]

        # Equal advances leave gaps of two and four pixels.
        self.assertEqual(layout(run, lookup), [(0, 0), (1, 0), (0, 0)])
        self.assertEqual(layout([run[0], None, run[2]], lookup), [(0, 0)] * 3)

    def test_vertical_alignment_and_protected_marks(self):
        tile = Image.new("RGBA", (18, 19))
        ImageDraw.Draw(tile).rectangle((2, 3, 14, 15), fill="white")
        self.assertEqual(measure(tile).dy, -1)
        ImageDraw.Draw(tile).rectangle((0, 0, 17, 18), fill=(0, 0, 0, 0))
        ImageDraw.Draw(tile).line((1, 11, 15, 11), fill="white")
        self.assertEqual(measure(tile).dy, 0)
        mark = (0, 0, 0, 18, 19)
        for char in ("♪", "。", "雑", "様"):
            self.assertIsNone(metrics({"dialogue": {char: mark}}, [tile])(mark, 1))

    def test_rim_keeps_light_strokes(self):
        a = Image.new("RGBA", (1, 1), (190, 190, 188, 111))
        b = Image.new("RGBA", (1, 1), (0, 0, 0, 223))
        out = strengthen_rim(a, b, 0.5).getpixel((0, 0))
        self.assertEqual(out[3], 167)
        for k, tone in enumerate((8, 8, 10)):
            self.assertLessEqual(
                abs((out[k] - tone) * out[3] - (a.getpixel((0, 0))[k] - tone) * 111), 84
            )

    def test_word_spacing_at_scale(self):
        han = (0, 0, 0, 20, 21, 2, 1)
        space = (-1, -1, -1, 5, 24, 12, 1)
        cells = [han, space, han]
        # Measurement and drawing handle the same space differently.
        self.assertEqual(extent(cells, -2), 33.5)
        out = list(origins(cells, 10, 1, -2))
        self.assertEqual([out[0][0], out[1], out[2][0]], [0, None, 20])

    def test_title_protects_fixed_letters(self):
        cells = [
            (i, True, i == 3, {0: (l, r)})
            for i, (l, r) in enumerate(((0, 5), (9, 12), (12, 15), (19, 22)))
        ]
        result = [(0, 0)] * len(cells)
        fit_latin(cells, result)
        self.assertEqual(result, [(0, 0), (-1, 0), (1, 0), (0, 0)])


if __name__ == "__main__":
    unittest.main()
