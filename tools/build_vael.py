# House Vael's ship (the user, 2026-12-26: "Just do all of them"), built from its approved sheet
# art/concept/houses/v2/01_vael.png the way the Veil was: smooth thick ceramic shells over a dark core with teal lights in
# the gaps. The sheet is one painting, not a turnaround: the camera it was painted from was fitted once (kept in
# art/ship/houses/vael/v2/sheet_camera.txt) and `--look <dir>` renders the model from there. A fold opens the shells like a
# beetle's wing cases round the lit core; the tail is the rudder and swings like a fish's.
#   blender -b --factory-startup --python tools/build_vael.py -- [--look <dir>]
# writes art/ship/houses/vael/v2/vael.blend; then tools/bake_vael.py paints and exports it.
# Places are (s, u, h) in centimetres: s from the nose, u out from the centre line, h up from the middle (P takes -h).
import math, os, sys
from mathutils import Matrix, Vector
import bpy, bmesh

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
from ship_parts import hull, join, pivot, lathe, loft, soft, child

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art", "ship", "houses", "vael", "v2")
sp.setup(0.01, 700.0, 0.0)
OPEN = 6.0          # the upper shells stand this far up and the lower ones this far down: the gap right round the nose
THICK = 12.0
CORE = 0.87         # how far out the lit core stands in the gap: near the shells, so it shows from above and behind


def P(s, u, h):
    return sp.P(s, u, -h)


# the whole body as one smooth stone: crest, keel, half width, waist
TOP = [(0, -24), (8, 6), (25, 27), (60, 49), (120, 74), (200, 95), (300, 109), (420, 118), (540, 121), (660, 120), (800, 114), (950, 103), (1100, 89), (1250, 72), (1340, 59), (1385, 47), (1400, 38)]
KEEL = [(0, -24), (8, -40), (25, -55), (60, -76), (120, -103), (200, -134), (300, -162), (390, -177), (480, -183), (560, -182), (640, -179), (720, -174), (800, -164), (860, -147), (910, -123), (960, -103), (1050, -89), (1150, -77), (1250, -64), (1340, -48), (1400, -32)]
WIDE = [(0, 0), (8, 34), (25, 60), (60, 88), (120, 117), (200, 141), (300, 156), (400, 162), (480, 163), (600, 159), (720, 150), (850, 138), (1000, 121), (1150, 102), (1280, 84), (1350, 71), (1400, 58)]
WAIST = [(0, -24), (60, -30), (150, -36), (290, -42), (370, -38), (480, -18), (600, 4), (720, 12), (1000, 14), (1400, 8)]
# the shells' edges along the gap round the ship's side, and the S that runs from it down to the keel
EDGE_UP = [(0, -24), (60, -30), (150, -35), (300, -39), (350, -29), (398, -7), (457, 19), (534, 34), (630, 41), (730, 46), (855, 43), (1058, 36), (1176, 30), (1303, 22), (1400, 13)]
EDGE_LOW = [(0, -24), (60, -33), (150, -42), (330, -56), (440, -57)]
EDGE_REAR = [(350, -167), (372, -160), (388, -150), (403, -134), (424, -112), (446, -78), (470, -45), (504, -14), (550, 6), (619, 17), (724, 22), (900, 16), (1058, 11), (1239, 8), (1400, 2)]
CHIN_AFT = [(0, 385), (0.12, 374), (0.25, 363), (0.45, 353), (0.6, 347), (0.8, 338), (1, 324)]          # (share of the way from the gap to the keel, s)
SEAM = [(0, 408), (0.4, 402), (0.8, 408), (1, 422)]                # nose and wing cases: share from the gap to the crest
CROSS = [(0, 877), (0.12, 872), (0.3, 864), (0.42, 846), (0.58, 797), (0.75, 762), (1, 728)]
SLOT = [(127, 0), (128.5, 6.5), (132, 11), (138, 14.5), (150, 17), (660, 17), (695, 21), (728, 28), (1400, 28)]
TAIL_LOW, GAP = 897.0, 20.0


def at(curve, x):
    """The curve at x, smooth and never overshooting (monotone cubic; as build_veil)."""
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


def power(s, up):
    """How boxy the section is: 2 an ellipse; the tail's flanks stand straighter."""
    k = min(1, max(0, (s - 500) / 500))
    return 2.12 + (0.25 if up else 0.35) * k


def skin(s, a, up):
    """The body's surface at s: a 0 at the waist, 1 at the crest (up) or keel."""
    n = power(s, up)
    w, z0 = at(WIDE, s), at(WAIST, s)
    z1 = at(TOP, s) if up else at(KEEL, s)
    t = a * math.pi / 2
    c, q = max(0.0, math.cos(t)), math.sin(t)
    if a >= 0.99999:
        c = 0.0
    return s, w * c ** (2 / n), z0 + (z1 - z0) * q ** (2 / n)


def share(s, h, up):
    """The a of the surface at height h."""
    z0 = at(WAIST, s)
    z1 = at(TOP, s) if up else at(KEEL, s)
    v = 0.0 if abs(z1 - z0) < 1e-6 else min(1, max(0, (h - z0) / (z1 - z0)))
    return math.asin(min(1.0, v ** (power(s, up) / 2))) * 2 / math.pi


def out_at(s, u, up):
    """The a of the surface u px off the centre line, near the crest."""
    w = at(WIDE, s)
    if u <= 0 or w < 1e-6:
        return 1.0
    return math.acos(min(1.0, (min(u, w) / w) ** (power(s, up) / 2))) * 2 / math.pi


def spaced(n, e0, e1, gain=1.0):
    """Places from 0 to 1, the first and last steps e0 and e1 wide (a rounded lip; 0: none)."""
    ins = [(i / n) ** gain for i in range(n + 1)]
    out = [e0 + (1 - e0 - e1) * t for t in ins]
    return ([0.0] if e0 else []) + out + ([1.0] if e1 else [])


def plate(name, where, na, nb, up, lips=(1, 1, 1, 1), sides=(1, -1), gain=1.0, thick=THICK, mat="tan", inner="black", drop=2.6, lip=3.2):
    """A thick shell cut out of the body: where(a, b) -> (s, share) for a, b 0..1 (a along the ship, b from the gap to the
    crest or keel). lips: which of the sides a0, a1, b0, b1 end in a rounded lip. A point on the centre line belongs to
    both sides."""
    mid = where(0.5, 0.5)[0]
    span_a = max(60.0, abs(where(1, 0.5)[0] - where(0, 0.5)[0]))
    span_b = 1.3 * max(at(WIDE, mid), 60)
    aa = na if isinstance(na, list) else spaced(na, lips[0] * lip / span_a, lips[1] * lip / span_a, gain)
    bb = spaced(nb, lips[2] * lip / span_b, lips[3] * lip / span_b)
    dz = OPEN if up else -OPEN
    bm = bmesh.new()
    for k in sides:
        vs = []
        for i, a in enumerate(aa):
            row = []
            for j, b in enumerate(bb):
                s, sh = where(a, b)
                q = Vector(skin(s, sh, up))
                edge = (lips[0] and i == 0) or (lips[1] and i == len(aa) - 1) or (lips[2] and j == 0) or (lips[3] and j == len(bb) - 1 and q.y > 0.5)
                if edge:
                    z1 = at(TOP, s) if up else at(KEEL, s)
                    n = Vector((0, q.y / max(at(WIDE, s), 1) ** 2, (q.z - at(WAIST, s)) / max(abs(z1 - at(WAIST, s)), 1) ** 2))
                    n = n.normalized() if n.length > 0 else Vector((0, 0, 1 if up else -1))
                    q = q - n * drop
                    q.y = max(q.y, 0.0)
                row.append(bm.verts.new(P(q.x, q.y * k, q.z + dz)))
            vs.append(row)
        for i in range(len(aa) - 1):
            for j in range(len(bb) - 1):
                bm.faces.new((vs[i][j], vs[i + 1][j], vs[i + 1][j + 1], vs[i][j + 1]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0015)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if sum(f.normal.z * f.calc_area() for f in bm.faces) * (1 if up else -1) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(sp.role(mat))
    me.materials.append(sp.role(inner))
    ob = sp.link(bpy.data.objects.new(name, me))
    m = ob.modifiers.new("s", "SOLIDIFY")
    m.thickness = thick * sp.K
    m.offset = -1
    m.material_offset = 1
    m.material_offset_rim = 0
    sp.apply_mod(ob, m)
    a = ob.data.attributes.new("inside", "FLOAT", "FACE")      # (the bake leaves the shells' insides off the one-mesh version)
    a.data.foreach_set("value", [float(p.material_index == 1) for p in ob.data.polygons])
    # the insides show only in a fold, dark: big plain faces do
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    lay = bm.faces.layers.float["inside"]
    deep = [v for v in bm.verts if all(f[lay] > 0.5 for f in v.link_faces)]
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(13), verts=deep, edges=[e for e in bm.edges if all(f[lay] > 0.5 for f in e.link_faces)], delimit=set())
    if all(len(e.link_faces) == 2 for e in bm.edges):      # (where a shell runs to a point this can tear it: kept as it was)
        bm.to_mesh(ob.data)
    else:
        print("PLAIN insides kept fine:", name)
    bm.free()
    return soft(ob, 46)


# ---- where each shell lies

def mix(a, b, t):
    return a + (b - a) * t


def nose_at(a, b):
    s = mix(0.0, at(SEAM, b), a)
    return s, mix(share(s, at(EDGE_UP, s), True), out_at(s, at(SLOT, s), True), b)


def case_at(a, b):
    s = mix(at(SEAM, b) + 2.0, at(CROSS, b), a)
    return s, mix(share(s, at(EDGE_UP, s), True), out_at(s, at(SLOT, s), True), b)


def tail_up_at(a, b):
    s = mix(at(CROSS, b) + GAP * (1 + 2.2 * b ** 5), 1400, a)
    return s, mix(share(s, at(EDGE_UP, s), True), 1.0, b)


def chin_at(a, b):
    s = mix(0.0, at(CHIN_AFT, b), a)
    return s, mix(share(s, at(EDGE_LOW, s), False), 1.0, b)


def rear_at(a, b):
    s = mix(EDGE_REAR[0][0], TAIL_LOW, a)
    return s, mix(share(s, at(EDGE_REAR, s), False), 1.0, b)


def tail_low_at(a, b):
    s = mix(TAIL_LOW + GAP * 0.8, 1400 - 75 * b ** 1.5, a)
    return s, mix(share(s, at(EDGE_REAR, s), False), 1.0, b)


# ---- the core

def core_ring(s, k, n=6, off=0.0):
    """The whole section at s drawn in to share k, as a closed ring."""
    z0 = at(WAIST, s)
    half = [skin(s, 1 - i / n, True) for i in range(n)] + [skin(s, i / n, False) for i in range(n + 1)]
    ring = [(p[0] + off, p[1] * k, z0 + (p[2] - z0) * k) for p in half]
    ring += [(p[0], -p[1], p[2]) for p in ring[-2:0:-1]]
    return [P(*p) for p in ring]


def rail(name, s0, s1, a, up, k, r, n=14, mat="steel"):
    """A pipe along the core in the gap."""
    rings = []
    for i in range(n + 1):
        s = mix(s0, s1, i / n)
        q = Vector(skin(s, a, up))
        z0 = at(WAIST, s)
        c = P(q.x, q.y * k, z0 + (q.z - z0) * k)
        rings.append([c + Vector((math.cos(math.tau * j / 4) * r, 0, math.sin(math.tau * j / 4) * r)) * sp.K for j in range(4)])
    return loft(name, rings, mat, angle=70)


def box_on(s, h, w, hh, k, d, mat="dark"):
    """A block standing on the core's side at height h: w long, hh high, d out."""
    up = h >= at(WAIST, s)
    a = share(s, h, up)
    pts = []
    for ds in (-w / 2, w / 2):
        q = skin(s + ds, a, up)
        for dz in (-hh / 2, hh / 2):
            pts += [P(s + ds, q[1] * k - 8, h + dz), P(s + ds * 0.9, q[1] * k + d, h + dz * 0.85)]
    return plain(hull("block", pts, mat))


def core(name, s0, s1, k, n):
    rings = [core_ring(mix(s0, s1, i / n), k) for i in range(n + 1)]
    return loft(name, [core_ring(s0, k * 0.72, off=-9)] + rings + [core_ring(s1, k * 0.72, off=9)], "dark", angle=50)


def plain(o):
    o["plain"] = 1      # (too small for bevels)
    return o


def flip(obs):
    for o in obs:
        o.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
        o.data.flip_normals()
    return obs


def body_bits():
    out = [rail("rail", 70, 420, 0.0, True, CORE + 0.022, 2.2, 7), rail("rail2", 150, 400, 0.16, False, CORE + 0.022, 1.6, 5),
           rail("rail3", 460, 840, 0.14, True, CORE + 0.022, 2.6, 6), rail("rail4", 540, 840, 0.0, False, CORE + 0.022, 2.0, 5)]
    for s, h, w, hh, d in ((150, -39, 34, 8, 5), (250, -44, 26, 9, 5), (330, -46, 34, 9, 6), (404, -28, 28, 14, 6), (452, -2, 24, 20, 6), (492, 14, 12, 34, 6),
                           (560, 26, 44, 14, 8), (640, 34, 30, 12, 9), (650, 20, 60, 8, 6), (720, 34, 14, 26, 9), (800, 30, 50, 9, 8), (425, -60, 26, 14, 7), (398, -96, 22, 12, 7), (384, -132, 20, 10, 6)):
        out.append(box_on(s, h, w, hh, CORE, d, "steel" if w > 40 else "dark"))
    return out


def tail_bits():
    out = [rail("rail5", 900, 1330, 0.06, True, 0.83, 2.4, 3), rail("rail6", 910, 1330, 0.12, False, 0.83, 2.0, 3)]
    for s, h, w, hh, d in ((930, 28, 40, 12, 8), (1020, 24, 20, 24, 8), (1130, 20, 54, 9, 7), (1240, 16, 18, 20, 7)):
        out.append(box_on(s, h, w, hh, 0.80, d, "steel" if w > 40 else "dark"))
    return out


def body():
    obs = [core("core", 28, 850, CORE, 13), plate("rear", rear_at, [(s - 350) / 547 for s in (350, 358, 368, 380, 392, 404, 416, 428, 441, 455, 471, 490, 514, 545, 590, 650, 720, 790, 845, 878, 893.8, 897)], 6, False, (0, 1, 1, 0))] + body_bits() + flip(body_bits())
    # in the slot along its back
    for s, w in ((190, 40), (262, 50), (345, 28), (430, 60), (545, 70), (640, 40)):
        z = at(WAIST, s) + (at(TOP, s) - at(WAIST, s)) * 0.90
        obs.append(plain(hull("block", [P(s + a * w / 2, u, z + b) for a in (-1, 1) for u, b in ((-9, -8), (9, -8), (-7, 9), (7, 9))], "steel" if w > 50 else "dark")))
    # the lit strip along the floor of that slot
    rows = []
    for i in range(12):
        s = mix(146, 726, i / 11)
        z = at(WAIST, s) + (at(TOP, s) - at(WAIST, s)) * 0.93
        rows.append([P(s, -16, z - 14), P(s, 16, z - 14), P(s, 13, z), P(s, -13, z)])
    obs.append(loft("strip", rows, "dark", angle=30))
    return join("Hull", obs, 0.008)


def tail():
    c = join("Tail", [core("tcore", 780, 1345, 0.80, 8)] + tail_bits() + flip(tail_bits()), 0.008)
    pivot(c, P(830, 0, 10))
    up = join("TailUp", [plate("tup", tail_up_at, [0, 0.008, 0.16, 0.33, 0.5, 0.65, 0.78, 0.87, 0.93, 0.965, 0.988, 1], 7, True, (1, 1, 1, 0))], 0.001)
    pivot(up, P(800, 0, 90))
    lo = join("TailLo", [plate("tlo", tail_low_at, [0, 0.008, 0.2, 0.4, 0.58, 0.74, 0.86, 0.94, 0.985, 1], 6, False, (1, 1, 1, 0))], 0.001)
    pivot(lo, P(905, 0, -78))
    n = 16
    ring = lambda s, r: [P(s, r * 1.32 * math.cos(math.tau * i / n), 6 + r * 0.72 * math.sin(math.tau * i / n)) for i in range(n)]
    b = loft("bell", [ring(1335, 28), ring(1350, 36), ring(1378, 38), ring(1386, 35), ring(1386, 30), ring(1362, 24), ring(1360, 0.3)], "steel", angle=35)
    f = loft("floor", [ring(1361, 23), ring(1364, 22)], "glow", angle=30)
    b = join("Bell", [b, f], 0.001)
    pivot(b, P(1340, 0, 6))
    bpy.context.view_layer.update()
    for o in (up, lo, b):
        child(o, c)
    return c


def gun():
    """Two slim barrels lying in the gap under the wing case's shoulder."""
    a = P(462, 137, -37)
    fwd = P(330, 138, -42) - a
    obs = [lathe("barrel", a, fwd, [(-26, 4), (-24, 6), (30, 6), (34, 4), (92, 3.4), (94, 5), (106, 5), (106, 2.6), (98, 2.4)], 8, "steel", 35),
           lathe("barrel2", a + Vector((0, 0, -0.11)), fwd, [(-26, 3), (-24, 5), (20, 5), (24, 3), (70, 2.6), (72, 4), (82, 4)], 6, "dark", 35)]
    ob = join("Gun_R", obs, 0.001)
    pivot(ob, a)
    return ob


def foot(name, s, u, r):
    """A flush pebble on the belly that comes down on its stalk to stand on."""
    q = skin(s, out_at(s, u, False) if u else 1.0, False)
    h = q[2] - OPEN
    n = 12
    ring = lambda k, d: [P(s + r * 1.55 * k * math.cos(math.tau * i / n), u + r * k * math.sin(math.tau * i / n), h + d) for i in range(n)]
    peb = loft("pebble", [ring(0.9, 7), ring(1.0, 2), ring(0.93, -2.5), ring(0.66, -5), ring(0.05, -6)], "tan", angle=50)
    st = lathe("stalk", P(s, u, h + 4), (0, 0, 1), [(0, r * 0.42), (26, r * 0.42), (26, r * 0.3), (66, r * 0.3)], 7, "steel", 40)
    ob = join(name, [peb, st], 0.001)
    print("FOOT", name, "bottom", round(h - 6, 1))
    pivot(ob, P(s, u, h))
    return ob


def build():
    sp.start()
    body()
    o = join("Nose", [plate("nose", nose_at, [s / 408 for s in (0, 3, 10, 24, 45, 72, 100, 126.8, 128.5, 132, 138, 165, 215, 275, 340, 404.5, 408)], 7, True, (0, 1, 1, 1))], 0.001)
    pivot(o, P(410, 0, 60))
    o = join("Chin", [plate("chin", chin_at, 10, 7, False, (0, 1, 1, 0), gain=2.0)], 0.001)
    pivot(o, P(340, 0, -160))
    case = join("Case_R", [plate("case", case_at, 9, 7, True, (1, 1, 1, 1), (1,))], 0.001)
    pivot(case, P(440, 60, 100))
    tail()
    for o in (case, gun(), foot("Foot_R", 640, 62, 17)):
        sp.mirror_tree(o)
    foot("Foot_F", 235, 0, 19)
    sp.root("Vael")


# ---- the sheet's camera

CAM_FILE = os.path.join(ART, "sheet_camera.txt")


def persp(out, name, v, paint=False, size=(1800, 820)):
    """The model from the painting's own camera. v: yaw, pitch, roll (radians), distance (m), focal length, centre x, y (px)."""
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    yaw, pitch, roll, dist, foc, cx, cy = v
    d = Vector((math.cos(pitch) * math.cos(yaw), math.cos(pitch) * math.sin(yaw), math.sin(pitch)))
    x = Vector((0, 0, 1)).cross(d).normalized()
    y = d.cross(x)
    xr = x * math.cos(roll) + y * math.sin(roll)
    yr = y * math.cos(roll) - x * math.sin(roll)
    cam = sp.link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    cam.matrix_world = Matrix((xr, yr, d)).transposed().to_4x4()
    cam.location = d * dist
    w, h = size
    cam.data.sensor_fit = "HORIZONTAL"
    cam.data.sensor_width = 36
    cam.data.lens = foc * 36 / w
    cam.data.shift_x = (w / 2 - cx) / w
    cam.data.shift_y = (cy - h / 2) / w
    cam.data.clip_end = 500
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE" if paint else "MATERIAL"
    sh.show_cavity = not paint
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.exposure = 0.7 if paint else 0.0
    sc.render.filepath = os.path.join(out, "p_%s.png" % name)
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


VIEWS = {"top": ((0, 0, 1), (1, 0, 0), 1.0, (1440, 360), (720, 180)), "left": ((1, 0, 0), (0, 0, 1), 1.0, (1440, 400), (720, 150)),
         "bottom": ((0, 0, -1), (-1, 0, 0), 1.0, (1440, 360), (720, 180)), "front": ((0, 1, 0), (0, 0, 1), 1.0, (400, 300), (200, 150)), "back": ((0, -1, 0), (0, 0, 1), 1.0, (400, 300), (200, 150))}

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "vael.blend"))
    if "--look" in args:
        out = args[args.index("--look") + 1]
        sp.look(out, VIEWS)
        if os.path.exists(CAM_FILE):
            persp(out, "sheet", [float(x) for x in open(CAM_FILE).read().split()])
