# Paints and exports Aurelline's ship (tools/build_aurelline.py) with tools/ship_bake.py: clean worn ivory plates, a gold rail that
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
    # clean ivory, each plate a shade of its own, a soft darkening into its joints; worn only at the edges
    iv = np.zeros((*x.shape, 3), np.float32)
    iv[:] = col(0.870, 0.860, 0.850)
    lay(iv, np.where(v2 < 0.22, 0.55, np.where(v2 > 0.86, 0.35, 0.0)), col(0.780, 0.775, 0.790))
    iv *= (0.93 + 0.11 * v + 0.05 * (c.big - 0.5) + 0.03 * (c.fine - 0.5))[..., None]
    lay(iv, np.clip(1 - e / 0.16, 0, 1) ** 2 * 0.22, col(0.52, 0.47, 0.43))
    lay(iv, np.where(np.abs(c.nz) > 0.3, np.clip((-c.nz - 0.2) * 1.5, 0, 1), 0) * 0.25, col(0.55, 0.52, 0.52))
    # soot drawn back from a joint here and there along the flow
    run = np.clip((c.fbm(5, 91, 3, stretch=16.0) - 0.58) * 8, 0, 1) * np.clip((c.fbm(60, 95, 2) - 0.46) * 6, 0, 1)
    lay(iv, run * 0.22, col(0.50, 0.44, 0.39))
    chip = np.clip((c.fbm(6, 71, 3) - 0.60) * 12, 0, 1) * np.clip(1 - e / 0.10, 0, 1)
    lay(iv, chip * 0.55, col(0.46, 0.38, 0.30))
    lay(iv, np.clip(1 - np.abs(e - 0.044) / 0.016, 0, 1) * 0.60, col(0.99, 0.98, 0.96))
    lay(iv, np.clip(1.5 - e / 0.015, 0, 1) * 0.80, col(0.160, 0.135, 0.125))
    img[white] = iv[white]
    groove(c, white, e, 0.030, 0.006)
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
    # metal, painted as it catches the light: dark in its joints and along its inner edge, a bright band down the middle of
    # its curve, brushed along its length, rubbed bright where it turns over
    def metal(depth, wide):
        q = np.clip(depth / wide, 0, 1)              # 0 at its inner edge, 1 at the outer
        shine = np.exp(-((q - 0.60) / 0.17) ** 2) * (0.75 + 0.5 * h2(n, n * 0, 53))
        g = col(0.560, 0.385, 0.125) * np.ones((*x.shape, 1), np.float32)
        lay(g, np.clip(1 - q / 0.35, 0, 1) * 0.60, col(0.270, 0.165, 0.055))
        lay(g, np.clip(shine, 0, 1) * 0.85, col(0.985, 0.835, 0.470))
        lay(g, np.clip((q - 0.84) / 0.06, 0, 1) * np.clip(1 - (q - 0.90) / 0.06, 0, 1) * 0.45, col(0.330, 0.210, 0.070))
        lay(g, np.clip((q - 0.945) / 0.03, 0, 1) * 0.90, col(1.000, 0.920, 0.660))
        g *= (0.90 + 0.18 * h2(n, n * 0, 51) + 0.26 * (c.fbm(4, 81, 3, stretch=14.0) - 0.5))[..., None]
        lay(g, np.clip((c.fbm(12, 85, 3) - 0.62) * 9, 0, 1) * 0.40, col(0.255, 0.165, 0.080))
        lay(g, np.clip(1 - np.abs((0.5 - j) * 0.72 - 0.036) / 0.014, 0, 1) * 0.55, col(1.000, 0.905, 0.640))
        lay(g, np.clip(1.5 - (0.5 - j) * 0.72 / 0.016, 0, 1) * 0.90, col(0.120, 0.075, 0.035))
        return g
    on_ = (wing & (c.nz > -0.35)) | rail | brow
    wide = np.where(brow & (y < -6.9), 0.37, np.where(wing & (d_te - broad < d_le - 0.21), broad, 0.21))
    g = metal(-d, wide)
    lay(img, gold, g)
    lay(img, np.where(on_, np.clip(1.3 - np.abs(d) / 0.018, 0, 1), 0) * 0.9, col(0.115, 0.080, 0.050))
    groove(c, on_, np.abs(d), 0.026, 0.018)
    groove(c, gold > 0.5, (0.5 - j) * 0.72, 0.022, 0.012)
    solid = role(c, "gold", "edge_gold")
    flap = c.is_obj("Flap")
    q = metal(np.where(flap, 0.52 - (y - te), 0.30), np.where(flap, 0.52, 0.45))
    img[solid] = q[solid]
    edge = role(c, "edge_gold")
    img[edge] = np.broadcast_to(col(0.97, 0.86, 0.56), img.shape)[edge]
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
    # (a breath of cool light of its own, or the game's warm lamp browns the ivory on its dark side)
    emi[role(c, "tan", "edge_tan") & ~slot(c)] = col(0.055, 0.068, 0.110)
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
        "rough": 0.42, "metallic": 0.18, "base": (0.735, 0.725, 0.710), "pale": (0.86, 0.85, 0.83), "seam_col": (0.23, 0.20, 0.175), "gun": (0.17, 0.155, 0.150),
        "grime": (0.62, 0.58, 0.54), "chips": 0.2, "chip_col": (0.45, 0.38, 0.30), "dust": 0.12, "stain": 0.35, "slab": 0.03, "ao": 0.4,
        "small": {"Leg": 0.45, "Bell": 0.7, "VentGlow": 0.35, "Gun": 0.6}, "role_small": {"dark": 0.7, "glow": 0.5}, "far_drop": ("Leg", "VentGlow"), "far_cull": True})
