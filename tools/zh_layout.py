"""Prepare screen-pixel offsets for the Simplified Chinese resource directory."""

import re
from itertools import pairwise
from math import floor

from thbwiki import BOSSES
from zh_hans import latin_cells, table_rows, track_cells
from zh_spacing import fit_latin, layout, metrics, pixels, spans


def sparse(offsets):
    return [[i, dx, dy] for i, (dx, dy) in enumerate(offsets, 1) if dx or dy]


def advances(cells, gap, spacing=(), *, measuring=False):
    """Centres and advance widths in src/text.lua, before scaling."""
    for i, (page, u, _, w, _, kerning, _) in enumerate(cells):
        prev = cells[i - 1] if i else None
        extra = (
            4 if page == -1 and (measuring or u >= 0) and prev and prev[0] != -1 else 0
        )
        if u == -1:
            # Spell Practice counts a space only once while fitting the line.
            space = w + (prev[3] * 0.5 if prev and not measuring else 0)
        elif u == -2:
            space = 0
        else:
            space = w * 0.5
        if i + 1 < len(cells):
            space += cells[i + 1][3] * 0.5
        if spacing:
            space += spacing[i]
        yield extra, max(0, space - kerning + gap)


def origins(cells, x, k, gap, forms=None, spacing=()):
    start = x
    for i, (cell, (extra, advance)) in enumerate(
        zip(cells, advances(cells, gap, spacing))
    ):
        page, u, _, w, *_ = cell
        if u == -2:
            x = start
        if u < 0:
            yield None
        else:
            x += extra * k
            if forms and page >= 0:
                picture = forms[i]
                left = x + (picture[3] - w * k) * 0.5 - picture[3] * 0.5
            else:
                picture = cell
                left = x - w * k * 0.5
            yield floor(left + 0.5), picture
        x += advance * k


def width(cells, gap, spacing=()):
    total = 0
    for i, cell in enumerate(cells):
        if i and cell[0] == -1 and cells[i - 1][0] != -1:
            total += 4
        total += cell[3]
        if i + 1 < len(cells):
            total += gap - cell[5]
    return total + sum(spacing)


def live_text(font, forms, lookup, scripts, labels, sources):
    offsets = {"dialogue": {}, "name": {}, "caption": {}}
    inline = latin_cells(font)
    normal = forms["normal"]

    def save(kind, line, items):
        moves = sparse(layout(list(items), lookup))
        if moves and offsets[kind].setdefault(line, moves) != moves:
            raise ValueError("Inconsistent spacing for repeated line")

    for path, lines in scripts.items():
        if not path.startswith("script/"):
            continue
        for pos, text in enumerate(lines):
            # Character headers have a single source, dialogue has one per line.
            if not isinstance(sources[f"{path}/{pos}"][0], list):
                continue
            scale = 0.91
            rows = []
            for line in re.sub(r"\\c\[\w+\]", "", text).split("\\n"):
                base = [inline[c][0] if c in inline else normal[c] for c in line]
                small = [
                    inline[c][1] if c in inline else forms["dialogue"][c] for c in line
                ]
                adj = [
                    -1
                    if a in inline and b in inline
                    else 1
                    if a in inline or b in inline
                    else 0
                    for a, b in pairwise(line)
                ] + [0]
                scale = min(scale, 322 / max(1, width(base, -1, adj)))
                rows.append((line, base, small, adj))
            if scale >= 0.89:
                for line, base, small, adj in rows:
                    save("dialogue", line, origins(base, 69, scale, -1, small, adj))

    for idx in BOSSES.values():
        name, caption = labels[str(idx)], labels[str(idx + 28)]
        large = [font[16][c] if c.isascii() else normal[c] for c in name]
        small = [font[12][c] if c.isascii() else normal[c] for c in caption]
        a, b = width(large, -3), width(small, -3)
        box = min(260, max(86, a + 12, b * 0.78 + 12))
        x = 404 - box
        if a <= box - 12:
            save("name", name, origins(large, x + 15, 1, -3))
        k = min(0.78, (box - 12) / max(1, b))
        if k >= 0.7799:
            pictures = [forms["caption"].get(c) for c in caption]
            save("caption", caption, origins(small, x + 14, k, -3, pictures))
    return offsets


def extent(cells, gap):
    # spellview.lua measures the unscaled right edge before fitting a label.
    right = left = 0
    for cell, (extra, advance) in zip(cells, advances(cells, gap, measuring=True)):
        if cell[1] == -2:
            left = 0
            continue
        left += extra
        right = max(right, left + cell[3] * 0.5)
        left += advance
    return right + cells[0][3] * 0.5


def practice(rows, lookup):
    result = {}

    def add(index, x, available, limit=1, gap=-2):
        cells = list(zip(*rows[index]))
        k = min(limit, available / extent(cells, gap))
        items = list(origins(cells, x + cells[0][3] * k * 0.5, k, gap))
        moves = sparse(layout(items, lookup, k))
        if moves:
            key = floor(k * 100000 + 0.5)
            if result.setdefault(index, {}).setdefault(key, moves) != moves:
                raise ValueError(f"Inconsistent label {index} at scale {k}")

    # Same names in the rank list and the single-difficulty list.
    for i in range(707, 735):
        add(i, 29, 118, 0.83)
        add(i, 41, 157, 0.92)
    for i in range(763, 1151):
        add(i, 172, 263)
        add(i, 110, 312)
        comment = i + 426
        lines = 1 + rows[comment][1].count(-2)
        add(comment, 23, 411, min(1, 82 / (lines * 22)), -1)
    return result


def track_spacing(cells, offsets, atlas, letters):
    if not any(tuple(v[:5]) in letters for v in cells):
        return
    ink = []
    for i, item in enumerate(origins(cells, 0, 1, -2)):
        if not item or item[1][0] < 0:
            continue
        left, cell = item
        p, x, y, w, h, k, base = cell
        tile = atlas[p].crop((x, y, x + w, y + h))
        left += offsets[i][0]
        top = floor(base - h * 0.5 + 0.5) + offsets[i][1]
        rows = {
            j + top: (l + left, r + left) for j, l, r in spans(pixels(tile), 75 * 255)
        }
        alpha = tuple(cell[:5]) in letters
        # A narrow letter before a space (e.g. Till When?) can hit the
        # zero-advance clamp. Moving it would shift the following word.
        clamp = (
            i + 1 < len(cells)
            and cells[i + 1][1] == -1
            and (w + cells[i + 1][3]) * 0.5 - k - 2 <= 2
        )
        ink.append((i, alpha, not alpha or clamp, rows))
    fit_latin(ink, offsets)


def cached(name, rows, lookup, atlas, letters):
    result = {}
    ranges = (
        ((501, 539), (641, 679), (1151, 1189)) if name == "MENU" else ((669, 1057),)
    )
    for first, end in ranges:
        for i in range(first, end):
            cells = list(zip(*rows[i]))
            gap = -2 if name == "MENU" else -1
            offsets = layout(list(origins(cells, 0, 1, gap)), lookup)
            if first == 501:
                track_spacing(cells, offsets, atlas, letters)
            if first == 1151:
                line = -((1 + rows[i][1].count(-2)) // 2)
                for j, code in enumerate(rows[i][1]):
                    if code == -2:
                        line += 1
                    else:
                        x, y = offsets[j]
                        offsets[j] = (x, y + line)
            moves = sparse(offsets)
            if moves:
                result[i] = moves
    return result


def prepare(archive, font, forms, atlas, labels, scripts, sources):
    lookup = metrics(forms, atlas)
    result = live_text(font, forms, lookup, scripts, labels["MENU"], sources)
    letters = {tuple(v[:5]) for c, v in track_cells(font).items() if c.isalpha()}
    for name, rows in table_rows(archive, font, labels, forms["normal"]):
        if name == "MENU":
            result["practice"] = practice(rows, lookup)
        if name in ("MENU", "SPELL"):
            result[name] = cached(name, rows, lookup, atlas, letters)
        if name == "SPELL":
            break
    return result
