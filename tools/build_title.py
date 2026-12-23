"""The title lettering: chisel-cut, weathered sandstone letters drawn as artwork, baked once to a PNG.

"C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P tools/build_title.py -- [WORD]

(Blender only for its Python and numpy: nothing is rendered.) Writes assets/ui/title/title.png (RGBA, a soft
dark halo baked round the letters so they read over any sky). The name is a placeholder: to redo it, give
another word made of the letters in GLYPHS, or draw new ones there. Each glyph is closed outlines on a grid 10
high (x right, y up); an outline inside another is a hole (even-odd fill). The carving comes from the letters'
own shape: height rises with distance from the edge up to BEVEL, so the chamfers meet in a ridge down each
stroke (a V-cut, as in letters cut in stone), lit low from the upper left. Shapes, stone and light are Claude's
picks.
"""
import os
import sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_PNG = os.path.join(ROOT, "assets", "ui", "title", "title.png")

T = 2.4  # stroke
GAP = 3.2  # between letters (wide spaced)
THIN = 0.3  # grid units taken off every edge: strokes 2.4 drawn, 1.8 shown
PX = 23.0  # pixels per grid unit (about 1650 px across: sharp at 0.9 of a big phone's width, ~3 MB of video memory)
MARGIN = 2.2  # units round the word (room for the halo)
BEVEL = 0.5 * (T - 2 * 0.3)  # the chamfer's width: over half the stroke, so the faces meet in a ridge
SLIT = None  # (lo, hi) grid units: a hair cut across every letter (it made the I read as "!" once thinned)

GLYPHS = {
    "S": (8.5, [[(0, 0), (6.3, 0), (8.5, 2.2), (8.5, 4.2), (6.5, 6.2), (T, 6.2), (T, 7.6), (8.5, 7.6), (8.5, 10),
                 (2.2, 10), (0, 7.8), (0, 5.8), (2.0, 3.8), (6.1, 3.8), (6.1, T), (0, T)]]),
    "I": (T, [[(0, 0), (T, 0), (T, 10), (0, 10)]]),
    "R": (8.9, [[(0, 0), (T, 0), (T, 4.4), (3.9, 4.4), (6.3, 0), (8.9, 0), (6.5, 4.5), (8.5, 6.0), (8.5, 7.9),
                 (6.4, 10), (0, 10)],
                [(T, 6.4), (6.1, 6.4), (6.1, 7.0), (5.5, 7.6), (T, 7.6)]]),
    "O": (9.4, [[(2.3, 0), (7.1, 0), (9.4, 2.3), (9.4, 7.7), (7.1, 10), (2.3, 10), (0, 7.7), (0, 2.3)],
                [(T + 0.9, T), (9.4 - T - 0.9, T), (9.4 - T, T + 0.9), (9.4 - T, 10 - T - 0.9),
                 (9.4 - T - 0.9, 10 - T), (T + 0.9, 10 - T), (T, 10 - T - 0.9), (T, T + 0.9)]]),
    "C": (8.6, [[(0, 2.3), (2.3, 0), (8.6, 0), (7.9, T), (T + 0.9, T), (T, T + 0.9), (T, 10 - T - 0.9),
                 (T + 0.9, 10 - T), (7.9, 10 - T), (8.6, 10), (2.3, 10), (0, 7.7)]]),
}

STONE_DARK = np.array([0.36, 0.2, 0.1])
STONE_LIGHT = np.array([0.95, 0.76, 0.5])
LIGHT = np.array([-0.55, 0.45, 0.70])  # from the upper left, fairly low (x right, y up, z out of the page)
FILL = np.array([0.6, -0.5, 0.6])  # cool, faint, from the lower right
rng = np.random.default_rng(7)


def word_from_args() -> str:
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    return (a[0] if a else "SIROCCO").upper()


def layout(word: str):
    loops, x = [], 0.0
    for ch in word:
        if ch == " ":
            x += 4.0
            continue
        w, ls = GLYPHS[ch]
        loops += [[(px + x, py) for px, py in lp] for lp in ls]
        x += w + GAP
    return loops, x - GAP


def fill(loops, w: int, h: int) -> np.ndarray:
    """Even-odd fill, 4x4 supersampled for clean edges."""
    ss = 4
    ys = (np.arange(h * ss) + 0.5) / ss
    xs = (np.arange(w * ss) + 0.5) / ss
    inside = np.zeros((h * ss, w * ss), dtype=bool)
    for lp in loops:
        pts = [((px + MARGIN) * PX, (10 + MARGIN - py) * PX) for px, py in lp]  # image rows go down
        for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]):
            if y0 == y1:
                continue
            rows = (ys >= min(y0, y1)) & (ys < max(y0, y1))
            yy = ys[rows]
            xc = x0 + (yy - y0) * (x1 - x0) / (y1 - y0)
            inside[rows] ^= xs[None, :] < xc[:, None]
    return inside.reshape(h, ss, w, ss).mean(axis=(1, 3))


def distance(mask: np.ndarray, reach: int) -> np.ndarray:
    """Distance in pixels to the outside, up to reach (iterated 8-neighbour steps: an octagonal measure)."""
    big = 1e4
    d = np.where(mask > 0.5, big, 0.0)
    steps = [(dy, dx, (2 ** 0.5 if dy and dx else 1.0)) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dy or dx]
    for _ in range(reach + 2):
        p = np.pad(d, 1, mode="constant")
        n = d.copy()
        for dy, dx, c in steps:
            n = np.minimum(n, p[1 + dy:1 + dy + d.shape[0], 1 + dx:1 + dx + d.shape[1]] + c)
        d = np.where(mask > 0.5, n, 0.0)
    return np.minimum(d, reach)


def noise(h: int, w: int, cell: float, octaves: int = 5) -> np.ndarray:
    """Smooth value noise, summed over octaves, 0..1."""
    out = np.zeros((h, w))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        c = max(cell / 2 ** o, 1.5)
        gh, gw = int(h / c) + 3, int(w / c) + 3
        g = rng.random((gh, gw))
        yy = np.arange(h) / c
        xx = np.arange(w) / c
        y0, x0 = yy.astype(int), xx.astype(int)
        fy, fx = yy - y0, xx - x0
        fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
        a = g[y0][:, x0] * (1 - fx) + g[y0][:, x0 + 1] * fx
        b = g[y0 + 1][:, x0] * (1 - fx) + g[y0 + 1][:, x0 + 1] * fx
        out += (a * (1 - fy)[:, None] + b * fy[:, None]) * amp
        tot += amp
        amp *= 0.5
    return out / tot


def blur(a: np.ndarray, r: int) -> np.ndarray:
    """Box blur three times (about a gaussian), by running sums along each axis."""
    for _ in range(3):
        for ax in (0, 1):
            p = np.pad(a, [(r + 1, r) if i == ax else (0, 0) for i in range(2)], mode="constant")
            c = np.cumsum(p, axis=ax)
            a = (c[2 * r + 1:, :] - c[:-2 * r - 1, :]) if ax == 0 else (c[:, 2 * r + 1:] - c[:, :-2 * r - 1])
            a = a / (2 * r + 1)
    return a


def save_png(path: str, rgba: np.ndarray) -> None:
    import zlib, struct
    h, w, _ = rgba.shape
    raw = (rgba.clip(0, 1) * 255 + 0.5).astype(np.uint8)
    data = b"".join(b"\x00" + raw[y].tobytes() for y in range(h))

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) \
        + chunk(b"IDAT", zlib.compress(data, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def main() -> None:
    word = word_from_args()
    loops, width = layout(word)
    w = int((width + MARGIN * 2) * PX)
    h = int((10 + MARGIN * 2) * PX)
    cov = fill(loops, w, h)
    if SLIT:
        r0 = int((10 + MARGIN - SLIT[1]) * PX)
        r1 = int((10 + MARGIN - SLIT[0]) * PX)
        cov[r0:r1] = 0.0
    # thinner strokes: pull every edge in by THIN (a distance from the drawn outline, so corners keep their cut)
    thin = THIN * PX
    bev = BEVEL * PX
    d0 = distance(cov, int(thin + bev) + 2)
    cov = np.clip(d0 - thin + 0.5, 0, 1)
    d = np.maximum(d0 - thin, 0)
    # height: two smooth chamfers meeting in a ridge down each stroke (a V-cut), no grain
    hgt = np.minimum(d, bev)
    hgt = blur(hgt, 1)  # (a hair soft, so the ridge is one clean line)
    gy, gx = np.gradient(hgt)
    n = np.dstack([-gx, gy, np.full_like(hgt, 0.9)])  # (rows go down, so y flips)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    lk = LIGHT / np.linalg.norm(LIGHT)
    lf = FILL / np.linalg.norm(FILL)
    key = np.clip(n @ lk, 0, 1)
    fil = np.clip(n @ lf, 0, 1)
    # smooth stone: pale warm at the top, a touch deeper at the foot, the faintest large-scale tone
    ys = np.arange(h)[:, None] / PX
    t = np.clip(0.75 - (ys - MARGIN) / 10.0 * 0.35 + (noise(h, w, 160.0, 2) - 0.5) * 0.12, 0, 1)
    base = STONE_DARK[None, None, :] * (1 - t[..., None]) + STONE_LIGHT[None, None, :] * t[..., None]
    shade = 0.12 + 1.0 * key[..., None] * np.array([1.0, 0.9, 0.76]) + 0.3 * fil[..., None] * np.array([0.5, 0.62, 1.0])
    rgb = base * shade
    # crisp light where a facet turns to the sun: a sharp sheen on the lit chamfers and a bright line on the ridge
    sheen = key ** 10
    rgb += sheen[..., None] * np.array([1.0, 0.85, 0.6]) * 0.45
    ridge = np.clip(1 - np.abs(d - bev) / 1.3, 0, 1) * (d >= bev - 1.5) * np.clip(key * 1.6, 0, 1)
    rgb += ridge[..., None] * np.array([1.0, 0.88, 0.66]) * 0.5
    edge = np.clip(d / 1.6, 0, 1)
    rgb *= (0.55 + 0.45 * edge)[..., None]
    a = cov
    sh = blur(np.roll(np.roll(a, 6, axis=0), 4, axis=1), 12) * 0.75
    out_a = a + sh * (1 - a)
    rgb = rgb * (a / np.maximum(out_a, 1e-4))[..., None]
    os.makedirs(os.path.dirname(OUT_PNG), exist_ok=True)
    save_png(OUT_PNG, np.dstack([rgb, out_a]))
    print("TITLE", word, w, "x", h, "->", OUT_PNG)


main()
