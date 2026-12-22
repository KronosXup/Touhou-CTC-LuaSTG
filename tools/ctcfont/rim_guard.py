"""Extra alpha for a glyph's black rim at the game's 20 x 21 texel size.
Run inside the atlas builder, after the face has been sampled, before packing.
"""

import numpy as np
from PIL import Image


def rim_coverage(cell):
    data = np.array(cell, dtype=np.float32)
    a = data[:, :, 3]
    # Decode the visible ink separately from the background stroke.
    ink = np.maximum(data[:, :, 0] - 8.0, 0.0) * (a / 247.0)
    pad = np.pad(ink, 1)
    above, below = pad[:-2, 1:-1], pad[2:, 1:-1]
    west, east = pad[1:-1, :-2], pad[1:-1, 2:]
    near = np.maximum.reduce((above, below, west, east))
    corners = np.maximum.reduce((pad[2:, 2:], pad[:-2, :-2], pad[2:, :-2], pad[:-2, 2:]))
    # Top up only the missing part. Leave the original feathering outside the rim.
    limit = np.maximum(
        np.clip((near - 72.0) * 4.1, 0.0, 205.0), np.clip((corners - 106.0) * 1.28, 0.0, 130.0)
    )
    dst = np.maximum(a, np.rint(limit))
    if not np.any(dst > a):
        return cell
    # Preserve the premultiplied ink. All new coverage is the original ink's dark outline.
    factor = np.divide(a, dst, out=np.ones_like(a), where=dst > 0)
    for k, dark in enumerate((8.0, 8.0, 10.0)):
        data[:, :, k] = dark + (data[:, :, k] - dark) * factor
    data[:, :, 3] = dst
    return Image.fromarray(np.rint(data).clip(0, 255).astype("uint8"))
