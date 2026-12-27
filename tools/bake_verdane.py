# Paints and exports Verdane's ship (tools/build_verdane.py) with tools/ship_bake.py: worn red plates, pale stone bands and
# kerbs, a garden under its panes, the works in the belt. Everything is placed by where it lies on the hull (y, and the angle
# round from the top). The garden is paint on the glass and on the banks of leaves: nothing is see-through.
#   blender -b --factory-startup art/ship/houses/verdane/v2/verdane.blend --python tools/bake_verdane.py
import math, os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_verdane as bv
import ship_parts as sp
import ship_bake as sb
from ship_bake import col
from ship_tiles import h2, tiles, lay, groove

YS = np.linspace(-7.6, 7.6, 1200)
TAB = {k: np.array([f(float(v)) for v in YS]) for k, f in (("A", bv.A), ("B", bv.B), ("t", bv.rim))}
ST = {}


def on_hull(c):
    if not ST:
        y, z, x = (750 - c.s) / 100, -c.z / 100, c.u / 100
        a, b, t = (np.interp(y, YS, TAB[k]) for k in ("A", "B", "t"))
        th = np.arctan2(x / a, z / b)
        band = np.zeros(y.shape, bool)
        for p, w in bv.BANDS:
            band |= np.abs(y - p) < w * 1.35
        ST.update(y=y, x=x, z=z, a=a, t=t, th=th, k=np.hypot(x / a, z / b), arc=th * (a + b) / 2, band=band)
    return ST


def role(c, *n):
    return c.on & np.isin(c.rid, [sp.ROLES.index(k) for k in n])


def leaves(c, seed=0):
    """Foliage: clumps lit from above, dark between."""
    a, b, d = c.fbm(34, 101 + seed, 2), c.fbm(11, 111 + seed, 3), c.fbm(4.2, 121 + seed, 2)
    v = np.clip((0.36 * a + 0.36 * b + 0.28 * d - 0.30) * 2.5, 0, 1)[..., None]
    lo, mid, hi = col(0.060, 0.095, 0.060), col(0.190, 0.265, 0.130), col(0.395, 0.470, 0.245)
    return np.where(v < 0.5, lo + (mid - lo) * v * 2, mid + (hi - mid) * (v * 2 - 1))


def look(c, img):
    h = on_hull(c)
    y, th, t, arc = h["y"], h["th"], h["t"], h["arc"]
    # the red plates: uneven sheets, scuffed to grey along their edges
    red = role(c, "tan", "edge_tan")
    na, nb, e = tiles(y, arc + 0.2, 1.25, 0.72, 7)
    v, v2 = h2(na, nb, 41), h2(na, nb, 42)
    img[red] *= (0.84 + 0.28 * v)[red][:, None]
    warm = (v2 - 0.5)[..., None] * col(0.05, 0.02, 0.0)
    img[red] += warm[red]
    scuff = np.clip((c.fbm(14, 61, 3) - 0.50) * 7, 0, 1) * np.clip((c.fbm(70, 67, 2) - 0.46) * 6, 0, 1)
    lay(img, np.where(red, scuff * 0.45, 0), col(0.47, 0.40, 0.38))
    drip = np.clip((c.streak - 0.56) * 5, 0, 1) * np.clip(1 - e / 0.4, 0, 1)
    lay(img, np.where(red, drip * 0.35, 0), col(0.30, 0.165, 0.150))
    lay(img, np.where(red, np.clip(1.3 - e / 0.013, 0, 1) * 0.80, 0), col(0.15, 0.075, 0.07))
    lay(img, np.where(red, np.clip(1 - np.abs(e - 0.035) / 0.014, 0, 1) * c.wear * 0.35, 0), col(0.70, 0.47, 0.42))
    groove(c, red, e, 0.020)
    # rubbed streaks down the length of it
    run = np.clip((c.fbm(7, 91, 3, stretch=12.0) - 0.55) * 7, 0, 1) * np.clip((c.fbm(60, 95, 2) - 0.42) * 5, 0, 1)
    lay(img, np.where(red, run * 0.30, 0), col(0.40, 0.235, 0.20))
    # small hatches
    hatch = red & (v2 > 0.90) & (np.abs(np.mod(y + v, 1.0) - 0.5) < 0.13) & (np.abs(np.mod(arc, 0.72) - 0.4) < 0.055)
    lay(img, np.where(hatch, 0.6, 0), col(0.20, 0.13, 0.12))
    # stone: blocks along the bands and the kerb
    stone = role(c, "gold", "edge_gold")
    along = np.where(h["band"] | (np.abs(th) > t + 0.35), arc, y)
    along = np.where(y < -6.2, np.arctan2(np.abs(h["z"]) - 0.62, h["x"] - 0.86) * 0.55, along)
    n = np.floor(along / 0.34)
    j = np.abs(along / 0.34 - n - 0.5)
    s = (col(0.690, 0.655, 0.585) * (0.90 + 0.17 * h2(n, n * 0, 51) + 0.16 * (c.mid - 0.5) + 0.12 * (c.fine - 0.5))[..., None])
    lay(s, np.clip((j - 0.465) / 0.02, 0, 1) * 0.6, col(0.27, 0.24, 0.21))
    lay(s, np.clip((c.streak - 0.52) * 4, 0, 1) * 0.30, col(0.40, 0.34, 0.28))
    groove(c, stone, (0.5 - j) * 0.34, 0.020)
    # the kerb's inner wall: dark, a truss across it
    wall = stone & (np.abs(th) < t + 0.012) & (h["k"] < 1.0) & ~h["band"] & (y > bv.G_LO) & (y < bv.G_HI)
    zig = np.abs(np.mod(y * 2.6, 1.0) - 0.5) * 2
    lev = np.clip((h["k"] - 0.90) / 0.10, 0, 1)
    truss = np.clip(1.5 - np.abs(zig - lev) / 0.12, 0, 1)
    w = np.zeros_like(s) + col(0.075, 0.075, 0.075)
    lay(w, truss * 0.8, col(0.30, 0.28, 0.25))
    s = np.where(wall[..., None], w, s)
    img[stone] = s[stone]
    # the garden: panes over green, thick and near along the banks, dim and blue further in
    pane = role(c, "dark") & c.is_obj("Hull") & (np.abs(th) < t) & (np.abs(h["k"] - bv.CORE) < 0.03) & (y > bv.G_LO) & (y < bv.G_HI) & (c.nz > 0.2)
    edge = (t - np.abs(th)) * h["a"]
    green = leaves(c)
    deep = green * 0.50 + col(0.070, 0.150, 0.150)
    g = deep.copy()
    near = np.clip((0.62 - edge + 0.8 * (c.fbm(40, 131, 3) - 0.5)) * 6, 0, 1)
    lay(g, near, green)
    sky = np.clip((c.fbm(120, 141, 2, stretch=0.6) - 0.47) * 5, 0, 1) * (1 - near)
    lay(g, sky * 0.42, col(0.40, 0.52, 0.52))
    side = np.abs(h["x"]) / np.maximum(np.sin(t) * h["a"], 0.05)
    bars = np.minimum(np.abs(np.mod(y + 0.31 + 0.10 * side ** 2, 0.62) - 0.31), np.minimum(np.abs(side), np.abs(side - 0.52)) * np.sin(t) * h["a"])
    lay(g, np.clip(1.5 - bars / 0.017, 0, 1) * 0.95, col(0.50, 0.485, 0.42))
    slot = (y < -4.75) | (y > 4.25)         # (its two ends are only a channel of pipework)
    pipes = 0.5 + 0.5 * np.sign(np.sin(y * 17) + 0.6 * np.sign(np.sin(h["x"] * 31)))
    g = np.where(slot[..., None], col(0.10, 0.10, 0.10) + col(0.13, 0.125, 0.115) * pipes[..., None], g)
    img[pane] = g[pane]
    hedge = role(c, "glass")
    img[hedge] = (green * 1.12)[hedge]
    # the works: lit specks in the belt; the engines' ribs
    lay(img, lamps(c), col(0.85, 0.95, 0.55))
    bell = c.is_obj("Bell") & role(c, "steel")
    ang = np.arctan2(np.abs(h["z"]) - 0.62, h["x"] - 0.86)
    img[bell] *= 0.62
    lay(img, np.where(bell & (y < -6.93), np.clip((np.cos(ang * 16) - 0.62) * 6, 0, 1), 0) * 0.85, col(0.035, 0.037, 0.040))
    lay(img, np.where(bell, np.clip(1 - np.abs(y + 6.93) / 0.02, 0, 1), 0) * 0.8, col(0.03, 0.03, 0.03))
    vent = c.is_obj("VentGlow")
    img[vent] = (col(0.40, 0.62, 0.30) * (0.7 + 0.6 * c.mid)[..., None])[vent]


def lamps(c):
    h = on_hull(c)
    m = role(c, "dark", "steel") & c.is_obj("Hull") & (np.abs(np.abs(h["th"]) - np.pi / 2) < 0.12)
    a, b = h["y"] / 0.085, (h["z"] + 2) / 0.05
    n, r = np.floor(a), np.floor(b)
    return np.where(m & (np.abs(a - n - 0.5) < 0.3) & (np.abs(b - r - 0.5) < 0.25) & (h2(n, r, 31) > 0.88), 1.0, 0.0)


def glow(c):
    h = on_hull(c)
    emi = np.zeros((*c.s.shape, 3), np.float32)
    lit = role(c, "glow")
    b = lit & c.is_obj("Bell")
    emi[b] = col(0.55, 1.0, 0.78)
    inner = c.is_obj("Bell") & role(c, "steel") & (np.hypot(np.abs(h["z"]) - 0.62, h["x"] - 0.86) < 0.352) & (h["y"] < -6.95)
    emi[inner] = col(0.12, 0.34, 0.24)
    v = c.is_obj("VentGlow")
    rows = 0.30 + 0.70 * np.clip(1.6 - np.abs(np.sin(h["y"] * 7.5)) * 2.2, 0, 1)
    emi[v] = (col(0.50, 1.0, 0.42) * rows[..., None])[v]
    emi += col(0.80, 1.0, 0.45) * (lamps(c) * 0.9)[..., None]
    # a little daylight kept in the garden, so it reads green on the dark side too
    pane = role(c, "glass") | (role(c, "dark") & c.is_obj("Hull") & (np.abs(h["th"]) < h["t"]) & (np.abs(h["k"] - bv.CORE) < 0.03) & (c.nz > 0.2) & (h["y"] > -4.75) & (h["y"] < 4.25))
    emi[pane] = (leaves(c) * 0.30)[pane]
    return emi


sb.run({"name": "verdane", "art": bv.ART, "seams": [], "plates": [], "glow": glow, "cull": ("Hull",), "look": look, "line": 2.5,
        "sym": ("Hull", "VentGlow", "LegF"),
        "rough": 0.7, "metallic": 0.08, "base": (0.640, 0.340, 0.262), "pale": (0.70, 0.45, 0.39), "seam_col": (0.15, 0.075, 0.07), "gun": (0.165, 0.165, 0.17),
        "glow_col": (0.30, 0.55, 0.42), "grime": (0.62, 0.56, 0.56), "chips": 0.8, "chip_col": (0.36, 0.28, 0.27), "dust": 0.12, "stain": 0.8, "slab": 0.0, "ao": 0.4,
        "small": {"Leg": 0.45, "Bell": 0.8, "VentGlow": 0.3, "Gun": 0.6}, "role_small": {"dark": 0.95, "glow": 0.4, "steel": 0.7}, "far_drop": ("Leg", "VentGlow", "Gun"), "far_cull": True})
