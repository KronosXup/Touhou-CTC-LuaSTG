"""Optical spacing for Chinese bitmap cells and mixed music titles."""

from dataclasses import dataclass
from functools import lru_cache
from itertools import pairwise
from statistics import fmean

from PIL import Image
from ukai import JAPANESE_SIGNS


@dataclass(frozen=True)
class Ink:
    left: int
    right: int
    start: float
    end: float
    dy: int
    rows: tuple


def axis(weights, edges):
    # Downweight isolated tips without losing them in the collision check.
    used = [i for i, v in enumerate(edges) if v * 100 >= 33 * 255**2]
    if not used:
        raise ValueError("Empty foreground in Chinese bitmap")
    total = sum(weights)
    acc = 0
    cuts = []
    for i, v in enumerate(weights):
        acc += v
        if not cuts and acc * 1000 >= 27 * total:
            cuts.append(i)
        if acc * 1000 >= 973 * total:
            cuts.append(i)
            break
    lo, hi = used[0], used[-1]
    return lo, hi, (3 * lo + cuts[0]) / 4, (3 * hi + cuts[1]) / 4


def pixels(tile):
    red = tile.getchannel("R").tobytes()
    alpha = tile.getchannel("A").tobytes()
    values = [r * a for r, a in zip(red, alpha)]
    w = tile.width
    return [values[i : i + w] for i in range(0, len(values), w)]


def spans(rows, threshold):
    for j, row in enumerate(rows):
        indices = [i for i, value in enumerate(row) if value >= threshold]
        if indices:
            yield j, indices[0], indices[-1]


def measure(tile):
    rows = pixels(tile)
    cols = list(zip(*rows))
    xs, ys = list(map(sum, cols)), list(map(sum, rows))
    left, right, start, end = axis(xs, list(map(max, cols)))
    _, _, top, bottom = axis(ys, list(map(max, rows)))
    centre = (top + bottom) / 2
    mass = sum(i * w for i, w in enumerate(ys)) / sum(ys)
    # Short characters keep their natural baseline. For tall glyphs the
    # visual centre can miss the box midpoint by one full screen pixel.
    h = tile.height
    target = h / 2 - 1.45
    delta = target - centre
    height = bottom - top
    shift = height >= h * 0.39 and abs(delta) >= 0.68
    if height >= h * 0.53 and abs(target - mass) > 0.82 and abs(delta) > 0.32:
        shift |= (target - mass) * delta > 0 and abs(
            target - (centre + mass) / 2
        ) > 0.66
    dy = (1 if delta > 0 else -1) if shift else 0
    return Ink(left, right, start, end, dy, tuple(spans(rows, 0.33 * 255**2)))


def metrics(forms, atlas):
    han = {
        tuple(cell[:5])
        for table in forms.values()
        for c, cell in table.items()
        if "\u4e00" <= c <= "\u9fff" and c not in JAPANESE_SIGNS
    }

    @lru_cache(None)
    def lookup(cell, scale):
        if cell not in han:
            return None
        p, x, y, w, h = cell
        tile = atlas[p].crop((x, y, x + w, y + h))
        if scale != 1:
            size = max(1, round(w * scale)), max(1, round(h * scale))
            tile = tile.resize(size, Image.Resampling.BILINEAR)
        return measure(tile)

    return lookup


def gap(a, b):
    x, left = a
    y, right = b
    return y + right.left - x - left.right - 1


def nearest(a, b, vertical):
    """Smallest horizontal gap between strokes on the same scanline."""
    x, left = a
    y, right = b
    rows = {j: lo for j, lo, hi in right.rows}
    dy = left.dy - right.dy if vertical else 0
    return (
        y
        - x
        - 1
        + min(
            (rows[j + dy] - hi for j, lo, hi in left.rows if j + dy in rows), default=50
        )
    )


def fit(run):
    """Minimize uneven gaps, pinning the ends of each Han run."""
    n = len(run)
    if n < 3:
        return [0] * n
    gaps = [y + b.start - x - a.end - 1 for (x, a), (y, b) in pairwise(run)]
    mean = fmean(gaps)
    # Retain only the cheapest path ending at each permitted offset.
    states = {0: (0, [0])}
    for i, value in enumerate(gaps, 1):
        a, b = run[i - 1], run[i]
        bare = gap(a, b)
        old, new = nearest(a, b, False), nearest(a, b, True)
        options = {}
        for now in (0,) if i == n - 1 else (0, -1, 1):
            for last, (cost, path) in states.items():
                delta = now - last
                if bare + delta < 0 or new + delta < min(1, old):
                    continue
                # Only a particularly wide gap can absorb two inward steps.
                if abs(delta) > 1 and not (delta < 0 and bare >= 4):
                    continue
                score = (
                    cost + (value + delta - mean) ** 2 + 0.19 * now**2 + 0.13 * delta**2
                )
                if new + delta <= 0:
                    score += 2.5
                if now not in options or score < options[now][0]:
                    options[now] = score, path + [now]
        states = options
    if not states:
        return [0] * n
    dx = states[0][1]
    edges = [gap(a, b) for a, b in pairwise(run)]
    adjusted = [d + y - x for d, (x, y) in zip(edges, pairwise(dx))]
    if sum(v * v for v in adjusted) > sum(v * v for v in edges):
        return [0] * n
    return dx


def fit_run(run):
    dx = fit(run)
    dy = [shape.dy for _, shape in run]

    def safe(vertical):
        for i, (a, b) in enumerate(pairwise(run)):
            if nearest(a, b, vertical) + dx[i + 1] - dx[i] < min(
                1, nearest(a, b, False)
            ):
                return False
        return True

    if not safe(True):
        dy = [0] * len(run)
        if not safe(False):
            dx = [0] * len(run)
    return list(zip(dx, dy))


def layout(items, lookup, scale=1):
    """Items are None or (snapped left, cell). Break at spaces and punctuation."""
    offsets = [(0, 0)] * len(items)
    run = []
    for j, item in enumerate([*items, None]):
        ink = item and lookup(tuple(item[1][:5]), scale)
        if ink is not None:
            run.append((item[0], ink))
        elif run:
            offsets[j - len(run) : j] = fit_run(run)
            run = []
    return offsets


def fit_latin(ink, offsets):
    """Borrow space inside a bilingual title without moving its ends."""
    states = {0: (0, [0])}
    for j, ((_, alpha, _, a), (_, beta, fixed, b)) in enumerate(pairwise(ink), 1):
        room = min((b[y][0] - a[y][1] - 1 for y in a if y in b), default=999)
        moves = (0,) if fixed or j + 1 == len(ink) else (0, -1, 1, -2, 2, -3, 3)
        options = {}
        for x in moves:
            for last, (cost, path) in states.items():
                new = room + x - last
                if new < min(room, 1) or (room >= 6 and new < 5):
                    continue
                score = cost + x * x + abs(x - last) * 0.1
                if alpha and beta and new < 1:
                    score += 100000 if new < 0 else 75
                if x not in options or score < options[x][0]:
                    options[x] = score, path + [x]
        states = options
    for (i, *_), move in zip(ink, states[0][1]):
        if move:
            offsets[i] = (offsets[i][0] + move, offsets[i][1])
