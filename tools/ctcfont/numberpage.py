"""Static Wang digits for inline text, independent of the game counters."""

import numpy as np
import raster_core as ukai
from PIL import Image
from raster import Face
from rim_guard import rim_coverage


def digits(raw):
    face = Face(raw)
    image = Image.new("RGBA", (256, 64), (0, 0, 0, 0))
    lines = ["return {"]
    for i in range(10):
        cells = []
        for style, width, height, top, sizes in (
            ("normal", 20, 21, 0, (85, 105, 7)),
            ("dialogue", 18, 19, 32, (78, 96, 6)),
        ):
            prev = ukai.SIZES[style]
            try:
                ukai.SIZES[style] = sizes
                sample = ukai.glyph(face, chr(0xFF10 + i), style, width, height)
            finally:
                ukai.SIZES[style] = prev
            sample = rim_coverage(sample)
            a = np.asarray(sample, dtype=float)
            y, x = np.nonzero(a[:, :, 0] * a[:, :, 3] >= 75 * 255)
            w = int(x.max() - x.min()) + 6
            left = int(x.min() + x.max() + 1 - w) // 2
            up = round((int(y.max() + y.min()) + 1 - height) / 2)
            pos = i * 24 + 2
            image.paste(sample, (pos, top))
            cells.append(f"{{21,{pos + left},{top},{w},{height},2,{-up}}}")
        lines.append(f'["{i}"]={{{",".join(cells)}}},')
    return image, ("\n".join(lines + ["}", ""])).encode("utf-8")
