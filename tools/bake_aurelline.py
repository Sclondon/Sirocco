# Paints and exports Aurelline's ship (tools/build_aurelline.py) with tools/ship_bake.py: worn white plates, a gold rail that
# runs from the beak along the wing to its tip, a broad gold trailing edge over a dark slot, red works in every opening.
#   blender -b --factory-startup art/ship/houses/aurelline/v2/aurelline.blend --python tools/bake_aurelline.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_aurelline as ba
import ship_parts as sp
import ship_bake as sb
from ship_bake import col
from ship_tiles import h2, tiles, lay, groove


def table(curve, v):
    t = np.linspace(curve[0][0], curve[-1][0], 800)
    f = np.array([ba.at(curve, float(q)) for q in t])
    return np.interp(v, t, f), np.interp(v, t, np.gradient(f, t))


def role(c, *n):
    return c.on & np.isin(c.rid, [sp.ROLES.index(k) for k in n])


def place(c):
    return c.u / 100, (750 - c.s) / 100, -c.z / 100


def slot(c):
    """The dark works along the wing's back edge, under the gold."""
    x, y, z = place(c)
    te, d = table(ba.TE_, np.clip(x, 1.55, 7.05))
    return role(c, "tan") & c.is_obj("Wing") & (np.abs(c.nz) < 0.45) & ((y - te) < 0.14) & (c.ny < -0.3) & (x < 6.2)


def look(c, img):
    x, y, z = place(c)
    white = role(c, "tan", "edge_tan")
    wing = c.is_obj("Wing") & white
    le, dl = table(ba.LE_, np.clip(x, 1.55, 7.05))
    te, dt = table(ba.TE_, np.clip(x, 1.55, 7.05))
    frac = (le - y) / np.maximum(le - te, 0.1)
    a = np.where(wing, frac * 4.6, y)
    b = np.where(wing, x, np.where(np.abs(c.nz) > 0.45, x + 0.3, z + 5))
    na, nb, e = tiles(a, b, 2.1, np.where(wing, 1.18, 0.62), 7)
    v, v2 = h2(na, nb, 41), h2(na, nb, 42)
    img[white] *= (0.86 + 0.20 * v)[white][:, None]
    # brushed patches where the white has gone
    brush = np.clip((c.fbm(22, 61, 3, stretch=6.0) - 0.50) * 6, 0, 1) * np.clip((c.fbm(90, 67, 2) - 0.40) * 5, 0, 1)
    lay(img, np.where(white, brush * 0.27, 0), col(0.60, 0.545, 0.47))
    rust = np.clip((c.fbm(9, 71, 3) - 0.56) * 9, 0, 1) * np.clip(1 - e / 0.35, 0, 1)
    lay(img, np.where(white, rust * 0.30, 0), col(0.43, 0.345, 0.255))
    lay(img, np.where(white, np.clip(1.25 - e / 0.013, 0, 1) * 0.72, 0), col(0.23, 0.20, 0.175))
    groove(c, white, e, 0.020)
    lay(img, np.where(white, np.clip(1 - np.abs(e - 0.035) / 0.015, 0, 1) * c.wear * 0.5, 0), col(0.93, 0.915, 0.89))
    # soot drawn back along the flow
    run = np.clip((c.fbm(6, 91, 3, stretch=14.0) - 0.54) * 7, 0, 1) * np.clip((c.fbm(60, 95, 2) - 0.40) * 5, 0, 1)
    lay(img, np.where(white, run * 0.32, 0), col(0.47, 0.42, 0.36))
    # small red and dark marks let into a few plates
    mark = white & (v2 > 0.92) & (np.abs(np.mod(a, 1.0) - 0.5) < 0.12) & (np.abs(np.mod(b, 0.62) - 0.31) < 0.045) & (c.nz > 0.4)
    lay(img, np.where(mark, 0.85, 0), np.where((v > 0.5)[..., None], col(0.28, 0.07, 0.065), col(0.13, 0.12, 0.12)))
    # gold: the rail, the back edge, the brow over the engines
    d_le = (le - y) / np.sqrt(1 + dl ** 2)
    d_te = (y - te) / np.sqrt(1 + dt ** 2)
    w, dw = table(ba.W_, y)
    d_deck = (w - x) / np.sqrt(1 + dw ** 2)
    broad = 0.46 * np.clip((x - 2.2) / 0.8, 0.3, 1.0)
    d = np.where(wing, np.minimum(d_le - 0.21, d_te - broad), 9.0)
    ze, _ = table(ba.ZE_, y)
    rail = c.is_obj("Hull") & white & (z > ze - 0.20) & (z < ze + 0.19) & (y > 0.9)
    d = np.where(rail, np.minimum(d, d_deck - 0.20 * np.clip((7.6 - y) / 1.2, 0.25, 1)), d)
    brow = c.is_obj("Hull") & white & (y < -6.0) & (z > 0.40)
    d = np.where(brow, np.minimum(d, y + 6.93), d)
    gold = np.where((wing & (c.nz > -0.35)) | rail | brow, np.clip(0.5 - d / 0.012, 0, 1), 0)
    along = np.where(brow & (y < -6.9), x, np.where(np.abs(dl) > 1.4, y, np.hypot(x, y * 0.6)))
    n = np.floor(along / 0.72)
    j = np.abs(along / 0.72 - n - 0.5)
    g = col(0.640, 0.525, 0.285) * (0.92 + 0.16 * h2(n, n * 0, 51) + 0.35 * (c.fbm(18, 81, 3, stretch=4.0) - 0.5) + 0.14 * (c.fine - 0.5))[..., None]
    lay(g, np.clip((c.fbm(12, 85, 3) - 0.56) * 8, 0, 1) * 0.45, col(0.300, 0.235, 0.135))
    lay(g, np.clip((j - 0.484) / 0.008, 0, 1) * 0.65, col(0.17, 0.125, 0.07))
    lay(img, gold, g)
    lay(img, np.where((wing & (c.nz > -0.35)) | rail | brow, np.clip(1 - np.abs(d) / 0.016, 0, 1), 0) * 0.75, col(0.17, 0.135, 0.10))
    groove(c, gold > 0.5, (0.5 - j) * 0.72, 0.018)
    solid = role(c, "gold", "edge_gold")
    img[solid] = g[solid]
    # the slot under the back edge
    s = slot(c)
    bars = 0.5 + 0.5 * np.sign(np.sin(y * 31 + x * 13) + 0.5 * np.sign(np.sin(y * 11)))
    img[s] = (col(0.060, 0.058, 0.060) + col(0.135, 0.120, 0.105) * bars[..., None])[s]
    # red: plates and ribs in the openings
    red = role(c, "glass")
    na, nb, e = tiles(y, np.where(np.abs(c.nz) > 0.5, x, z + 4), 0.6, 0.21, 17)
    r = col(0.285, 0.070, 0.066) * (0.78 + 0.5 * h2(na, nb, 61) + 0.25 * (c.mid - 0.5))[..., None]
    lay(r, np.clip(1.3 - e / 0.014, 0, 1) * 0.8, col(0.055, 0.025, 0.025))
    lay(r, np.where(h2(na, nb, 62) > 0.72, 0.8, 0), col(0.095, 0.085, 0.085))
    img[red] = r[red]
    # the engines: a ribbed collar, warm inside
    bell = c.is_obj("Bell") & role(c, "steel")
    k = np.where(c.is_obj("BellA"), 0.34, np.where(c.is_obj("BellB"), 1.02, 1.70))
    ang = np.arctan2(z - 0.30, x - k)
    img[bell] *= col(1.0, 0.86, 0.72)
    lay(img, np.where(bell & (np.hypot(z - 0.30, x - k) > 0.235), np.clip((np.cos(ang * 14) - 0.66) * 6, 0, 1), 0) * 0.8, col(0.05, 0.04, 0.035))
    img[c.is_obj("VentGlow")] = col(0.85, 0.50, 0.24)


def glow(c):
    x, y, z = place(c)
    emi = np.zeros((*c.s.shape, 3), np.float32)
    lit = role(c, "glow")
    emi[lit & c.is_obj("Bell")] = col(1.0, 0.80, 0.50)
    k = np.where(c.is_obj("BellA"), 0.34, np.where(c.is_obj("BellB"), 1.02, 1.70))
    inner = c.is_obj("Bell") & role(c, "steel") & (np.hypot(z - 0.30, x - k) < 0.236) & (c.ny > -0.9) & (np.hypot(z - 0.30, x - k) > 0.1)
    emi[inner] = col(0.42, 0.23, 0.09)
    v = c.is_obj("VentGlow")
    rows = 0.30 + 0.70 * np.clip(1.6 - np.abs(np.sin(y * 8.5)) * 2.2, 0, 1)
    emi[v] = (col(1.0, 0.52, 0.18) * rows[..., None])[v]
    # specks in the slot, and the lamp at each wing tip
    a, b = np.floor(y / 0.09), np.floor(z / 0.05)
    emi += col(1.0, 0.62, 0.22) * np.where(slot(c) & (h2(a, b, 31) > 0.90), 0.8, 0.0)[..., None]
    lamp = c.is_obj("Wing") & role(c, "gold", "edge_gold") & (x > 6.96) & (y > -1.95) & (y < -1.62) & (z < -1.12)
    emi[lamp] = col(1.0, 0.16, 0.06)
    return emi


sb.run({"name": "aurelline", "art": ba.ART, "seams": [], "plates": [], "glow": glow, "cull": ("Hull",), "look": look, "line": 2.5,
        "sym": ("Hull", "VentGlow", "LegF"),
        "rough": 0.55, "metallic": 0.18, "base": (0.735, 0.725, 0.710), "pale": (0.86, 0.85, 0.83), "seam_col": (0.23, 0.20, 0.175), "gun": (0.17, 0.155, 0.150),
        "grime": (0.62, 0.58, 0.54), "chips": 0.2, "chip_col": (0.45, 0.38, 0.30), "dust": 0.12, "stain": 0.35, "slab": 0.03, "ao": 0.4,
        "small": {"Leg": 0.45, "Bell": 0.7, "VentGlow": 0.35, "Gun": 0.6}, "role_small": {"dark": 0.7, "glow": 0.5}, "far_drop": ("Leg", "VentGlow"), "far_cull": True})
