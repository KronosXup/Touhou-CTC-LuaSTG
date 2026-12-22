"""Set the vertical origin once, at bitmap compilation time for spell-name Han only."""

import numpy as np
import raster_core as ukai
from rim_guard import rim_coverage

ordinary = ukai.align


def analyze(tile):
    a = np.asarray(tile, dtype=float)
    w = a[:, :, 0] * a[:, :, 3] / 65025.0
    m = w.sum(1)
    peaks = w.max(1)
    lin = np.arange(len(m))

    def tip(v):
        i = np.argmax(v > 0.33)
        return i + 0.5 - max(0.33, min(1, v[i])) - v[max(0, i - 1) : i].sum()

    top = tip(peaks)
    bottom = len(m) - 1 - tip(peaks[::-1])
    quant = np.interp(m.sum() * np.array([0.025, 0.975]), np.cumsum(m), lin) + 0.5
    ctr = 0.75 * (top + bottom) * 0.5 + 0.20 * quant.mean() + 0.05 * (m @ lin) / m.sum()
    return ctr, (w * w).sum() / w.sum(), top, bottom


def render(face, char, style, width, height):
    if not (style == "normal" and "一" <= char <= "鿿"):
        return ukai.glyph(face, char, style, width, height)
    # Keep each original horizontal sample and the same stroke and fill parameters.
    origins = []
    i = 0
    delta = 0

    def anchored(mask, bounds, box, size):
        nonlocal i
        if i == len(origins):
            origins.append(ordinary(mask, bounds, box, size))
        tile, ink = origins[i]
        i += 1
        if delta == 0:
            return tile, ink
        l, t, r, b = tile
        area = (l, t + delta, r, b + delta)
        if bounds[1] - area[1] < 2 or area[3] - bounds[3] < 2:
            return tile, ink
        # Use the game's unsharp and contrast correction with the chosen fixed crop.
        clipped = (l, area[1], r, area[3])
        return ordinary(mask, clipped, area, size)

    try:
        ukai.align = anchored

        def sample(y):
            nonlocal i, delta
            i = 0
            delta = y
            cell = rim_coverage(ukai.glyph(face, char, style, width, height))
            return cell, analyze(cell)

        cell, (old, cr, t, b) = sample(0)
        target = 10.64
        offset = round(6 * (old - target))
        if abs(old - target) <= 0.12:
            return cell

        def cost(v, k):
            cent, sharp, _top, _bot = v
            return (cent - target) ** 2 + 0.24 * max(0, cr - sharp) + 0.00033 * abs(k)

        best = cost((old, cr, t, b), 0), cell
        for k in dict.fromkeys([offset, offset - 1, offset + 1, offset - 2, offset + 2]):
            if k == 0 or abs(k) > 8:
                continue
            tile, score = sample(k)
            v = cost(score, k)
            if v < best[0]:
                best = (v, tile)
        return best[1]
    finally:
        ukai.align = ordinary


def center_gap(cell, char, style):
    # The short air gap in the three 1024-unit masters falls between texels.
    # Lower fill at the center seam while preserving the original dark stroke.
    if char not in "楼缕数":
        return cell
    if style == "normal" and cell.size == (20, 21):
        x, y = (7 if char == "数" else 12), 10
    elif style == "caption" and cell.size == (16, 16):
        x, y = (5 if char == "数" else 9), 8
    else:
        return cell
    r, _g, _b, a = cell.getpixel((x, y))
    if a > 175 and r > 108:
        cell = cell.copy()
        cell.putpixel((x, y), (108, 108, 110, a))
    return cell


def ink_hint(cell, char, style):
    # Grid-fit counters too small to survive reduction to 20×21.
    # Do not change origin, stroke extents, alpha or the original title atlas.
    if style != "normal" or cell.size != (20, 21) or char not in "鲁显错调静摇":
        return cell
    cell = cell.copy()

    def inside(y, cols, limit, boost=False):
        for x in cols:
            r, _g, _b, a = cell.getpixel((x, y))
            if a < 180:
                continue
            r = max(r, limit) if boost else min(r, limit)
            cell.putpixel((x, y), (r, r, min(r + 2, 255), a))

    if char == "摇":
        # Keep the two windows in 缶 open at the normal spell title size.
        for y in (11, 12):
            inside(y, [10, 11, 14], 50)
        for y in (14, 15):
            inside(y, [11, 14], 55)
            inside(y, [13], 136)
            inside(y, [12], 218, True)
        inside(16, [10, 11, 12, 13, 14, 15], 205, True)
        inside(7, [11], 34)
        inside(6, [12, 13], 121)
    if char == "静":
        inside(6, [10, 11, 12, 13, 14], 216)
        inside(7, [10, 13], 214)
        inside(7, [12], 84)
        inside(8, [12], 208)
        # Run the three horizontal strokes of 青 on separate scanlines.
        inside(5, [4, 5, 7, 8], 168, True)
        inside(6, [4, 5, 7, 8], 84)
        inside(7, [4, 5, 7, 8], 220, True)
        inside(8, [4, 5, 7], 70)
        inside(8, [8], 78)
        inside(9, [9], 67)
        # Preserve both open cells in the lower part of 青 and in 争.
        for y in (11, 13):
            inside(y, [5, 6], 50)
        for y in (10, 12):
            inside(y, [13], 46)
            inside(y, [9, 10, 11], 64)
        inside(11, [8], 55)
        inside(12, [8], 55)
        inside(12, [14], 205, True)
        inside(13, [10, 11, 12, 13], 205, True)
    if char == "鲁":
        for y in [8, 10]:
            inside(y, [7, 8, 11, 12], 54)
            inside(y, [6, 10], 136)
        inside(7, range(6, 14), 207, True)
        inside(9, range(6, 14), 216, True)
        inside(11, range(6, 14), 121)
        inside(12, range(3, 17), 235, True)
        for y in (13, 15):
            inside(y, range(7, 13), 49)
        inside(14, range(6, 14), 201, True)
    if char == "显":
        for y in (6, 8):
            inside(y, range(7, 13), 66)
        for y in (5, 7, 9):
            inside(y, range(6, 14), 202, True)
    if char == "错":
        for y in (12, 14):
            inside(y, range(11, 14), 51)
        for y in (11, 13, 15):
            inside(y, range(10, 15), 195, True)
    if char == "调":
        inside(13, [12, 13], 38)
    return rim_coverage(cell)
