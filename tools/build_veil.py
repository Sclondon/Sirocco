# The Veil (the user, 2026-12-23: "do the other ships now"), built from their turnaround sheet 06 the way the Drifter
# was, but smooth: one shell lofted through curves read off the sheet, so nothing drawn round is faceted. The sheet draws it
# standing, nose up; it flies lying down, the smooth face up (as before). In a fold it opens like a flower: the gold-edged
# cowl lifts off its back and the two domes swing out from a lit core.
#   blender -b --factory-startup --python tools/build_veil.py -- [--look <dir>]
# writes art/ship/fleet/bene_gesserit/v2/veil.blend; then tools/bake_veil.py paints and exports it.
# Places are (s, u, z) in the sheet's pixels: s from the nose tip, u out from the centre line, z down from the smooth face.
import math, os, sys
from mathutils import Vector
import bpy, bmesh

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
from ship_parts import P, hull, both, cut, recess, slats, join, pivot, child, lathe, loft, soft

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art", "ship", "fleet", "bene_gesserit", "v2")
sp.setup(6.5 / 1240.0, 620.0, 159.0)
SIDE, FRONT, BACK, TOP, DOWN = (1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)
# (the sheet's front, left and back views turned to lie nose left: tools/veil_views.py cuts them so)
VIEWS = {"top": ((0, 0, 1), (1, 0, 0), 1.0, (1239, 307), (620, 153.5)), "left": ((-1, 0, 0), (0, 0, 1), 1.0, (1240, 319), (620, 159)),
         "bottom": ((0, 0, -1), (-1, 0, 0), 1.0, (1240, 309), (620, 154.5))}

# curves along the ship, read off the three views
ZTOP = [(3, 191), (20, 181), (41, 173), (90, 166), (150, 159), (300, 137), (463, 96), (560, 61), (644, 27), (706, 11), (775, 1), (838, 7), (920, 33), (997, 63), (1088, 96), (1163, 124)]
UMAX = [(3, 1), (20, 5), (50, 11), (150, 20), (250, 29), (388, 50), (538, 86), (644, 122), (690, 137), (725, 146), (781, 151), (838, 146), (880, 131), (919, 113), (966, 94), (1040, 72), (1125, 51), (1163, 41)]
UCREASE = [(3, 0.6), (50, 6.5), (150, 12), (250, 17), (338, 23), (438, 36), (550, 53), (650, 69), (725, 77), (781, 81), (856, 79), (919, 82), (966, 80), (1040, 64), (1125, 46), (1163, 37)]
ZCREASE = [(3, 191), (50, 178), (150, 170), (250, 160), (350, 143), (463, 122), (550, 106), (650, 87), (731, 69), (781, 66), (856, 73), (938, 108), (994, 126), (1088, 142), (1163, 152)]
ZWIDE = [(3, 192), (50, 186), (150, 183), (388, 172), (538, 164), (644, 156), (781, 146), (860, 152), (919, 163), (994, 172), (1163, 172)]
ZEDGE = [(3, 192), (50, 191), (113, 193), (150, 194), (388, 192), (538, 197), (650, 204), (781, 210), (900, 206), (994, 199), (1088, 194), (1163, 191)]
UEDGE = [(3, 0.9), (50, 9), (150, 17), (300, 32), (450, 50), (560, 76), (650, 103), (725, 119), (781, 124), (840, 119), (900, 99), (969, 78), (1060, 58), (1163, 39)]
UKEEL = [(3, 0.3), (50, 2.5), (150, 7), (331, 18), (450, 28), (650, 42), (725, 46), (838, 46), (906, 42), (1163, 29)]
ZKEEL = [(3, 192.5), (50, 196), (181, 206), (331, 220), (450, 236), (531, 246), (644, 269), (690, 291), (725, 314), (838, 314), (874, 292), (906, 274), (1000, 244), (1163, 218)]
# columns down the shell: s at the crest, at the crease, at the edge. The two marked ones run round the cowl's gold diamond and
# the domes' gold rims
COLS = [(3, 3, 3), (20, 20, 20), (50, 50, 50), (110, 110, 110), (190, 190, 190), (290, 290, 290), (380, 380, 380), (463, 463, 463), (540, 556, 535), (596, 645, 588),
        (644, 719, 640), (700, 748, 702), (775, 783, 781), (850, 815, 853), (925, 833, 898), (997, 850, 934), (1042, 948, 992), (1100, 1062, 1080), (1163, 1163, 1163)]
FRONT_COL, AFT_COL = 10, 15
CUT = 3              # columns between two of these
NT, ND, NB = 6, 7, 4     # rows: crest to crease, crease to edge, edge to keel


def at(curve, x):
    """The curve at x, smooth and never overshooting (monotone cubic)."""
    n = len(curve)
    if x <= curve[0][0]:
        return curve[0][1]
    if x >= curve[-1][0]:
        return curve[-1][1]
    d = [(curve[i + 1][1] - curve[i][1]) / (curve[i + 1][0] - curve[i][0]) for i in range(n - 1)]
    m = [d[0]] + [0 if d[i - 1] * d[i] <= 0 else 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]) for i in range(1, n - 1)] + [d[-1]]
    i = next(k for k in range(n - 1) if x <= curve[k + 1][0])
    h = curve[i + 1][0] - curve[i][0]
    t = (x - curve[i][0]) / h
    return ((1 + 2 * t) * (1 - t) ** 2 * curve[i][1] + t * (1 - t) ** 2 * h * m[i] + t * t * (3 - 2 * t) * curve[i + 1][1] + t * t * (t - 1) * h * m[i + 1])


def place(col, row):
    """A point of the shell: col in 0..len(COLS)-1, row 0 the crest, NT the crease, NT + ND the edge, then to the keel."""
    i = min(int(col), len(COLS) - 2)
    f = col - i
    a, b = COLS[i], COLS[i + 1]
    s0, s1, s2 = (a[k] + (b[k] - a[k]) * f for k in range(3))
    if row <= NT:
        t = row / NT
        s = s0 + (s1 - s0) * max(0.0, (t - 0.2) / 0.8)      # (the cowl's ends are blunt)
        th = t * math.radians(74)
        u = at(UCREASE, s) * math.sin(th) / math.sin(math.radians(74))
        z = at(ZTOP, s) + (at(ZCREASE, s) - at(ZTOP, s)) * (1 - math.cos(th)) / (1 - math.cos(math.radians(74)))
    elif row <= NT + ND:
        t = (row - NT) / ND
        s = s1 + (s2 - s1) * math.sin(t * math.pi / 2)
        uc, zc, um, zm, ue, ze = (at(c, s) for c in (UCREASE, ZCREASE, UMAX, ZWIDE, UEDGE, ZEDGE))
        if t <= 0.6:
            q = t / 0.6 * math.pi / 2
            u, z = uc + (um - uc) * math.sin(q), zc + (zm - zc) * (1 - math.cos(q))
        else:
            q = (t - 0.6) / 0.4 * math.pi / 2
            u, z = um - (um - ue) * (1 - math.cos(q)), zm + (ze - zm) * math.sin(q)
    else:
        t = (row - NT - ND) / NB
        s = s2
        ue, ze, uk, zk = (at(c, s) for c in (UEDGE, ZEDGE, UKEEL, ZKEEL))
        if t <= 0.75:
            q = t / 0.75
            u, z = ue + (uk - ue) * q, ze + 3 * min(1, q * 4) + (zk - ze - 3) * q ** 1.7
        else:
            u, z = uk * (1 - (t - 0.75) / 0.25), zk
    return s, u, z


def grid(name, c0, c1, r0, r1, mat, keep=None, lift=0.0, sides=(1, -1), thick=0.0, inner="dark"):
    """Part of the shell as a mesh: columns c0..c1, rows r0..r1, on both sides or one; lift: pushed out (px); thick:
    given an inside that far in (px), so it can stand open."""
    bm = bmesh.new()
    n = (c1 - c0) * CUT
    vs = {}

    def v(i, r, k):
        key = (i, r, 0 if r in (0, NT + ND + NB) else k)
        if key not in vs:
            s, u, z = place(c0 + i / CUT, r)
            vs[key] = bm.verts.new(P(s, u * k, z))
        return vs[key]
    for k in sides:
        for i in range(n):
            for r in range(r0, r1):
                if keep and not keep(c0 + (i + 0.5) / CUT, r + 0.5):
                    continue
                q = [v(i, r, k), v(i + 1, r, k), v(i + 1, r + 1, k), v(i, r + 1, k)]
                q = [w for j, w in enumerate(q) if w not in q[:j]]
                if len(q) > 2:
                    bm.faces.new(q if k > 0 else q[::-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # outward: away from the middle of the ship
    if sum(f.normal.dot(f.calc_center_median() - Vector((0, f.calc_center_median().y, 0.0))) * f.calc_area() for f in bm.faces) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.normal_update()
    if lift:
        at_ = {w: w.normal.copy() for w in bm.verts}
        for w in bm.verts:
            w.co += at_[w] * lift * sp.K
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(sp.role(mat))
    ob = sp.link(bpy.data.objects.new(name, me))
    if thick:
        me.materials.append(sp.role(inner))
        m = ob.modifiers.new("s", "SOLIDIFY")
        m.thickness = thick * sp.K
        m.offset = -1
        m.material_offset = 1
        m.material_offset_rim = 0      # (the rim takes the gold painted along the edge)
        sp.apply_mod(ob, m)
    return soft(ob, 42)


def is_lid(c, r):
    return FRONT_COL < c < AFT_COL and r < NT


def is_dome(c, r):
    return FRONT_COL < c < AFT_COL and NT < r < NT + ND


def box(name, s0, s1, u0, u1, z0, z1, mat="tan"):
    return hull(name, [(s, u, z) for s in (s0, s1) for u in (u0, u1) for z in (z0, z1)], mat)


def oblong(s0, s1, u, z, half, n=6):
    """A rounded slot's outline, its ends half circles."""
    out = []
    for c, a0 in ((s1 - half, -90), (s0 + half, 90)):
        for i in range(n + 1):
            a = math.radians(a0 + 180 * i / n)
            out.append((c + half * math.cos(a), u + half * math.sin(a), z))
    return out


def body():
    last = len(COLS) - 1
    shell = grid("shell", 0, last, 0, NT + ND + NB, "tan", lambda c, r: not is_lid(c, r) and not is_dome(c, r))
    obs = [shell]
    # a frame under the lids' edges: a crack between lid and hull shows its gold, never the dark inside, and it edges the
    # openings when they lift
    obs.append(grid("frame", FRONT_COL, AFT_COL, 0, NT + ND, "tan", lambda c, r: c < FRONT_COL + 0.34 or c > AFT_COL - 0.34 or abs(r - NT) < 1 or r > NT + ND - 1, -1.8))
    # the tail's flat end and its rim
    end = [place(last, r) for r in range(NT + ND + NB + 1)]
    ring = [(s, u, z) for s, u, z in end] + [(s, -u, z) for s, u, z in end[-2:0:-1]]
    mid = (0, 172)
    obs.append(soft(loft("tailcap", [[(1161, u * 0.985, mid[1] + (z - mid[1]) * 0.985) for s, u, z in ring],
                                     [(1167, u * 0.96, mid[1] + (z - mid[1]) * 0.96) for s, u, z in ring]], "dark"), 30))
    # what the lids and domes close over
    obs.append(hull("core", both([(640, 40, 90), (680, 60, 60), (780, 62, 30), (900, 60, 60), (980, 40, 90), (640, 60, 200), (980, 60, 196), (700, 100, 196),
                                  (860, 98, 196), (700, 96, 120), (860, 94, 120)]), "dark"))
    for k in (1, -1):
        # the lift dome under each side: a rounded mound with a slotted ring
        rings = [[(s, u * k, z) for s, u, z in oblong(a, b, 77, zz, h)] for a, b, h, zz in
                 ((682, 884, 34, 206), (686, 880, 33, 224), (693, 873, 31, 244), (701, 865, 29.5, 262), (706, 860, 28, 268), (709, 857, 26, 276), (716, 850, 21, 284),
                  (722, 844, 17, 284), (725, 841, 14.5, 274))]
        obs.append(loft("lift", rings, "tan", angle=33))
        obs += [soft(o, 20) for o in slats([(728, 65 * k, 276), (728, 89 * k, 276), (838, 89 * k, 276), (838, 65 * k, 276)], DOWN, 13, -5, "steel", 0.45, 5, along=1)]
        # the ridges along the keel's channel
        for path in ([(166, 12, 206), (331, 20, 222), (450, 29, 238), (640, 43, 270), (690, 45, 293), (726, 38, 316)], [(838, 38, 316), (870, 45, 294), (906, 43, 276), (1000, 36, 247), (1150, 28, 222)]):
            rs = []
            for s, u, z in path:
                rs.append([(s, (u - 3.4) * k, z - 6), (s, (u - 2.4) * k, z + 2.6), (s, (u + 1.4) * k, z + 2.0), (s, (u + 3.4) * k, z - 6)])
            obs.append(soft(loft("ridge", rs, "steel"), 30))
    obs.append(hull("bridge", both([(722, 34, 300), (842, 34, 300), (728, 30, 317), (836, 30, 317)]), "tan"))
    obs.append(hull("bridgeplate", both([(738, 9, 316), (742, 13, 316), (822, 13, 316), (826, 9, 316), (739, 8, 318.4), (743, 12, 318.4), (821, 12, 318.4), (825, 8, 318.4)]), "steel"))
    # the spines on the keel, each with a slotted intake
    front = hull("spine", both([(333, 12, 214), (366, 11, 245), (372, 7, 247), (452, 16, 230), (560, 22, 246), (655, 26, 268), (560, 13, 278), (640, 15, 294), (681, 12, 303),
                                (697, 9, 297), (697, 20, 285)]), "tan")
    rear = hull("spine2", both([(866, 20, 286), (868, 9, 298), (882, 13, 306), (920, 15, 294), (900, 26, 272), (1010, 20, 244), (1118, 7, 243), (1118, 13, 226), (1133, 12, 220)]), "tan")
    zf = lambda s: 247 + (s - 372) * (303 - 247) / (681 - 372)
    zr = lambda s: 306 - (s - 882) * (306 - 243) / (1118 - 882)
    for ob, z, s0, s1 in ((front, zf, 596, 672), (rear, zr, 888, 966)):
        q = [(s0, -8.5, z(s0)), (s0, 8.5, z(s0)), (s1, 8.5, z(s1)), (s1, -8.5, z(s1))]
        recess(ob, q, DOWN, 9)
        obs += [ob] + slats(q, DOWN, 11, 2, "steel", 0.42, 6, along=1)
    # light guns lying in slots either side of the nose, along the crease
    return join("Hull", obs, 0.008)


def bell():
    """The one engine: a ribbed collar tapering back."""
    n = 28
    prof = [(1164, 1.0), (1168, 1.06), (1172, 1.0), (1196, 0.90), (1196, 0.72), (1180, 0.60), (1180, 0.0)]
    rings = []
    for s, k in prof:
        rings.append([(s, 35 * k * math.cos(math.tau * i / n) + 0.001, 172 + 39 * k * math.sin(math.tau * i / n)) for i in range(n)])
    rings[-1] = [(1180, 0.6 * 35 * 0.02 * math.cos(math.tau * i / n), 172 + 0.5 * math.sin(math.tau * i / n)) for i in range(n)]
    ob = loft("bell", rings, "steel", angle=35)
    floor = lathe("floor", (1181, 0, 172), BACK, [(0, 21), (1.5, 21)], 24, "glow", 30)
    ob = join("Bell", [ob, floor], 0.001)
    pivot(ob, P(1166, 0, 172))
    return ob


def fin():
    """A thick blade swept back past the tail, its keel-side edge broad and gilt."""
    ob = hull("fin", [(966, 78, 137), (992, 84, 196), (1038, 114, 205), (1036, 112, 212), (1036, 96, 210), (1220, 87, 186), (1219, 80, 189), (1237, 63, 148), (1236, 60, 152), (1036, 88, 140), (990, 60, 190),
                      (1134, 57, 142), (1134, 55, 190), (1215, 66, 146), (1215, 64, 186)])
    ob = join("Fin_R", [ob], 0.014)
    pivot(ob, P(1040, 78, 170))
    return ob


def gun():
    at_ = [(560, 60, 118), (640, 72, 106)]
    ax = P(*at_[0]) - P(*at_[1])
    obs = [lathe("barrel", at_[1], ax, [(0, 6), (22, 6), (22, 4.4), (56, 4.4), (56, 3.2), (86, 3.2), (86, 4.2), (94, 4.2)], 10, "steel", 30),
           lathe("ring", at_[1], ax, [(30, 5.6), (36, 5.6)], 10, "dark", 30)]
    ob = join("Gun_R", obs, 0.001)
    pivot(ob, P(*at_[1]))
    return ob


def leg(name, s, u, z, h):
    st = hull("strut", [(s + ds, u + du, zz) for zz, r in ((z - 8, 5.5), (z + h - 16, 4.5)) for ds in (-r, r) for du in (-r, r)], "dark")
    pi = lathe("piston", (s, u, z + h - 20), DOWN, [(0, 3), (17, 3)], 8, "steel", 30)
    ft = hull("foot", [(s + ds, u + du, zz) for zz, a, b in ((z + h - 6, 9, 6), (z + h, 17, 11)) for ds in (-a, a) for du in (-b, b)], "steel")
    ob = join(name, [st, pi, ft], 0.006)
    pivot(ob, P(s, u, z))
    ob.location = P(s, u, z - h)
    return ob


def build():
    sp.start()
    body()
    lid = join("Cowl", [grid("cowl", FRONT_COL, AFT_COL, 0, NT, "tan", None, 0.0, (1, -1), 7.0)], 0.001)
    pivot(lid, P(990, 0, 70))
    dome = join("Shell_R", [grid("dome", FRONT_COL, AFT_COL, NT, NT + ND, "tan", None, 0.0, (1,), 7.0)], 0.001)
    pivot(dome, P(790, 118, 204))
    glow = join("VentGlow", [grid("slat_g", FRONT_COL, AFT_COL, 0, NT + ND, "glow", None, -11.0)], 0.001)
    bell()
    f = fin()
    g = gun()
    for o in (dome, f, g, leg("LegB_R", 930, 40, 255, 70)):
        sp.mirror_tree(o)
    leg("LegF", 480, 0, 262, 66)
    sp.root("Veil")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    if "--look" in args:
        for o in bpy.context.scene.objects:
            if o.name.startswith("VentGlow"):
                o.hide_render = True
        sp.look(args[args.index("--look") + 1], VIEWS)
        for o in bpy.context.scene.objects:
            o.hide_render = False
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "veil.blend"))
