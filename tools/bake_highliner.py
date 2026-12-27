# Paints and exports the highliner (tools/build_highliner.py) with tools/ship_bake.py: worn gunmetal plates, tan metal rails,
# machinery in the gaps, violet light in the way through. Its pieces are painted once and set out along the tube.
#   blender -b --factory-startup art/ship/fleet/spacing_guild/v3/highliner.blend --python tools/bake_highliner.py
import math, os, sys
import bpy, bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_bake as sb
import ship_parts as sp
from bake_corith import seen_only, with_normals
import build_highliner as bh
from ship_bake import rect

SHELL = ("ShellA", "ShellB", "Bow", "Stern")


def prep(parts):
    """Drops the faces buried in the hull."""
    srcs = [o for o in parts if o.name in bh.pieces()]
    where = bh.pieces()
    vs, fs = [], []
    for part, obs in bh.assemble(srcs).items():
        for o in obs:
            if not part.startswith(("Door", "Fire")):
                b = len(vs)
                vs += [v.co.copy() for v in o.data.vertices]
                fs += [tuple(b + i for i in p.vertices) for p in o.data.polygons]
            bpy.data.objects.remove(o)
    dirs = []
    for i in range(140):
        z = 1 - (i + 0.5) / 140
        a, r = i * 2.399963, math.sqrt(1 - z * z)
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    tree = BVHTree.FromPolygons(vs, fs)
    bh.put_first(srcs)
    # of the discs in the engines' throats only the face that looks out
    for o in srcs:
        if o.name.startswith(("Bell", "Fire")):
            lit = [m.name for m in o.data.materials].index("glow")
            out = 1 if o.name.endswith("Bow") else -1
            with_normals(o, lambda bm: bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == lit and f.normal.y * out < 0.9], context="FACES"))
    for o in srcs:
        if o.name == "Wheel":           # (it turns: only its own back and its rims, a hand from the walls of the gap, are never seen)
            with_normals(o, lambda bm: bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(math.hypot(v.co.x, v.co.z) < 5.93 for v in f.verts) or (abs(f.normal.y) > 0.9 and min(math.hypot(v.co.x, v.co.z) for v in f.verts) < 5.8)], context="FACES"))
        elif o.name not in SHELL and not o.name.startswith(("Door", "Fire")):
            seen_only(o, tree, dirs)


def copies(stage, parts):
    srcs = [o for o in parts if o.name in bh.pieces()]
    if stage == "ao":
        for k, obs in enumerate(bh.assemble(srcs, True).values()):
            for i, o in enumerate(obs):
                o.name = "ao%d_%d_L" % (k, i)
        return
    rt = next(o for o in bpy.context.scene.objects if o.type == "EMPTY" and o.parent is None)
    for o in bh.fuse(bh.assemble(srcs)):
        o.parent = rt
    for o in srcs:
        bpy.data.objects.remove(o)


def planes(c):
    x, y, z = (c.pos[:, :, i] * 100 for i in range(3))
    at = {n: ms[0][1].translation.y * 100 for n, ms in bh.pieces().items()}
    c.y = y.copy()
    for n in ("ShellA", "ShellB", "RailA", "RailB", "Latch", "Wheel"):
        m = c.is_obj(n)
        c.y[m] -= at[n]                      # (0 to 600 along its own length)
    c.r = np.hypot(x, z)
    c.arc = np.arctan2(z, x) * 628
    c.a = np.abs(c.arc)
    c.x, c.t = x, z                         # a rail's own frame: out, across
    c.no = (c.nor[:, :, 0] * x + c.nor[:, :, 2] * z) / np.maximum(c.r, 1)      # how far it faces out from the axis
    return {"ya": (c.y, c.arc), "ra": (c.r, c.arc), "yt": (c.y, c.t), "xt": (c.x, c.t)}


def build_seams():
    o = lambda n: (lambda c: c.is_obj(n) & (c.no > 0.5) & (c.rid == 0))
    inn = lambda n: (lambda c: c.is_obj(n) & (c.no < -0.5) & (c.rid == 1))
    lining = [[(0, a), (600, a)] for a in (62, 185, 308, 431)] + [[(y, 0), (y, 493)] for y in (70, 170, 430, 530)]
    S = [(o("ShellA"), "ya", [[(0, 170), (92, 170), (112, 190), (130, 190)], [(0, 402), (130, 402)], [(60, 300), (60, 402)], [(186, 150), (250, 150), (276, 176), (456, 176)], [(186, 330), (456, 330)], [(330, 176), (330, 330)], [(390, 330), (390, 493)],
                               [(250, 86), (250, 150)], rect(350, 436, 196, 300), [(466, 140), (520, 140), (540, 160), (600, 160)], [(466, 352), (600, 352)], [(540, 352), (540, 493)], [(500, 230), (600, 230)]]),
         (o("ShellB"), "ya", [[(0, 160), (162, 160)], [(0, 352), (162, 352)], [(84, 160), (84, 352)], rect(20, 66, 190, 300), [(120, 352), (120, 493)], [(438, 170), (600, 170)], [(438, 402), (520, 402), (540, 382), (600, 382)], [(520, 170), (520, 402)], rect(452, 505, 210, 330)]),
         (o("Bow"), "ya", [[(2700, 160), (2824, 160)], [(2700, 382), (2824, 382)], [(2760, 160), (2760, 382)], [(3085, 0), (3085, 180), (3110, 205), (3110, 330), (3085, 355), (3085, 493)], [(2885, 200), (3085, 200)], [(3110, 262), (3320, 262)], [(3320, 0), (3320, 493)],
                            [(2885, 350), (3085, 350)], rect(3150, 3290, 130, 230), rect(3150, 3290, 300, 400), [(3475, 110), (3475, 493)], [(3400, 200), (3475, 200)], [(3400, 420), (3475, 420)]]),
         (o("Stern"), "ya", [[(-y0, a0), (-y1, a1)] for (y0, a0), (y1, a1) in (((2700, 160), (2844, 160)), ((2700, 382), (2844, 382)), ((2770, 160), (2770, 382)), ((2915, 190), (3260, 190)), ((3080, 190), (3080, 493)), ((2915, 372), (3260, 372)), ((3180, 86), (3180, 190)),
                                                                                   ((3370, 0), (3370, 493)), ((3370, 246), (3460, 246)))]),
         (inn("ShellA"), "ya", lining), (inn("ShellB"), "ya", lining),
         (inn("Bow"), "ya", [[(2700, a), (3340, a)] for a in (62, 185, 308, 431)] + [[(y, 0), (y, 493)] for y in (2790, 2880, 3120, 3200)] + [[(3370, a), (3545, a)] for a in (105, 190, 246, 302, 387)] + [[(3450, 105), (3450, 493)]]),
         (inn("Stern"), "ya", [[(-2700, a), (-3340, a)] for a in (62, 185, 308, 431)] + [[(-y, 0), (-y, 493)] for y in (2790, 2880, 3120, 3200)] + [[(-3370, a), (-3505, a)] for a in (105, 190, 246, 302, 387)]),
         (lambda c: c.is_obj("Bow", "Stern") & (np.abs(c.nor[:, :, 1]) > 0.8) & (c.r > 455) & (c.rid != 10), "ra", [[(450, a), (600, a)] for a in range(40, 493, 61)] + [[(525, 0), (525, 493)]]),
         (lambda c: c.is_obj("RailA") & (c.nx > 0.6) & (c.rid == 0), "yt", [[(100, -80), (100, 80)], [(372, -80), (372, 80)], [(100, -52), (372, -52)], [(100, 52), (372, 52)]]),
         (lambda c: c.is_obj("BowRail") & (c.nx > 0.6) & (c.rid == 0), "yt", [[(3085, -90), (3085, 90)], [(2985, -90), (2985, 90)], [(3085, -56), (3400, -56)], [(3085, 56), (3400, 56)]]),
         (lambda c: c.is_obj("RailB", "SternRail", "BowRail") & (c.rid == 10), "yt", [[(y, -100), (y, 100)] for y in (150, 450, 3050, 3300, -3050, -3300)]),
         (lambda c: c.is_obj("Door") & (c.ny > 0.8), "xt", [[(x, -300), (x, 300)] for x in (240, 290)] + [[(195, 0), (335, 0)]]),
         ]
    return S


def look(c, img):
    h1 = lambda a, b: np.modf(np.abs(np.sin(np.floor(a) * 12.9898 + np.floor(b) * 78.233 + 3.1) * 43758.5453))[0]
    # the gaps are full of machinery: blocks of uneven size and shade, ribbed
    gap = c.is_obj(*SHELL) & np.isin(c.rid, [1, 2]) & (c.r > 455) & (c.no > -0.3)
    q = h1(c.arc / 17.0, c.y / 29.0)
    v = (0.55 + 0.9 * q) * (1 + 0.16 * np.sign(np.sin(c.arc * 0.95)) * (q > 0.4))
    v = np.where(((c.arc / 17.0) % 1.0 < 0.1) | ((c.y / 29.0) % 1.0 < 0.08), 0.3, v)
    img[gap] = (img * v[..., None])[gap]
    # the lining: every plate its own tone, a paler wainscot low on both sides of each rib
    lin = c.is_obj(*SHELL) & (c.no < -0.5) & (c.rid == 1)
    t = 0.82 + 0.36 * h1((c.arc + 61) / 123.0, np.where(c.y < 70, 0, np.where(c.y < 170, 1, np.where(c.y < 430, 2, np.where(c.y < 530, 3, 4)))) + 7)
    img[lin] = (img * t[..., None])[lin]
    # rust worked out of the seams of the hull, run round it by the air of worlds it never lands on: thin, orange-brown
    hull = np.isin(c.rid, [0, 6]) & (c.no > 0.3)
    n = np.clip((c.vnoise(c.y / 46.0, c.arc / 9.0, c.obj * 3.0) - 0.62) * 4, 0, 1) * np.clip((c.vnoise(c.y / 150.0, c.arc / 120.0, c.obj * 5.0 + 9) - 0.42) * 4, 0, 1)
    k = (n * 0.42 * hull)[..., None]
    img[:] = img * (1 - k) + c.col(0.27, 0.215, 0.18) * k
    m, lit = floor(c)
    img[m & (np.abs(c.y - 300) < 64)] = c.col(0.20, 0.205, 0.225)
    img[lit] = c.col(0.52, 0.42, 0.80)
    # the ring of light
    img[ring(c)] = c.col(0.66, 0.52, 0.98)
    # windows, for the size of it: small lit slots in the hooded recesses
    img[win(c)] = c.col(0.95, 0.80, 0.55)


def ring(c):
    m = c.is_obj("ShellA", "ShellB") & (c.r < 372) & (np.abs(c.y - 300) < 15)
    return m | (c.is_obj("Bow", "Stern") & (c.r < 374) & (np.abs(np.abs(c.y) - 2995) < 15))


def floor(c):
    """The wide gap's floor, painted as the wheel over it: what is seen of the wheel from afar, where it is not drawn."""
    m = c.is_obj("ShellB") & (c.no > 0.5) & (c.rid == 2)
    return m, m & (np.abs(c.y - 300) < 20) & (np.abs((c.arc / 164.4) % 1.0 - 0.5) > 0.23)


def win(c):
    h1 = lambda a, b: np.modf(np.abs(np.sin(np.floor(a) * 12.9898 + np.floor(b) * 78.233 + 1.7) * 43758.5453))[0]
    cell = ((c.y / 13.0) % 1.0 > 0.35) & ((c.t / 9.0) % 1.0 > 0.45)
    m = c.is_obj("RailA", "BowRail") & np.isin(c.rid, [2]) & (c.nx > 0.6) & cell & (h1(c.y / 13.0, c.t / 9.0) > 0.45)
    # and a sparse line of them along the plates
    row = c.is_obj("ShellA", "ShellB") & (c.no > 0.8) & (c.rid == 0) & ((np.abs(c.arc - 262) < 3.2) | (np.abs(c.arc - 118) < 3.2)) & ((c.y / 9.0) % 1.0 > 0.5) & (h1(c.y / 9.0, c.arc / 60.0) > 0.52)
    return m | row


def glow(c):
    emi = np.zeros(c.on.shape + (3,), np.float32)
    # (a faint even light of its own, cool: far from a star the warm fill of the scene turned the metal to rust)
    still = ~c.is_obj("Bell", "Wheel")          # (their light goes up and down)
    emi[still & np.isin(c.rid, [0, 6, 5, 8, 10])] = c.col(0.115, 0.125, 0.155)
    emi[still & np.isin(c.rid, [1, 2])] = c.col(0.06, 0.065, 0.09)
    # the light of the rings on the lining either side of them
    lin = c.is_obj(*SHELL) & (c.no < 0.2) & (c.r < 420)
    near = np.where(c.is_obj("ShellA", "ShellB"), np.abs(c.y - 300), np.abs(np.abs(c.y) - 2995))
    f = np.clip(1 - near / 230.0, 0, 1) ** 2 * 0.16
    emi = np.where(lin[..., None], np.maximum(c.col(0.50, 0.38, 1.0) * f[..., None], emi), emi)
    emi[ring(c)] = c.col(0.64, 0.48, 1.0)
    emi[win(c)] = c.col(1.0, 0.80, 0.50)
    emi[floor(c)[1]] = c.col(0.52, 0.42, 0.74)
    emi[(c.rid == 4)] = c.col(0.70, 0.56, 1.0)
    emi[(c.rid == 4) & c.is_obj("Bell")] = c.col(0.36, 0.28, 0.56)      # (cold engines; the Fire discs over them burn)
    return emi


if __name__ == "__main__":
    sb.run(dict(name="highliner", art=bh.ART, seams=build_seams(), plates=[], glow=glow, look=look, cull=(), prep=prep, planes=planes, copies=copies, far=False,
                stain=0.8, base=(0.252, 0.270, 0.318), gun=(0.118, 0.123, 0.142), grime=(0.62, 0.60, 0.60), pale=(0.37, 0.39, 0.44), seam_col=(0.070, 0.070, 0.082), chips=0.6, chip_col=(0.40, 0.37, 0.34), dust=0.06,
                edge=0.7, edge2=0.45, slab=0.0, gold=(0.375, 0.355, 0.350), steel=1.7, line=2.2, glow_col=(0.52, 0.42, 0.80), rough=0.72, metallic=0.2,
                small={"Wheel": 0.8, "Door": 0.7, "Bell": 0.8, "Lug": 0.7, "SternRail": 0.8}, role_small={"black": 0.4}, ao=0.9))
    d = os.environ.get("LOOK")
    if d:
        bpy.ops.wm.open_mainfile(filepath=os.path.join(bh.ART, "highliner_painted.blend"))
        bh.look(d, True)
