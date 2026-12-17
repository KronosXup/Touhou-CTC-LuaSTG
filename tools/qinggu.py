"""CTC Li Study, derived from Qinggu Li SC. Arphic Public License (ARPHICPL.TXT).

Copyright 1999 Arphic Technology Co., Ltd. Copyright 2026 Qinggu Li Project.
Modified 2026-12-17 for CTC: 70 ideographs and punctuation, 38 additional
medians from Hanzi Writer Data, revised stroke weights and proportions.
Upstream: https://github.com/IIzzaya/project-qing-font
"""

import io
import math
from itertools import pairwise

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from shapely.affinity import affine_transform
from shapely.geometry import Polygon
from shapely.geometry.polygon import orient
from shapely.ops import unary_union


def polygons(geometry):
    if geometry.geom_type == "Polygon":
        return [geometry]
    return [g for g in geometry.geoms if g.geom_type == "Polygon"]


def brush(stroke, count, index, all_strokes):
    """Faceted reverse-contrast ribbon: 79-unit horizontal, 43-unit vertical.
    Mild horizontal leveling; deliberately square ends, tapered falling tails.
    Every stroke is independently unioned; final glyph union removes overlaps.
    """
    pts = [(512 + (x - 512) * 0.965, 420 + (y - 420) * 1.015) for x, y in stroke]
    # Level shallow rightward runs, retaining a small amount of brush ascent.
    for j in range(len(pts) - 1):
        a, b = pts[j], pts[j + 1]
        if b[0] - a[0] > 12 and abs(b[1] - a[1]) < (b[0] - a[0]) * 0.35:
            center = (a[1] + b[1]) / 2
            pts[j] = (a[0], center + (a[1] - center) * 0.18)
            pts[j + 1] = (b[0], center + (b[1] - center) * 0.18)
    density = max(0.60, 1 - max(0, count - 8) * 0.017)
    pieces = []
    for j, (a, b) in enumerate(pairwise(pts)):
        dx, dy = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dy)
        if length < 0.1:
            continue
        nx, ny = -dy / length, dx / length
        horizontal = abs(dx) / length
        width = (43 + 36 * horizontal**1.7) * density
        if horizontal > 0.90 and abs(dx) > 35:
            # Protect counters: heavy parallel strokes must still leave white.
            mid_y = (a[1] + b[1]) / 2
            left, right = sorted((a[0], b[0]))
            gaps = []
            for other_index, other in enumerate(all_strokes):
                if other_index == index:
                    continue
                for u, v in pairwise(other):
                    ux, vx = 512 + (u[0] - 512) * 0.965, 512 + (v[0] - 512) * 0.965
                    if abs(vx - ux) < 35 or abs(v[1] - u[1]) > abs(vx - ux) * 0.45:
                        continue
                    overlap = min(right, max(ux, vx)) - max(left, min(ux, vx))
                    gap = abs(mid_y - (420 + ((u[1] + v[1]) / 2 - 420) * 1.015))
                    if overlap > min(right - left, abs(vx - ux)) * 0.35 and gap > 22:
                        gaps.append(gap)
            if gaps:
                width = min(width, max(28, min(gaps) * 0.64))
        # Broad, chisel-cut starts and a restrained flare at horizontal endings.
        f0 = 1.22 if j == 0 else 0.96
        f1 = 1.20 if j == len(pts) - 2 and horizontal > 0.85 else 0.96
        if j == len(pts) - 2 and dy < 0 and horizontal < 0.85:
            f1 = 0.20
        wa, wb = width * f0 / 2, width * f1 / 2
        ext = 3 * density
        ax, ay = a[0] - dx / length * ext, a[1] - dy / length * ext
        bx, by = b[0] + dx / length * ext, b[1] + dy / length * ext
        # Alternating 1.4-unit facets are designed outline detail, not raster noise.
        notch = 1.4 * ((index + j) % 3 - 1)
        p = Polygon(
            [
                (ax + nx * wa, ay + ny * wa),
                (bx + nx * wb, by + ny * wb),
                (bx - nx * wb, by - ny * wb),
                (ax - nx * wa + notch, ay - ny * wa),
            ]
        )
        pieces.append(p)
    if not pieces:
        x, y = pts[0]
        pieces = [
            Polygon(
                [(x - 14, y - 24), (x + 16, y - 20), (x + 13, y + 25), (x - 12, y + 28)]
            )
        ]
    return unary_union(pieces).buffer(0).simplify(0.8, preserve_topology=True)


def rings(geom):
    for p in polygons(geom):
        p = orient(p, sign=-1)
        yield list(p.exterior.coords)[:-1]
        for interior in p.interiors:
            yield list(interior.coords)[:-1]


def glyph(geom):
    pen = TTGlyphPen(None)
    if geom is not None:
        for ring in rings(geom):
            coords = [(round(x), round(y)) for x, y in ring]
            if len(set(coords)) < 3:
                continue
            pen.moveTo(coords[0])
            for point in coords[1:]:
                pen.lineTo(point)
            pen.closePath()
    return pen.glyph()


def font_bytes(medians):
    geometries = {"、": Polygon([(100, 70), (155, 10), (145, -5), (91, 45)])}
    for char, lines in medians.items():
        strokes = [
            affine_transform(brush(s, len(lines), i, lines), [1, 0, 0, 0.92, 0, 35])
            for i, s in enumerate(lines)
        ]
        geometries[char] = unary_union(strokes).buffer(0)

    def rect(a, b, c, d):
        return Polygon([(a, b), (c, b), (c, d), (a, d)])

    charset = set(geometries) | {" ", "　"}
    order = [".notdef", "space", "ideographicspace"] + [
        f"u{ord(c):05X}" for c in sorted(charset - {" ", "\u3000"})
    ]
    cmap = {
        ord(c): (
            "space"
            if c == " "
            else "ideographicspace"
            if c == "\u3000"
            else f"u{ord(c):05X}"
        )
        for c in charset
    }
    g = {
        ".notdef": glyph(rect(150, 0, 850, 800).difference(rect(180, 30, 820, 770))),
        "space": glyph(None),
        "ideographicspace": glyph(None),
    }
    g.update({cmap[ord(c)]: glyph(geometries[c]) for c in charset - {" ", "\u3000"}})
    fb = FontBuilder(1024, isTTF=True)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(g)
    fb.setupHorizontalMetrics(
        {
            name: (
                512 if name == "space" else 1024,
                0
                if name in ["space", "ideographicspace"]
                else getattr(g[name], "xMin", 0),
            )
            for name in order
        }
    )
    fb.setupHorizontalHeader(ascent=920, descent=-104, lineGap=80)
    fb.setupVerticalMetrics(
        {name: (1024, 900 - getattr(g[name], "yMax", 0)) for name in order}
    )
    fb.setupVerticalHeader(ascent=512, descent=-512, lineGap=0)
    family = "CTC Li Study"
    fb.setupNameTable(
        {
            "familyName": family,
            "styleName": "Regular",
            "uniqueFontIdentifier": "CTCLiStudy-1.001",
            "fullName": f"{family} Regular",
            "psName": "CTCLiStudy-Regular",
            "version": "Version 1.001",
            "copyright": "Copyright 1999 Arphic Technology Co., Ltd. Skeleton data: Make Me a Hanzi contributors. Modified 2026-09-05: new reverse-contrast polygon outlines and composed rare glyphs, Qinggu Li Project. Adapted 2026-12-17 for 16 stage titles, with broader glyphs, adjusted strokes and 38 extra glyphs from Hanzi Writer Data 2.0.1 and a limited repertoire.",
            "licenseDescription": "Arphic Public License; see ARPHICPL.TXT distributed with this font.",
            "licenseInfoURL": "https://github.com/skishore/makemeahanzi/tree/master/APL",
        }
    )
    fb.setupOS2(
        sTypoAscender=920,
        sTypoDescender=-104,
        sTypoLineGap=80,
        usWinAscent=960,
        usWinDescent=160,
        fsSelection=0x40,
        usWeightClass=400,
        fsType=0,
    )
    fb.setupPost()
    fb.setupMaxp()
    fb.font["head"].created = fb.font["head"].modified = 3871411200
    fb.font.recalcTimestamp = False
    data = io.BytesIO()
    fb.save(data)
    return data.getvalue()
