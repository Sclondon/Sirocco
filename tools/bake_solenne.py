# Paints and exports House Solenne's ship (tools/build_solenne.py) with tools/ship_bake.py: worn white slabs in blocks, thin
# inked seams, saffron panels, gold circuits lit in the tower's slit and small lights along every petal's dark seam.
#   blender -b --factory-startup art/ship/houses/solenne/v2/solenne.blend --python tools/bake_solenne.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_solenne as bs
import ship_bake as sb
from ship_bake import col


def rnd(*a):
    h = 0.0
    for i, v in enumerate(a):
        h = h + v * (12.9898, 78.233, 37.719, 9.151)[i]
    return np.sin(h) * 43758.5453 % 1.0


def blocks(a, b, row, wide, seed):
    """Laid blocks: rows of `row` along a, joints every `wide` along b, stepped from row to row: (block's number, cm to its edge)."""
    i = np.floor(a / row)
    o = rnd(i, seed, 5.0) * wide
    j = np.floor((b + o) / wide)
    fa, fb = a / row - i, (b + o) / wide - j
    return rnd(i, j, seed), np.minimum(np.minimum(fa, 1 - fa) * row, np.minimum(fb, 1 - fb) * wide)


def petal_place(c):
    """(which petal, out along it, across it) for the petals' texels, in centimetres."""
    n = np.zeros(c.s.shape, int)
    r, q = np.zeros(c.s.shape), np.zeros(c.s.shape)
    for i in range(1, 8):
        m = c.is_obj("Petal%d" % i)
        a = np.radians(bs.phi(i))
        n[m] = i
        r[m] = (c.u * np.sin(a) - c.s * np.cos(a))[m]
        q[m] = (c.u * np.cos(a) + c.s * np.sin(a))[m]
    return n, r, q


def look(c, img):
    def lay(f, k):
        f = np.clip(f, 0, 1)[..., None]
        img[:] = img * (1 - f) + k * f
    x, y, z = c.u, -c.s, -c.z
    white, gold = c.on & np.isin(c.rid, [0, 6]), c.on & np.isin(c.rid, [10, 11])
    dark = c.on & np.isin(c.rid, [1, 7])
    n, r, q = petal_place(c)
    pet = n > 0
    tint, seam = np.zeros(c.s.shape), np.full(c.s.shape, 99.0)

    def put(m, t):
        tint[m], seam[m] = t[0][m], np.minimum(seam, t[1])[m]
    flat = np.abs(c.nz) > 0.5
    put(pet & flat, blocks(r + 20, q + 300, 66, 88, 3.0 + n))
    put(pet & ~flat, blocks(r + 20, q + 300, 66, 500, 3.0 + n))
    foot = c.is_obj("Foot")
    tow = c.is_obj("Tower") | foot | (c.is_obj("Hull") & white)
    across = np.where(c.nx > np.abs(c.ny), y, x)
    put(tow, blocks(z + 400, across + 400 + 60 * (c.nx > np.abs(c.ny)), 74, 46, 9.0))
    # the blocks' own shades, streaks, and patches where the white has worn to grey stone and rust
    lay(np.where(white, 0.30 * (tint > 0.62) + 0.14 * (tint < 0.2), 0), col(0.555, 0.525, 0.475))
    w1, w2 = c.fbm(26, 41, 5), c.fbm(8, 43, 4)
    lay(np.where(white, np.clip((w1 * 0.6 + w2 * 0.4 - 0.535) * 9, 0, 1) * 0.42, 0), col(0.60, 0.565, 0.51))
    lay(np.where(white, np.clip((w1 * 0.6 + c.fbm(10, 47, 4) * 0.4 - 0.505) * 9, 0, 1) * 0.35, 0), col(0.93, 0.915, 0.87))
    rust = np.clip((c.fbm(17, 53, 4) - 0.56) * 8, 0, 1) * np.clip(1.25 - seam / 14, 0, 1)
    lay(np.where(white, rust * 0.55, 0), col(0.50, 0.335, 0.20))
    drip = np.clip((c.fbm(5, 57, 3) - 0.52) * 6, 0, 1) * np.clip((c.fbm(40, 59, 3) - 0.45) * 5, 0, 1)
    lay(np.where(white & ~flat, drip * 0.35, 0), col(0.40, 0.34, 0.28))
    lay(np.where(white & (c.nz < -0.5), 0.22, 0), col(0.45, 0.41, 0.36))
    ink = col(0.17, 0.135, 0.105)
    lay(np.where(white, np.clip(1.75 - seam, 0, 1) * 0.62, 0), ink)
    lay(np.where(white, np.clip(1 - np.abs(seam - 2.9) / 1.2, 0, 1) * 0.25, 0), col(0.97, 0.95, 0.90))
    # saffron: planks, sun-bleached
    gs = np.minimum(np.abs((r / 42) % 1 - 0.5) * 42, np.where(pet, np.abs(q), 99))
    gs = np.where(pet, gs, np.minimum(np.abs((z / 34) % 1 - 0.5) * 34, np.abs(y)))
    lay(np.where(gold, np.clip((w1 - 0.47) * 6, 0, 1) * 0.45, 0), col(0.80, 0.55, 0.29))
    lay(np.where(gold, np.clip((c.fbm(9, 71, 4) - 0.56) * 9, 0, 1) * 0.5, 0), col(0.43, 0.25, 0.12))
    lay(np.where(gold, np.clip(1.5 - gs, 0, 1) * 0.6, 0), col(0.30, 0.155, 0.06))
    c.height[:] = np.where(white, np.minimum(c.height, -0.011 * np.clip(2.4 - seam, 0, 1)), np.where(gold, np.minimum(c.height, -0.009 * np.clip(2.0 - gs, 0, 1)), c.height))
    # the dark works: cast blocks, little ledges
    dt, ds = blocks(np.where(pet, r, np.hypot(x, y)), np.where(pet, q, np.degrees(np.arctan2(x, y)) * 3.0) + 400, 13, 21, 21.0)
    lay(np.where(dark, 0.55 * (dt > 0.6), 0), col(0.225, 0.20, 0.18))
    lay(np.where(dark, np.clip(1.4 - ds, 0, 1) * 0.7, 0), col(0.045, 0.04, 0.04))


def glow(c):
    emi = np.zeros((*c.s.shape, 3), np.float32)
    x, y, z = c.u, -c.s, -c.z
    n, r, q = petal_place(c)
    lit = c.rid == 4
    gold = col(1.0, 0.62, 0.17)
    # circuits: a trunk line and stepped branches on dark
    m = lit & c.is_obj("Core")
    a, b = z, np.where(np.abs(y) > x, np.abs(y), x)
    row = np.floor(a / 15)
    lane = np.abs((a / 15) % 1 - 0.5) < 0.17
    col_ = (np.abs((b / 11 + rnd(row, 2.0, 1.0)) % 1 - 0.5) < 0.20)
    on = np.clip(0.18 + 0.82 * (lane | col_) * (rnd(row, np.floor(b / 11), 4.0) > 0.25), 0, 1)
    emi[m] = (gold * on[..., None])[m]
    m = lit & (n > 0)
    emi[m] = (col(1.0, 0.86, 0.60) * 1.0)[None]
    # lamps in the petals' seams and on the ring
    p = n > 0
    k = np.where(p, np.where(np.abs(q) > 45, r, q + 300), np.degrees(np.arctan2(x, y)) * 4.6)
    cell = rnd(np.floor(k / 13), n + 0.0, 6.0)
    m = c.on & (c.rid == 1) & (p | c.is_obj("Hull")) & (np.abs(c.nz) < 0.5) & (cell > 0.45) & (np.abs(k / 13 % 1 - 0.5) < 0.36) & (np.abs(c.z) < 5.0)
    emi[m] = np.where((cell > 0.93)[..., None], col(0.30, 0.65, 0.95), gold)[m] * 0.95
    return emi


sb.run({"name": "solenne", "uv_angle": 62, "art": bs.ART, "seams": [], "plates": [], "glow": glow, "look": look,
        "cull": ("Hull", "Tower_R", "FootF_R", "FootB_R", "Gun") + tuple("Petal%d_R" % i for i in range(1, 8)), "sym": ("Hull", "Core", "Gun"), "rough": 0.8, "metallic": 0.0,
        "base": (0.785, 0.785, 0.765), "pale": (0.95, 0.93, 0.88), "gold": (0.74, 0.425, 0.155), "gun": (0.135, 0.125, 0.12), "grime": (0.47, 0.40, 0.33), "chips": 0.35, "slab": 0.07, "ao": 0.5, "stain": 0.8,
        "edge": 0.55, "glow_col": (0.42, 0.25, 0.07), "small": {"Core": 0.7, "Gun": 0.5}, "role_small": {"dark": 0.7}, "far_drop": ("Gun",)})
