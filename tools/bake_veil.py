# Paints and exports the Veil (tools/build_veil.py) with tools/ship_bake.py: smooth dark metal, clean, with bronze-gold
# inlay round its panels. Its seams and gold are lines on the shell itself (place along the ship, row round it), measured in
# space, so they meet across the curves; vents, slots and the gold on the fins are painted on after.
#   blender -b --factory-startup art/ship/fleet/bene_gesserit/v2/veil.blend --python tools/bake_veil.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_veil as bv
import ship_parts as sp
import ship_bake as sb
from ship_bake import col, segdist

NT, ND, NB = bv.NT, bv.ND, bv.NB
F, A = bv.FRONT_COL, bv.AFT_COL
E = NT + ND


def section(s, row):
    """The shell's place at s, row (no skew of the columns)."""
    keep = bv.COLS[:]
    bv.COLS[:] = [(3, 3, 3), (1163, 1163, 1163)]
    try:
        return bv.place((s - 3) / 1160, row)
    finally:
        bv.COLS[:] = keep


def path(pts, n=8):
    """A line on the shell through (s, row) places."""
    out = []
    for (s0, r0), (s1, r1) in zip(pts, pts[1:]):
        out += [section(s0 + (s1 - s0) * i / n, r0 + (r1 - r0) * i / n) for i in range(n)]
    return out + [section(*pts[-1])]


def across(c, r0, r1, n=14):
    return [bv.place(c, r0 + (r1 - r0) * i / n) for i in range(n + 1)]


def along(r, c0, c1, n=30):
    return [bv.place(c0 + (c1 - c0) * i / n, r) for i in range(n + 1)]


GOLD = [across(F, 0, NT), across(A, 0, NT), across(F, NT, E), across(A, NT, E), along(NT, F, A),
        path([(850, NT), (940, NT), (1040, NT)]), path([(116, 0), (118, 1.5), (126, 3), (142, 4.5), (168, 5.6)]),
        path([(299, 0), (303, 1.5), (315, 3), (337, 4.6), (368, 5.7)]), path([(113, E + NB), (115, E + 1.5), (130, E)], 4),
        path([(130, E), (400, E), (650, E), (800, E), (950, E), (1160, E)], 14)]
SEAM = [across((F + A) / 2 + 0.02, NT, E), path([(338, NT), (500, NT), (706, NT)], 14),
        path([(388, NT + 1.6), (388, E)]), path([(150, NT + 1.4), (388, NT + 1.6), (560, NT + 1.9), (668, NT + 2.4)], 12), path([(522, E), (540, NT + 4.6), (556, NT + 1.9)]),
        path([(540, NT + 4.6), (648, NT + 4.6)]), along(E - 1.3, F, A), path([(934, E), (965, NT + 3), (975, NT)]),
        path([(460, 0), (462, 1.6), (494, 2.6), (520, 4), (546, NT)]), path([(728, NT), (748, 4.3), (822, 4.3), (846, NT)]),
        path([(822, 4.3), (850, 3.2), (881, 2), (975, 1.2)]), path([(1090, NT + 1), (1090, E)]), path([(1120, 0), (1120, NT)]),
        path([(470, E), (480, E + 3)]), path([(1090, E), (1090, E + 3)]), path([(700, E), (704, E + 2)]), path([(866, E), (862, E + 2)]),
        path([(500, E + 1.2), (595, E + 1.2), (612, E + 0.2)])]


def near(c, lines, reach=14):
    """Distance (px) in space to the nearest of these lines, for the shell's texels."""
    m = c.on & c.is_obj("Hull", "Cowl", "Shell") & (c.rid == 0)
    s, u, z = c.s[m], c.u[m], c.z[m]
    d = np.full(s.shape, 1e9, np.float32)
    for l in lines:
        lo = min(p[0] for p in l) - reach
        hi = max(p[0] for p in l) + reach
        k = np.nonzero((s > lo) & (s < hi))[0]
        if not len(k):
            continue
        a, b, e = s[k], u[k], z[k]
        best = d[k]
        for p, q in zip(l, l[1:]):
            v = [q[i] - p[i] for i in range(3)]
            n = v[0] ** 2 + v[1] ** 2 + v[2] ** 2
            if n < 1e-6:
                continue
            t = np.clip(((a - p[0]) * v[0] + (b - p[1]) * v[1] + (e - p[2]) * v[2]) / n, 0, 1)
            best = np.minimum(best, np.sqrt((a - p[0] - t * v[0]) ** 2 + (b - p[1] - t * v[1]) ** 2 + (e - p[2] - t * v[2]) ** 2))
        d[k] = best
    out = np.full(c.s.shape, 1e9, np.float32)
    out[m] = d
    return out


def inside(a, b, quad):
    """How far inside a convex outline (px, negative outside)."""
    area = sum(quad[i][0] * quad[(i + 1) % len(quad)][1] - quad[(i + 1) % len(quad)][0] * quad[i][1] for i in range(len(quad)))
    d = np.full(a.shape, 1e9, np.float32)
    for i in range(len(quad)):
        (x0, y0), (x1, y1) = quad[i], quad[(i + 1) % len(quad)]
        d = np.minimum(d, ((b - y0) * (x1 - x0) - (a - x0) * (y1 - y0)) / np.hypot(x1 - x0, y1 - y0) * (1 if area > 0 else -1))
    return d


def look(c, img):
    def lay(f, k):
        f = f[..., None]
        img[:] = img * (1 - f) + k * f
    shell = c.is_obj("Hull", "Cowl", "Shell") & (c.rid == 0)
    body = c.is_obj("Hull") & (c.rid == 0)
    dark = col(0.040, 0.043, 0.052)
    lay(np.clip(2.6 - near(c, SEAM), 0, 1) * 0.85, dark)
    gold = col(0.50, 0.405, 0.275) * (1 + 0.3 * (c.mid - 0.5) + 0.2 * (c.fine - 0.5))[..., None]
    d = near(c, GOLD)
    lay(np.clip((6.6 - d) / 1.2, 0, 1) * 0.85, dark)
    lay(np.clip((4.4 - d) / 1.2, 0, 1), gold)
    ribs = 0.5 + 0.5 * np.sign(np.sin(c.s * 0.9))

    def vent(f, side):
        """A sunk louvre: f how far inside its outline."""
        m = side & c.on
        rim = np.where(m, np.clip(1 - np.abs(f + 2.0) / 1.8, 0, 1), 0)
        lay(rim * 0.5, col(0.36, 0.38, 0.42))
        lay(np.where(m, np.clip(f + 0.8, 0, 1), 0), (col(0.035, 0.036, 0.042) + col(0.13, 0.135, 0.155) * (ribs * np.clip(f - 1.5, 0, 1))[..., None]))
    # the long vents either side of the tail; the gun slots along the crease; the two little slots on the crest
    vent(8.0 - segdist(c.s, c.u, [(992, 58), (1096, 41)]), shell & (c.nz > 0.2))
    vent(6.5 - segdist(c.s, c.z, [(556, 111), (640, 94)]), body & (c.nx > 0.2) & (c.nz > -0.2) & (c.u > 45))
    for a, b in ((609, 631), (944, 972)):
        lay(np.where(shell & (c.nz > 0.3), np.clip(3.4 - segdist(c.s, c.u, [(a, 0), (b, 0)]), 0, 1), 0), dark)
    # under it: the louvres either side of the lift domes, the long channel toward the nose
    low = body & (c.nz < -0.2) & (c.u < 95)
    vent(inside(c.s, c.u, [(600, 53), (603, 67), (676, 86), (684, 82), (684, 54)]), low & (c.z < 262))
    vent(inside(c.s, c.u, [(880, 84), (888, 86), (966, 64), (968, 53), (884, 54)]), low & (c.z < 262))
    vent(inside(c.s, c.u, [(166, -9), (166, 6), (335, 12), (335, -12)]), low & (c.s < 336))
    # gold: a ring round each lift dome, the fins' broad keel-side edges
    ring = body & (np.hypot(np.maximum(np.abs(c.s - 783) - 60, 0), c.u - 77) < 36) & (c.nz < 0.2)
    lay(np.where(ring, np.clip(2.6 - np.abs(c.z - 264), 0, 1), 0), gold)
    fin = c.is_obj("Fin")
    lip = np.interp(c.s, [960, 988, 1038, 1219, 1240], [190, 197, 209, 186, 150])
    lay(np.where(fin & (c.nx > 0.45), np.clip((c.z - lip + 24) / 2, 0, 1), 0), gold)
    lay(np.where(fin & (c.nx <= 0.45), np.clip((c.s - 1212 - (190 - c.z) * 0.2) / 2, 0, 1), 0), gold)
    lay(np.where(fin & (c.nz >= -0.35), np.clip(2.4 - segdist(c.s, c.z, [(1012, 188), (1040, 158), (1196, 158), (1212, 172)]), 0, 1), 0) * 0.8, dark)
    # the engine's ribs
    a = np.arctan2(c.z - 172, c.u)
    lay(np.where(c.is_obj("Bell") & (c.rid == 5) & (c.s > 1174) & (np.hypot(c.u, c.z - 172) > 25), np.clip((np.cos(a * 18) - 0.7) * 5, 0, 1), 0) * 0.8, dark)


def glow(c):
    emi = np.zeros((*c.s.shape, 3), np.float32)
    lit = c.rid == 4
    b = c.is_obj("Bell") & lit
    hot = np.clip(1.3 - np.hypot(c.u, c.z - 172) / 20, 0.15, 1)[..., None]
    emi[b] = (col(0.40, 0.66, 1.0) * hot * np.array([0.5, 0.75, 1]) ** (1 - hot))[b]
    v = c.is_obj("VentGlow")
    veins = 0.45 + 0.55 * np.clip(1.4 - np.abs(np.sin(c.s * 0.075)) * 2.2, 0, 1)       # bands of light round the core
    emi[v] = (col(0.34, 0.58, 1.0) * veins[..., None])[v]
    return emi


# (dark and cool, for the game's warm light: painted the sheet's own grey it came out brown, as the Regent did)
sb.run({"name": "veil", "art": bv.ART, "seams": [], "plates": [], "glow": glow, "cull": ("Hull",), "look": look, "line": 2.0,
        "rough": 0.46, "metallic": 0.35, "base": (0.160, 0.194, 0.252), "pale": (0.38, 0.42, 0.48), "seam_col": (0.040, 0.043, 0.052), "gun": (0.115, 0.125, 0.150), "grime": (0.62, 0.64, 0.70),
        "chips": 0.0, "dust": 0.0, "stain": 0.6, "slab": 0.03, "ao": 0.25,
        "small": {"Leg": 0.5, "VentGlow": 0.35, "Bell": 0.9, "Gun": 0.7}, "glow_col": (0.10, 0.14, 0.24), "far_drop": ("Leg", "VentGlow", "Gun")})
