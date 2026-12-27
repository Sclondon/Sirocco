# Hard-wearing paint for the house ships' bakes (after the user's coordinator, 2026-12-26: crisp plates, worn bright edges,
# dark crevices, streaks along the hull, not soft noise). Works in tools/ship_bake.py's per-texel context c with places the ship gives:
# `flow` the way dirt runs (centimetres), `side` across it, `seam` centimetres to the nearest plate's edge, `tone` 0..1 a number a plate.
import numpy as np


def rnd(*a):
    h = 0.0
    for i, v in enumerate(a):
        h = h + v * (12.9898, 78.233, 37.719, 9.151)[i]
    return np.sin(h) * 43758.5453 % 1.0


def _hash(a, b, seed):
    h = (a * 374761393 + b * 668265263 + seed * 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def noise(x, y, seed=0, octaves=3):
    """Value noise of two coordinates, 0..1, a cell a unit."""
    t, a, tot = 0.0, 1.0, 0.0
    for o in range(octaves):
        u, v = np.asarray(x) * 2 ** o + 17.3 * o, np.asarray(y) * 2 ** o + 5.1 * o
        i, j = np.floor(u).astype(np.int64), np.floor(v).astype(np.int64)
        f, g = u - i, v - j
        f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
        t = t + a * ((_hash(i, j, seed + o) * (1 - f) + _hash(i + 1, j, seed + o) * f) * (1 - g) + (_hash(i, j + 1, seed + o) * (1 - f) + _hash(i + 1, j + 1, seed + o) * f) * g)
        tot += a
        a *= 0.5
    return t / tot


def step(x, at, sharp=8.0):
    """0 below `at`, 1 above, over 1/sharp."""
    return np.clip((x - at) * sharp + 0.5, 0, 1)


def boxes(a, b, rects):
    """Plates given as rectangles (a0, a1, b0, b1) in centimetres, later ones over earlier: (a number a plate, cm to its edge, cm past its
    start along a)."""
    tone, seam, run = np.zeros(a.shape), np.full(a.shape, 99.0), np.full(a.shape, 99.0)
    for i, (a0, a1, b0, b1) in enumerate(rects):
        d = np.minimum(np.minimum(a - a0, a1 - a), np.minimum(b - b0, b1 - b))
        m = d >= 0
        tone[m], seam[m], run[m] = rnd(i + 1.0, 3.0), d[m], (a - a0)[m]
        seam = np.where(m, seam, np.minimum(seam, -d))      # (the line shows on the plate under it too)
    return tone, seam, run


def courses(a, b, cuts, wide, seed, wrap=None):
    """Plates in rows along a, cut at `cuts` (uneven), each row's joints at its own uneven places about `wide` apart along b (or
    whole shares of `wrap`, a girth): (number, cm to the edge, cm past the row's start)."""
    cuts = np.asarray(cuts, float)
    i = np.clip(np.searchsorted(cuts, a) - 1, 0, len(cuts) - 2)
    lo, hi = cuts[i], cuts[i + 1]
    w = wide * (0.72 + 0.75 * rnd(i, seed, 1.0))
    if wrap:
        w = wrap / np.maximum(1, np.round(wrap / w))
    u = b / w + rnd(i, seed, 2.0)
    j = np.floor(u)
    # (each joint shifted a little of its own)
    s0, s1 = (0.34 * (rnd(j + k, i, seed) - 0.5) for k in (0, 1))
    f = u - j
    j2 = np.where(f < s0, j - 1, np.where(f > 1 + s1, j + 1, j))
    d = np.minimum(np.abs(f - s0), np.abs(f - 1 - s1)) * w
    return rnd(i, j2, seed), np.minimum(np.minimum(a - lo, hi - a), d), a - lo


class Paint:
    def __init__(self, c, img):
        self.c, self.img = c, img

    def lay(self, f, k):
        f = np.clip(f, 0, 1)[..., None]
        self.img[:] = self.img * (1 - f) + k * f

    def plates(self, m, tone, how=0.20, cool=None, warm=None):
        """Every plate its own shade; a few cooler or warmer altogether."""
        k = (1 + how * (tone - 0.5) * 2)[..., None]
        self.img[:] = np.where(m[..., None], self.img * k, self.img)
        if warm is not None:
            self.lay(np.where(m & (tone > 0.80), 0.42, 0), warm)
        if cool is not None:
            self.lay(np.where(m & (tone < 0.17), 0.42, 0), cool)

    def streaks(self, m, flow, side, dark, pale=None, long=95.0, fine=2.6, much=0.55, seed=5):
        """Dirt drawn out along the flow: broad runs, then thin ones, then a few pale scratches."""
        far = noise(flow / 170, side / 42, seed + 3, 3)
        a = noise(flow / long, side / (fine * 3.2), seed, 3)
        b = noise(flow / (long * 0.6), side / fine, seed + 1, 2)
        self.lay(np.where(m, step(a + 0.45 * (far - 0.5), 0.62, 9) * much * 0.75, 0), dark)
        self.lay(np.where(m, step(b + 0.5 * (far - 0.5), 0.70, 11) * much, 0), dark)
        if pale is not None:
            self.lay(np.where(m, step(noise(flow / (long * 0.45), side / (fine * 0.8), seed + 2, 2) - 0.25 * (far - 0.5), 0.80, 14) * much * 0.8, 0), pale)

    def seams(self, m, seam, run, side, ink, lip=None, wide=1.7, strong=0.85, trail=26.0, runs=0.6, seed=9):
        """Thin dark joints with a lit lip, grime gathered along them and running off down the flow."""
        c = self.c
        self.lay(np.where(m, np.exp(-seam / 4.5) * 0.36, 0), ink)
        n = noise(side / 2.4, run / 400, seed, 2)
        ln = trail * (0.4 + 1.3 * noise(side / 5.0, 0.0 * side, seed + 1, 2))
        self.lay(np.where(m, step(n, 0.56, 7) * np.clip(1 - run / ln, 0, 1) * runs, 0), ink)
        self.lay(np.where(m, np.clip(wide - seam + 0.5, 0, 1) * strong, 0), ink)
        if lip is not None:
            self.lay(np.where(m, np.clip(1.4 - np.abs(seam - wide - 1.6), 0, 1) * 0.42, 0), lip)
        c.height[:] = np.where(m, np.minimum(c.height, -0.012 * np.clip(wide + 0.8 - seam, 0, 1)), c.height)

    def worn(self, m, bright, bare=None, how=1.0, flow=None, side=None, seed=21):
        """Outward edges rubbed bright, ragged, with bitten chips behind them; crevices dark."""
        c = self.c
        a, b = (c.s + 0.6 * c.z, c.u + 0.3 * c.z) if flow is None else (flow, side)
        n = noise(a / 7.0, b / 7.0, seed, 3)
        big = noise(a / 60.0, b / 60.0, seed + 7, 2)
        if bare is not None:
            self.lay(np.where(m, step(c.edge * 0.95 + 1.25 * (n - 0.5) + 0.5 * (big - 0.5), 0.66, 9) * 0.80 * how, 0), bare)
        self.lay(np.where(m, step(c.edge * 1.2 + 0.85 * (n - 0.5) + 0.45 * (big - 0.5), 0.72, 8) * 0.92 * how, 0), bright)

    def crevices(self, m, dark, much=0.8):
        self.lay(np.where(m, np.clip(self.c.crev * 1.5 - 0.22, 0, 1) * much, 0), dark)
