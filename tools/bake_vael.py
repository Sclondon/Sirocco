# Paints and exports House Vael's ship (tools/build_vael.py) with tools/ship_bake.py: pale matte ceramic, weathered in broad
# brushed patches, fine dark seams laid on the shells in space (so they meet across the curves), and in the gaps a near
# black core of small machinery with teal lights where the sheet has them.
#   blender -b --factory-startup art/ship/houses/vael/v2/vael.blend --python tools/bake_vael.py
import os, sys
import bmesh, bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_vael as bv
import ship_bake as sb
from ship_bake import col, segdist

SHELLS = ("Nose", "Chin", "Case", "TailUp", "TailLo")


def path(up, pts, n=10):
    """A line on the shell through (s, share from the waist to the crest or keel) places: (above or below, places)."""
    return up, [(s0 + (s1 - s0) * i / n, a0 + (a1 - a0) * i / n) for (s0, a0), (s1, a1) in zip(pts, pts[1:]) for i in range(n)] + [pts[-1]]


def off(up, *pts):
    """The same through places u out from the centre line."""
    return path(up, [(s, bv.out_at(s, u, up)) for s, u in pts])


def heights(up, *pts):
    """The same through (s, h) places, h as the shell stands."""
    return path(up, [(s, bv.share(s, h - (bv.OPEN if up else -bv.OPEN), up)) for s, h in pts])


def beside(edge, up, d, s0, s1, n=12):
    """A line d inside a shell's edge along the gap."""
    ss = [s0 + (s1 - s0) * i / n for i in range(n + 1)]
    return path(up, [(s, bv.share(s, bv.at(edge, s) + (d if up else -d), up)) for s in ss], 3)


SEAMS = [
    # nose: the ring at the slot's end, the arc from the wing cases round to the gap, the long line along the shoulder
    path(True, [(152, 0), (150, 0.4), (150, 0.8), (156, 0.95)]), off(True, (390, 96), (322, 95), (232, 99), (150, 102), (112, 104), (96, 104), (88, 103)),
    beside(bv.EDGE_UP, True, 14, 300, 214), path(True, [(214, 0.13), (206, 0.02)]), off(True, (300, 95), (306, 60), (312, 15)), off(True, (404, 132), (396, 110), (390, 96)),
    # wing cases: the long line and two ribs
    off(True, (730, 111), (640, 108), (577, 102), (500, 103), (462, 100), (410, 97)), path(True, [(545, 0.2), (538, 0.5), (552, 0.75), (560, 0.93)]),
    path(True, [(655, 0.22), (650, 0.5), (668, 0.78), (676, 0.93)]), path(True, [(760, 0.24), (752, 0.5), (736, 0.62)]), beside(bv.EDGE_UP, True, 10, 700, 460),
    # the tail's cap
    path(True, [(1052, 0.2), (1040, 0.6), (1034, 1)]), path(True, [(1225, 0.15), (1218, 0.6), (1214, 1)]), beside(bv.EDGE_UP, True, 9, 890, 1040),
    # chin: the ring, the plate behind it, the line low along it
    heights(False, (146, -49), (150, -73), (154, -101), (162, -123)), heights(False, (154, -101), (74, -69), (29, -48)), path(False, [(162, 0.75), (190, 1)]), beside(bv.EDGE_LOW, False, 13, 392, 262),
    path(False, [(262, 0.15), (256, 0.02)]), path(False, [(162, 0.75), (250, 0.80), (350, 0.84)]),
    # the belly and the tail's foot: ribs down from the gap, long lines along the flank
    heights(False, (691, 5), (685, -21), (668, -63), (652, -99), (630, -137), (600, -186)), heights(False, (704, 6), (698, -21), (681, -63), (665, -99), (643, -137), (613, -186)),
    heights(False, (555, -2), (550, -52), (540, -80)), heights(False, (790, 0), (776, -60), (756, -120), (740, -178)),
    heights(False, (446, -76), (561, -79), (696, -57), (890, -46)), heights(False, (690, -58), (636, -70), (524, -122), (470, -160)),
    path(False, [(1012, 0), (1002, 0.4), (1000, 1)]), path(False, [(1130, 0), (1120, 0.4), (1112, 1)]), path(False, [(1165, 0), (1155, 0.4), (1146, 1)]),
    path(False, [(912, 0.5), (1120, 0.5), (1330, 0.5)])]
NOTCH = [path(True, [(405, 0.30), (404, 0.42)]), path(True, [(410, 0.30), (424, 0.24)]), path(True, [(148, 0.52), (149, 0.6)])]

GRID = np.linspace(0, 1400, 701)
T = {k: np.array([bv.at(getattr(bv, k), s) for s in GRID]) for k in ("TOP", "KEEL", "WIDE", "WAIST")}
RND = np.random.default_rng(11).random((256, 256)).astype(np.float32)


def cells(a, b, wa, wb, seed=0):
    """A random value for each brick of a running bond, wa by wb cm."""
    j = np.floor(b / wb).astype(int)
    i = np.floor(a / wa + 0.37 * (j % 3) + 0.5 * RND[(j * 7 + seed) % 256, 3]).astype(int)
    return RND[(i * 13 + seed * 31) % 256, (j * 17 + seed * 5) % 256]


def near(c, m, lines, reach=8):
    """Distance (cm) along the shell from these lines: by place along the ship and share of the way round it, so the
    facets' own depth does not matter."""
    out = np.full(c.s.shape, 1e9, np.float32)
    for up in (True, False):
        k0 = np.nonzero(m & (c.high == up))
        s, a, g = c.s[k0], c.share[k0], c.girth[k0]
        d = np.full(s.shape, 1e9, np.float32)
        for side, l in lines:
            if side != up:
                continue
            k = np.nonzero((s > min(p[0] for p in l) - reach) & (s < max(p[0] for p in l) + reach))[0]
            sk, bk, gk = s[k], a[k] * g[k], g[k]
            best = d[k]
            for (s0, a0), (s1, a1) in zip(l, l[1:]):
                b0, b1 = a0 * gk, a1 * gk
                v = (s1 - s0) ** 2 + (b1 - b0) ** 2 + 1e-6
                t = np.clip(((sk - s0) * (s1 - s0) + (bk - b0) * (b1 - b0)) / v, 0, 1)
                best = np.minimum(best, np.hypot(sk - s0 - t * (s1 - s0), bk - b0 - t * (b1 - b0)))
            d[k] = best
        out[k0] = d
    return out


def depth(c):
    """How far (cm, about) a texel lies under the body's skin: the shells' rims and insides."""
    h = -c.z
    w, z0 = np.interp(c.s, GRID, T["WIDE"]), np.interp(c.s, GRID, T["WAIST"])
    hi = h > z0
    dz = np.where(hi, h - bv.OPEN - z0, z0 - h - bv.OPEN).clip(0)
    ht = np.where(hi, np.interp(c.s, GRID, T["TOP"]) - z0, z0 - np.interp(c.s, GRID, T["KEEL"])).clip(1)
    k = np.clip((c.s - 500) / 500, 0, 1)
    n = 2.12 + np.where(hi, 0.25, 0.35) * k
    r = ((c.u / np.maximum(w, 1)) ** n + (dz / ht) ** n) ** (1 / n)
    c.high, c.share = hi, np.arctan2((dz / ht) ** (n / 2), (c.u / np.maximum(w, 1)) ** (n / 2)) * 2 / np.pi
    c.girth = 1.25 * np.hypot(w, ht) * 0.9
    return (1 - r) * np.minimum(np.maximum(w, 1), ht)


def core_mask(c):
    return c.is_obj("Hull", "Tail") & ~c.is_obj("TailUp", "TailLo") & np.isin(c.rid, [1, 5, 7, 8])


def look(c, img):
    def lay(f, k):
        f = np.clip(f, 0, 1)[..., None]
        img[:] = img * (1 - f) + k * f
    shell = (c.is_obj(*SHELLS) | c.is_obj("Hull")) & (c.rid == 0)
    c.deep = depth(c)
    ang = np.arctan2(-c.z, c.u) * 100
    face = shell & (c.deep < 3.6)
    # every plate its own tone, and streaks drawn out along the hull
    row = np.where(c.high, np.where(c.share > 0.52, 2, np.where(c.share < 0.12, 1, 0)), 3 + (c.share > 0.52)).astype(int)
    brk = [[88, 150, 306, 405, 545, 655, 755, 880, 1052, 1225], [214, 405, 700, 880, 1052, 1225], [150, 405, 555, 668, 745, 880, 1040, 1218], [150, 262, 400, 535, 648, 756, 905, 1010, 1125, 1160], [190, 400, 560, 700, 770, 905, 1002, 1115, 1150]]
    pid = np.zeros(c.s.shape, int)
    for i, b in enumerate(brk):
        pid = np.where(row == i, np.digitize(c.s, b) + 16 * i, pid)
    tone = RND[pid % 256, 77]
    img[face] = (img * (0.90 + 0.17 * tone)[..., None] * (1 + (RND[pid % 256, 91] - 0.5)[..., None] * np.array([0.045, 0.0, -0.06], np.float32)))[face]
    st = c.fbm(7, 133, 4, 14.0)
    lay(np.where(face, np.clip((st - 0.52) * 5, 0, 1) * 0.30, 0), col(0.47, 0.415, 0.345))
    lay(np.where(face, np.clip((0.44 - st) * 5, 0, 1) * 0.22, 0), col(0.78, 0.755, 0.70))
    # broad brushed patches, square cornered as the sheet's: cooler grey and warm sand let into the pale ceramic
    blot = c.fbm(70, 91, 3)
    a = cells(c.s, ang, 64, 13, 1) * 0.6 + cells(c.s, ang, 25, 7, 2) * 0.4
    lay(np.where(face, np.clip((a + 1.3 * blot - 1.38) * 5, 0, 1) * 0.17, 0), col(0.545, 0.475, 0.385) * (0.95 + 0.1 * c.fine)[..., None])
    b = cells(ang, c.s, 44, 17, 5) * 0.65 + cells(ang, c.s, 18, 6, 6) * 0.35
    lay(np.where(face, np.clip((b + 1.3 * c.fbm(95, 47, 3) - 1.36) * 5, 0, 1) * 0.14, 0), col(0.50, 0.505, 0.50))
    lay(np.where(face, np.clip((c.fbm(9, 63, 4) - 0.60) * 9, 0, 1) * np.clip((c.fbm(90, 15, 2) - 0.52) * 7, 0, 1) * 0.5, 0), col(0.43, 0.35, 0.265))
    # seams, with a worn pale lip beside each
    d = near(c, face, SEAMS)
    lay(np.where(face, np.clip(1 - np.abs(d - 2.5) / 1.1, 0, 1) * (0.25 + 0.45 * c.wear), 0), col(0.80, 0.765, 0.69))
    lay(np.clip(1.9 - d / 0.8, 0, 1) * 0.92, col(0.20, 0.175, 0.15))
    c.height[:] = np.minimum(c.height, -0.012 * np.clip(1.4 - d / 0.8, 0, 1))
    lay(np.clip(2.6 - near(c, face, NOTCH) / 1.5, 0, 1) * 0.95, col(0.06, 0.07, 0.07))
    # the undersides are dustier
    low = face & (-c.z < np.interp(c.s, GRID, T["WAIST"]))
    img[low] *= np.array([0.93, 0.90, 0.85], np.float32)
    # the thick rims: pale at the lip, dark down in the gap
    rim = shell & ~face
    img[rim] = img[rim] * (1.06 - 0.055 * np.clip(c.deep[rim] - 3.6, 0, 9))[:, None]
    img[shell | c.is_obj("Foot")] *= np.array([0.88, 1.04, 1.27], np.float32)      # (cooler than the sheet: the game's warm light turns it sand)
    # the core's machinery
    m = c.is_obj(*SHELLS, "Hull") & (c.rid == 2)      # the shells' insides: ribbed
    img[m] = (col(0.13, 0.145, 0.145) * np.where(np.mod(c.s, 24) < 5, 1.5, 1.0)[..., None])[m]
    m = core_mask(c)
    h = -c.z
    k = 0.55 + 0.9 * cells(c.s, h, 26, 7.5, 7) * cells(c.s, h, 9, 3.2, 8) + 0.5 * (cells(c.s, h, 60, 1.6, 9) > 0.8)
    base = col(0.135, 0.180, 0.195) * k[..., None]
    base = base * np.where((np.mod(c.s, 31) < 1.4) | (np.mod(h + 100, 11) < 0.9), 0.45, 1.0)[..., None]
    img[m] = base[m]
    g = lights(c, m)
    lay(g.max(2) * 1.1, np.clip(g * 1.15, 0, 1))


# where the sheet's lights glow in the gap: (s, h, half length, half height, strength)
SPOTS = [(60, -34, 30, 8, 0.7), (205, -44, 40, 9, 1.0), (312, -50, 46, 9, 1.0), (432, -4, 40, 34, 1.0), (374, -116, 26, 34, 1.0), (404, -72, 24, 26, 0.7), (514, 24, 44, 22, 1.0), (640, 30, 52, 16, 0.85),
         (790, 30, 56, 16, 1.0), (1010, 24, 52, 14, 0.95), (1200, 18, 44, 11, 0.7)]
BACK = [(190, 1.0), (330, 1.0), (500, 1.0), (650, 1.0)]      # (and along the slot on its back)


def lights(c, m):
    if hasattr(c, "lit"):
        return c.lit
    h = -c.z
    soft = np.zeros(c.s.shape, np.float32)
    for s, z, a, b, k in SPOTS:
        soft = np.maximum(soft, k * np.exp(-((c.s - s) / a) ** 2 - ((h - z) / b) ** 2))
    slot = (c.u < 24) & (h > 60) & (c.s < 735)
    for s, k in BACK:
        soft = np.where(slot, np.maximum(soft, k * np.exp(-((c.s - s) / 62) ** 2 - (c.u / 15) ** 2)), soft)
    v = np.where(slot, c.u, h)
    dash = (cells(c.s, v, 13, 3.1, 21) > 0.80) & (np.mod(v + 100, 3.1) < 2.3) & (np.mod(c.s, 13) < 11)
    small = (cells(c.s, v, 5, 4.4, 22) > 0.955) & (np.mod(v + 100, 4.4) < 2.4)
    grain = 0.55 + 0.45 * cells(c.s, v, 21, 5.5, 23)
    # a line of light down the middle of every gap, broken here and there: round the side, down the S to the keel, along
    # the slot on its back and round the front of the tail, so the gap reads from the chase camera
    at = lambda e: np.interp(c.s, [p[0] for p in e], [p[1] for p in e])
    low = np.where(c.s < 385, at(bv.EDGE_LOW), at(bv.EDGE_REAR))
    middle = np.where(c.s < 400, -np.interp(c.s, [0, 60, 150, 330, 400], [24, 32, 38, 46, 30]), (at(bv.EDGE_UP) + np.maximum(low, -60)) / 2 + 2)
    d = np.abs(h - middle)
    sweep = [(440, -20), (428, -52), (414, -84), (396, -118), (368, -160)]      # (on the core, which stands deeper and shorter than the shells)
    d = np.minimum(d, segdist(c.s, h, sweep) * 0.42)
    d = np.where(slot, c.u * 0.42, d)
    cross = np.interp(c.share, [p[0] for p in bv.CROSS], [p[1] for p in bv.CROSS]) + 8
    over = (h > 44) & (c.s > 700)
    d = np.where(over, np.abs(c.s - cross) * 0.40, d)
    above = slot | over      # (what the chase camera sees: plain and bright)
    tube = np.clip(1.5 - d / 3.4, 0, 1) * np.where(cells(c.s + h, h * 0, 37, 1e6, 29) > 0.24, 1, 0.2)
    halo = np.exp(-(d / 11) ** 2) * 0.30
    f = np.clip(soft * soft * 0.75 * grain + soft * dash * 0.95 + small * 0.55 * (c.s > 45) + np.where(above, tube + halo, tube * grain * 0.85 + halo * grain), 0, 1)
    c.lit = np.where(m, f, 0)[..., None] * col(0.24, 0.92, 0.86)
    return c.lit


def glow(c):
    emi = lights(c, core_mask(c)).copy()
    b = c.is_obj("Bell") & (c.rid == 4)
    r = np.hypot(c.u / 1.32, (-c.z - 6) / 0.72) / 23
    emi[b] = (col(0.45, 1.0, 0.95) * np.clip(1.25 - r, 0.2, 1)[..., None])[b]
    return emi


def lean_far(name):
    """The one-mesh version never opens: it goes without the shells' insides and every face hidden inside the hull."""
    ob = bpy.context.view_layer.objects.active
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    lay = bm.faces.layers.float.get("inside")
    if lay:
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[lay] > 0.5], context="FACES")
    bm.to_mesh(ob.data)
    print("FAR culled", sb.cull(ob), "TRIS far", sum(len(p.vertices) - 2 for p in ob.data.polygons))
    bpy.ops.export_scene.gltf(filepath=os.path.join(sb.SHIPS, name + "_far.glb"), use_selection=True, export_materials="NONE", export_format="GLB", export_apply=False, export_normals=True, export_yup=True, export_animations=False)


if __name__ == "__main__":
    sb.run({"name": "vael", "art": bv.ART, "seams": [], "plates": [], "glow": glow, "cull": ("Hull",), "look": look, "sym": ("Hull", "Nose", "Chin", "Tail", "TailUp", "TailLo", "Bell", "Foot_F"),
            "rough": 0.72, "metallic": 0.0, "base": (0.665, 0.635, 0.580), "pale": (0.80, 0.77, 0.70), "gun": (0.17, 0.185, 0.19), "grime": (0.60, 0.55, 0.50), "chips": 0.35, "dust": 0.1,
            "stain": 0.15, "slab": 0.03, "ao": 0.35, "small": {"Foot": 0.45, "Bell": 0.8, "Gun": 0.7}, "role_small": {"dark": 0.8, "steel": 0.6, "black": 0.3}, "glow_col": (0.25, 0.55, 0.52), "far_drop": ("Foot", "Gun")})
    lean_far("vael")
