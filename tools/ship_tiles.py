# Uneven courses of tiles or plates painted over a ship by place, for the bake scripts (bake_nacre.py, bake_verdane.py,
# bake_aurelline.py): numpy arrays in, a hash a tile and the distance to its edge out.
import numpy as np


def h2(a, b, seed):
    """A steady random 0..1 for each pair of whole numbers."""
    v = (a.astype(np.int64) * 374761393 + b.astype(np.int64) * 668265263 + seed * 1274126177) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65535.0


def tiles(a, b, w, h, seed):
    """Courses h high of tiles about w long, half of them cut in two (a along, b across, metres): (which, which course,
    how near the tile's edge in metres)."""
    row = np.floor(b / h)
    c = (a + h2(row, row * 0, seed) * w) / w
    n = np.floor(c)
    f = c - n
    split = h2(n, row, seed + 1) > 0.5
    half = np.where(split & (f > 0.55), 1, 0)
    e = np.minimum(np.minimum(f, 1 - f), np.where(split, np.abs(f - 0.55), 9)) * w
    fb = b / h - row
    return n * 2 + half, row, np.minimum(e, np.minimum(fb, 1 - fb) * h)


def groove(c, m, d, wide, deep=0.010):
    """Cut a seam into the height the normal map is baked from: d the distance to it, in metres."""
    c.height[:] = np.where(m, np.minimum(c.height, -deep * np.clip(1.4 - d / wide, 0, 1)), c.height)


def lay(img, f, k):
    """Paint k over img, f (0..1) thick."""
    f = f[..., None] if f.ndim == 2 else f
    img[:] = img * (1 - f) + k * f
