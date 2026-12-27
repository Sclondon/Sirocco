# Paints and exports House Solenne's ship (tools/build_solenne.py) with tools/ship_bake.py: worn white slabs in blocks, thin
# inked seams, saffron panels, gold circuits lit in the tower's slit and small lights along every petal's dark seam.
#   blender -b --factory-startup art/ship/houses/solenne/v2/solenne.blend --python tools/bake_solenne.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_solenne as bs
import ship_bake as sb
import ship_sweep as sw
import house_paint as hp
from ship_bake import col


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


# the petals' plates, (out from r0, to r1, across from q0, to q1), as the sheet cuts them: long boards beside the panel, broad ones at the
# end, one odd one a side; two petals differ, and stand turn about
PLATES = {1: [(200, 372, -99, -44), (372, 505, -99, -36), (505, 700, -99, -30), (200, 405, 44, 99), (405, 470, 36, 99), (470, 700, 26, 99), (498, 700, -30, 26), (200, 498, -44, 44), (560, 700, -99, -30)],
          2: [(200, 440, -99, -40), (440, 545, -99, -22), (545, 700, -99, 8), (200, 352, 44, 99), (352, 500, 40, 99), (500, 578, 14, 99), (578, 700, 8, 99), (498, 545, -22, 14), (200, 498, -40, 40)],
          7: [(200, 400, -99, -44), (400, 700, -99, -32), (200, 372, 44, 99), (372, 520, 36, 99), (520, 700, 20, 99), (498, 700, -32, 20), (200, 498, -44, 44)]}


def look(c, img):
    P = hp.Paint(c, img)
    lay = P.lay
    x, y, z = c.u, -c.s, -c.z
    white, saffron = c.on & np.isin(c.rid, [0, 6]), c.on & np.isin(c.rid, [10, 11])
    gilt = saffron & c.is_obj("Core")
    saffron = saffron & ~gilt
    dark = c.on & np.isin(c.rid, [1, 7])
    n, r, q = petal_place(c)
    pet = n > 0
    flat = np.abs(c.nz) > 0.5
    tone, seam, run = (np.full(c.s.shape, v) for v in (0.5, 99.0, 99.0))

    def put(m, t):
        tone[m], seam[m], run[m] = t[0][m], t[1][m], t[2][m]
    for i in (1, 2, 7):
        put(white & (n == i), hp.boxes(r, q, PLATES[i]))
        put(white & (n == i) & (c.nz < -0.5), hp.courses(r, q + 300, [200, 345, 430, 530, 700], 92, 3.0 + i))
    foot = c.is_obj("Foot")
    side_on = c.nx > np.abs(c.ny)
    across = np.where(side_on, y, x)
    tower = white & ~pet
    cuts = [-420, -372, -262, -236, -118, -42, -10, 34, 62, 118, 142, 238, 262, 340, 420]
    put(tower, hp.courses(z, across + 400 + 300 * side_on, cuts, 135, 9.0))
    run[tower] = (np.asarray(cuts + [420])[np.clip(np.searchsorted(cuts, z), 0, 14)] - z)[tower]        # (on the tower it runs down)
    flow = np.where(pet, np.where(flat, r, q + 40), z)
    side = np.where(pet, np.where(flat, q, c.z * 1.0 + r * 0.2), across)
    ink, brown, stone, light = col(0.135, 0.095, 0.065), col(0.445, 0.315, 0.20), col(0.62, 0.605, 0.575), col(1.0, 1.0, 0.985)
    P.plates(white, tone, 0.11, cool=col(0.66, 0.68, 0.69), warm=col(0.80, 0.765, 0.69))
    # dry-brushed wear: short flat strokes across the boards, in patches
    patch = hp.noise(flow / 60, side / 40, 31, 3)
    for k, (f0, s0, at, how, shade) in enumerate(((20, 4.6, 0.80, 0.42, stone), (13, 3.4, 1.02, 0.60, brown), (24, 4.2, 0.78, 0.50, light))):
        st = 0.72 * hp._hash(np.floor(side / s0 + 60).astype(np.int64), np.floor(flow / f0 + 3 * hp.rnd(np.floor(side / s0), k + 1.0)).astype(np.int64), 33 + k) + 0.28 * hp.noise(flow / 9, side / 6, 36 + k, 2)
        lay(np.where(white, hp.step(st + 1.1 * ((patch if k < 2 else 1 - patch) - 0.5), at, 9) * how, 0), shade)
    P.streaks(white, flow, side, brown, light, 90, 2.0, np.where(flat, 0.07, 0.17), 41)
    lay(np.where(white & (c.nz < -0.5), 0.20, 0), col(0.42, 0.37, 0.31))
    P.seams(white, seam, run, side, ink, light, 1.4, 0.82, 26, 0.40)
    lay(np.where(white, hp.step(np.exp(-seam / 5) + 0.9 * (hp.noise(flow / 9, side / 9, 44, 3) - 0.5), 0.80, 9) * 0.55, 0), col(0.49, 0.30, 0.155))       # (rust bitten in at the joints)
    # an orange stripe down each head block
    lay(np.where(white & pet & (r > 300) & (r < 352) & (np.abs(q) < 3.2) & (c.nz > 0.3), 1 - hp.step(hp.noise(r / 7, q / 3, 46, 3), 0.62, 12), 0), col(0.70, 0.37, 0.13))
    # saffron: two boards a row, sun-bleached in strokes, their joints scored
    yy = np.where(pet, r, z + 700)
    gt, gs, gr = hp.courses(yy, np.where(pet, q, y) + 400, [0, 90, 280, 332, 378, 432, 502, 700, 760, 792, 838, 872, 900], 41, 12.0)
    P.plates(saffron, gt, 0.13)
    lay(np.where(saffron, hp.step(hp._hash(np.floor(np.where(pet, q, y) / 3.4 + 90).astype(np.int64), np.floor(yy / 15).astype(np.int64), 49) + 0.7 * (hp.noise(yy / 40, q / 30, 50, 2) - 0.5), 0.72, 6) * 0.45, 0), col(0.86, 0.585, 0.30))
    P.streaks(saffron, yy, np.where(pet, q, y), col(0.40, 0.205, 0.075), None, 60, 2.2, 0.62, 52)
    lay(np.where(saffron, np.clip(2.0 - gs, 0, 1) * 0.8, 0), col(0.255, 0.115, 0.04))
    c.height[:] = np.where(saffron, np.minimum(c.height, -0.010 * np.clip(2.2 - gs, 0, 1)), c.height)
    # the dark works: stepped panels, each with its lit rim
    da, db = np.where(pet, r, np.hypot(x, y)), np.where(pet, q, np.degrees(np.arctan2(x, y)) * 4.6) + 500
    dt, ds, dr = hp.courses(da, db, [0, 60, 95, 118, 150, 172, 205, 232, 250, 268, 290, 308, 330, 380, 440, 520, 600], 30, 21.0)
    P.plates(dark, dt, 0.45)
    lay(np.where(dark & (dt > 0.72), 0.35, 0), col(0.36, 0.315, 0.265))
    lay(np.where(dark, np.clip(2.0 - ds, 0, 1) * 0.9, 0), col(0.022, 0.018, 0.017))
    lay(np.where(dark, np.clip(1.3 - np.abs(ds - 3.3), 0, 1) * 0.55, 0), col(0.46, 0.385, 0.30))
    P.crevices(white, ink, 0.85)
    P.crevices(saffron, col(0.20, 0.09, 0.03), 0.8)
    P.crevices(dark, col(0.012, 0.01, 0.01), 0.85)
    P.worn(white, light, col(0.50, 0.40, 0.295), 0.85, flow, side)
    P.worn(saffron, col(0.95, 0.70, 0.42), None, 0.8)
    P.worn(dark, col(0.55, 0.46, 0.36), None, 0.7)
    # gold: deep bronze, traced; bright lines run up it, step aside and run on, with a knot at each step
    g = gilt | (c.on & (c.rid == 4) & c.is_obj("Core"))
    tr = traces(x, y, z)
    lay(np.where(g, 1, 0), col(0.155, 0.082, 0.025))
    lay(np.where(g, hp.step(hp.noise(z / 14, x / 5, 71, 3), 0.55, 6) * 0.5, 0), col(0.30, 0.165, 0.05))
    lay(np.where(g, tr, 0), col(1.0, 0.735, 0.27))
    lay(np.where(gilt, np.clip(c.edge * 1.5 - 0.35, 0, 1) * 0.95, 0), col(1.0, 0.80, 0.38))
    P.crevices(gilt, col(0.05, 0.025, 0.01), 0.9)


def traces(x, y, z):
    """The circuits' lines, 0..1: upright runs that step sideways at uneven heights, rungs between, knots at the steps."""
    b = np.where(np.abs(y) > x, x, np.abs(y))
    k = np.floor(z / 21)
    f = z / 21 - k
    out = np.zeros(z.shape)
    for i in range(4):
        a0, a1 = (1.6 + 4.1 * i + 2.2 * hp.rnd(k + j, i + 1.0) for j in (0, 1))
        at = np.where(f < 0.62, a0, np.where(f > 0.80, a1, a0 + (a1 - a0) * (f - 0.62) / 0.18))
        out = np.maximum(out, np.clip(1.35 - np.abs(b - at) / 0.62, 0, 1))
        out = np.maximum(out, np.clip(2.6 - np.hypot(b - a1, (f - 0.86) * 21) * 1.1, 0, 1))
    rung = (np.abs(f - 0.34) * 21 < 0.8) & (hp.rnd(k, 5.0) > 0.4) & (b < 9)
    return np.maximum(out, rung * 0.9)


def glow(c):
    emi = np.zeros((*c.s.shape, 3), np.float32)
    x, y, z = c.u, -c.s, -c.z
    n, r, q = petal_place(c)
    lit = c.rid == 4
    gold = col(1.0, 0.62, 0.17)
    m = c.is_obj("Core")
    emi[m] = (gold * np.clip(0.14 + 0.95 * traces(x, y, z), 0, 1)[..., None] * np.where(lit, 1.0, 0.85)[..., None])[m]
    # the lit bands in the collar under the tower
    a = np.degrees(np.arctan2(x, y))
    m = c.on & (c.rid == 1) & c.is_obj("Hull") & (np.hypot(x, y) < 145) & (np.abs(c.nz) < 0.5) & (np.abs((a / 7.5) % 1 - 0.5) < 0.36) & (hp.rnd(np.floor(a / 7.5), 3.0) > 0.22)
    emi[m] = gold
    m = lit & (n > 0)
    emi[m] = (col(1.0, 0.86, 0.60) * 1.0)[None]
    # lamps in the petals' seams and on the ring
    p = n > 0
    k = np.where(p, np.where(np.abs(q) > 45, r, q + 300), np.degrees(np.arctan2(x, y)) * 4.6)
    cell = hp.rnd(np.floor(k / 13), n + 0.0, 6.0)
    m = c.on & (c.rid == 1) & (p | c.is_obj("Hull")) & (np.abs(c.nz) < 0.5) & (cell > 0.45) & (np.abs(k / 13 % 1 - 0.5) < 0.36) & (np.abs(c.z) < 5.0)
    emi[m] = np.where((cell > 0.93)[..., None], col(0.30, 0.65, 0.95), gold)[m] * 0.95
    return emi


sb.run({"name": "solenne", "uv_angle": 62, "art": bs.ART, "seams": [], "plates": [], "glow": glow, "look": look,
        "cull": ("Hull", "Core", "Tower_R", "FootF_R", "Gun") + ("Petal1_R", "Petal2_R", "Petal7_R"), "cull_with": ("Hull", "Core"), "drop": sw.drop_ends, "island_k": lambda p, n: 0.6 if n.z < -0.6 else 1.0, "sym": ("Hull", "Core", "Gun"), "rough": 0.8, "metallic": 0.0,
        "base": (0.815, 0.83, 0.835), "pale": (0.95, 0.93, 0.88), "gold": (0.74, 0.425, 0.155), "gun": (0.135, 0.125, 0.12), "grime": (0.47, 0.40, 0.33), "chips": 0.0, "slab": 0.07, "ao": 0.5, "stain": 0.2, "grain": 0.0, "edges": 0.05, "edge2": 0.0,
        "edge": 0.0, "glow_col": (0.42, 0.25, 0.07), "small": {"Core": 1.0, "Gun": 0.5}, "role_small": {"dark": 0.7}, "far_drop": ("Gun",)})
