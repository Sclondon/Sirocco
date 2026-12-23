"""Builds the flight console v4: ONE carved desk across the screen, seen from above, after the approved concept
(art/concept/ui/03_flight_console.jpeg).

    blender -b --factory-startup --python tools/build_console_v4.py [-- --no-bake] [--samples N] [--look <dir>]

Writes assets/models/console_v4.glb, assets/console/console_v4_atlas.png and art/console/console_v4.blend.
(v3, three housings seen face on, built by tools/build_console_v3.py, is a retired draft: the coordinator, 2026-12-23,
"reads as three pale flat boxes and an old television".)

The coordinator's brief for v4: depth from the viewing angle (looked down on, controls rising toward the viewer, cast
shadows); one body, the housings flowing into one carved desk with curved valleys and a rounded front edge running off
the bottom, outer ends that extend for wide screens; a round radar standing up in a heavy swelling collar like a hill
growing out of the desk, the gauges (hull, fuel, fold) off the glass as lit segments on the collar; strong contrast
(warm sand ceramic, darker worn edges, grime in the valleys, dark shiny bronze, strong side light, baked shadows);
fire a heavy bronze trigger block with a red glowing slot; stranger, sculpted by wind like the ships, no plain
rectangles. About 22-25% of a 390x844 screen, touch targets their present size.

Blender: Z up, the viewer toward -Y. The desk's surface is a height field H(x, y); controls stand on it along its
normal. The camera the game draws it with is in the glb: ConsoleEye (looking down CAM_PITCH degrees, framing the desk
CAM_FRAME wide at the aspect CAM_ASPECT); a strip of screen wider than that aspect shows more of the desk's ends.
Parts by name (moving parts are empties on their pivots, meshes under them):
  Stick (pivot: the ball in its bowl), HullLamp (> HullLampGlow), Chart, View, Launch (keys: push in along their
  normal; > <Key>Glow), LayerDown, LayerUp (rockers hinged along X; > <Key>Plate0..2 top to bottom, <Key>Sign),
  Screen (round glass, own 0..1 UV, material "screen"), GaugeHull1..4, GaugeFuel1..4, GaugeFold1..4 (lit segments,
  left to right),
  BlankFireSocket, BlankLeverSocket, BlankKeySocket1 (covers where nothing is fitted),
  ModFire > Fire (the trigger block: hinged along X at its back foot; > FireGlow, the red slot),
  ModFold > FoldLamp1..5 (> FoldLamp<n>Glow), FoldLo, FoldHi (markers; the lever rests at FoldLo, flips UP = back to
  FoldHi), FoldLever, ModLaunch > Launch.
Materials in the glb: "ceramic", "bronze" (one atlas) and "screen". Glow parts: names ending Glow, Plate<n>, Sign,
and the Gauge segments.
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
GLB = os.path.join(ROOT, "assets", "models", "console_v4.glb")
ATLAS = os.path.join(ROOT, "assets", "console", "console_v4_atlas.png")
BLEND = os.path.join(ROOT, "art", "console", "console_v4.blend")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
BAKE = "--no-bake" not in ARGS
SAMPLES = int(ARGS[ARGS.index("--samples") + 1]) if "--samples" in ARGS else 64
LOOK = ARGS[ARGS.index("--look") + 1] if "--look" in ARGS else ""
ATLAS_SIZE = 1024

# the view (shared with the game: the camera is in the glb)
CAM_PITCH = 40.0      # degrees the camera looks down
CAM_DIST = 9.0
CAM_AT = (0.0, 0.8, 0.55)
CAM_FRAME = 7.3       # metres across at CAM_AT's distance
CAM_ASPECT = 390.0 / 205.0  # the strip: 205 px tall on a 390 x 844 phone (24%)

# where things stand on the desk (x, y)
STICK = (-2.5, 0.2)
CHART = (-0.52, -0.55)  # the map pair under the radar, the layer pair above the stick (the user, 2026-12-23)
VIEW = (0.52, -0.55)
HULL = (-3.45, 0.05)
RADAR = (0.0, 1.0)
RADAR_R = 1.05        # the glass's radius
RADAR_UP = 0.62       # how high the glass's middle stands over the desk
RADAR_TILT = 32.0     # degrees the glass leans back from facing the camera square (it faces up-and-toward)
ROCK_DOWN = (-3.05, 1.05)
ROCK_UP = (-1.95, 1.1)
ROCKER = 0.56
FIRE = (1.85, -0.15)
LEVER_X = 2.95
LEVER_LO = -0.35
LEVER_HI = 1.05
LAMP_X = 2.62
LAUNCH = (2.15, 1.1)
KEY = 0.5
BOWL = 0.5

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
coll = scene.collection


# ---------------------------------------------------------------- the desk's surface

def _smooth(a, b, t):
    t = max(0.0, min(1.0, (t - a) / (b - a)))
    return t * t * (3 - 2 * t)


MOUNDS = [  # (cx, cy, rx, ry, height, skew): wind-swept plateaus, leaning back and out
    (-2.5, 0.5, 1.1, 1.15, 0.72, -0.2),
    (0.0, 0.45, 1.28, 1.25, 0.5, 0.0),
    (2.5, 0.5, 1.1, 1.15, 0.72, 0.2),
]


def mound(x, y, m):
    cx, cy, rx, ry, a, sk = m
    dx = (x - cx) / rx
    dy = (y - cy - sk * (x - cx)) / ry
    th = math.atan2(dy, dx)
    s = (abs(dx) ** 4 + abs(dy) ** 4) ** 0.25
    s *= 1.0 + 0.06 * math.sin(5 * th + cx) + 0.04 * math.sin(9 * th - cx * 2)  # scalloped, carved edges
    return a * (1.0 - _smooth(0.72, 1.12, s)), s


def H(x, y):
    h = 0.12 * y
    best = 0.0
    for m in MOUNDS:
        v, s = mound(x, y, m)
        h += v
        best = max(best, 1.0 - _smooth(0.4, 1.0, s))
    # wind flutes over the low ground (yardang grooves running back and to the side)
    h += 0.03 * math.sin(10.0 * x + 2.6 * math.sin(1.6 * y + x * 0.3) + 2.2 * y) * (1.0 - best) * _smooth(-1.6, -0.6, y)
    # the rounded front edge running off the bottom, the back rolling away, the far ends
    h -= 1.8 * _smooth(-0.75, -1.9, y) ** 1.4
    h -= 1.8 * _smooth(1.75, 2.45, y) ** 1.6
    h -= 2.2 * _smooth(6.0, 7.0, abs(x)) ** 1.5
    return h


def normal(x, y):
    e = 0.02
    return Vector((-(H(x + e, y) - H(x - e, y)) / (2 * e), -(H(x, y + e) - H(x, y - e)) / (2 * e), 1.0)).normalized()


def frame(x, y, lift=0.0, n=None):
    """A frame standing on the desk at (x, y): Z along the surface's normal, Y toward the back."""
    n = n or normal(x, y)
    p = Vector((x, y, H(x, y))) + n * lift
    return Matrix.Translation(p) @ n.to_track_quat("Z", "Y").to_matrix().to_4x4()


# ---------------------------------------------------------------- materials (for the bake only)

def _mix(nt, a, b, fac):
    m = nt.nodes.new("ShaderNodeMix")
    m.data_type = "RGBA"
    for slot, v in (("A", a), ("B", b)):
        if isinstance(v, tuple):
            m.inputs[slot].default_value = (*v, 1)
        else:
            nt.links.new(v, m.inputs[slot])
    if isinstance(fac, float):
        m.inputs["Factor"].default_value = fac
    else:
        nt.links.new(fac, m.inputs["Factor"])
    return m.outputs["Result"]


def _noise(nt, scale, detail, lo, hi, coords=None):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    if coords is not None:
        nt.links.new(coords, n.inputs["Vector"])
    r = nt.nodes.new("ShaderNodeMapRange")
    r.inputs["From Min"].default_value = lo
    r.inputs["From Max"].default_value = hi
    r.clamp = True
    nt.links.new(n.outputs["Fac"], r.inputs["Value"])
    return r.outputs["Result"]


def _edges(nt, width):
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.inputs["Radius"].default_value = width
    bev.samples = 8
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs["Normal"], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    r = nt.nodes.new("ShaderNodeMapRange")
    r.inputs["From Min"].default_value = 0.99
    r.inputs["From Max"].default_value = 0.88
    r.clamp = True
    nt.links.new(dot.outputs["Value"], r.inputs["Value"])
    return r.outputs["Result"]


def _cavity(nt, dist):
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = dist
    ao.samples = 16
    inv = nt.nodes.new("ShaderNodeMath")
    inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1.0
    nt.links.new(ao.outputs["AO"], inv.inputs[1])
    r = nt.nodes.new("ShaderNodeMapRange")  # pushed: even shallow hollows read as grime
    r.inputs["From Max"].default_value = 0.45
    r.clamp = True
    nt.links.new(inv.outputs[0], r.inputs["Value"])
    return r.outputs["Result"]


def surface(name, base, worn=None, grime=None, streak=None, metal=0.0, rough=0.6, noise=6.0, edge_w=0.03,
            cavity=0.35):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if metal == 0.0:
        b.inputs["Specular IOR Level"].default_value = 0.12  # a dull sheen: white glints greyed the warm sand
    col = _mix(nt, base, tuple(c * 0.82 for c in base), _noise(nt, noise * 3, 6, 0.3, 0.7))
    if streak:
        # wind streaks: noise stretched along X
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (0.25, 3.0, 1.0)
        nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
        col = _mix(nt, col, streak, _noise(nt, noise, 8, 0.5, 0.72, mp.outputs["Vector"]))
    if grime:
        col = _mix(nt, col, grime, _cavity(nt, cavity))
    if worn:
        col = _mix(nt, col, worn, _edges(nt, edge_w))
    nt.links.new(col, b.inputs["Base Color"])
    return mat


M = {
    "ceramic": surface("ceramic", (0.58, 0.41, 0.24), worn=(0.24, 0.15, 0.08), grime=(0.07, 0.04, 0.02),
                       streak=(0.42, 0.27, 0.14), rough=0.7, noise=2.5, edge_w=0.06, cavity=1.1),
    "ceramic_d": surface("ceramic_d", (0.13, 0.085, 0.05), grime=(0.03, 0.02, 0.012), rough=0.85, noise=5.0),
    "bronze": surface("bronze", (0.15, 0.085, 0.04), worn=(0.62, 0.40, 0.2), grime=(0.03, 0.02, 0.012), metal=1.0,
                      rough=0.3, noise=8.0, edge_w=0.025, cavity=0.15),
    "bronze_b": surface("bronze_b", (0.45, 0.28, 0.13), worn=(0.85, 0.62, 0.36), metal=1.0, rough=0.25, noise=10.0),
    "enamel": surface("enamel", (0.30, 0.025, 0.01), rough=0.3, noise=8.0),
    "lamp": surface("lamp", (0.08, 0.05, 0.1), rough=0.15, noise=12.0),
    "glass_d": surface("glass_d", (0.01, 0.009, 0.008), rough=0.15, noise=12.0),
}
SCREEN_MAT = bpy.data.materials.new("screen")
BRONZE_KEYS = {"bronze", "bronze_b", "enamel", "lamp", "glass_d"}

_mi = {}


# ---------------------------------------------------------------- geometry helpers (all closed, wound outward)

def tag(faces, key):
    if key not in _mi:
        _mi[key] = len(_mi)
    for f in faces:
        f.material_index = _mi[key]


def signed_volume(faces):
    v = 0.0
    for f in faces:
        vs = [x.co for x in f.verts]
        for i in range(1, len(vs) - 1):
            v += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
    return v


def outward(bm, faces):
    if signed_volume(faces) < 0:
        bmesh.ops.reverse_faces(bm, faces=faces)


def prism(bm, M_, poly, w0, w1, key, taper=1.0):
    """A closed prism: the polygon [(u, v)] in the frame M_, from height w0 to w1 (the top scaled by taper)."""
    cu = sum(p[0] for p in poly) / len(poly)
    cv = sum(p[1] for p in poly) / len(poly)
    a = [bm.verts.new(M_ @ Vector((u, v, w0))) for u, v in poly]
    b = [bm.verts.new(M_ @ Vector((cu + (u - cu) * taper, cv + (v - cv) * taper, w1))) for u, v in poly]
    caps = [bm.faces.new(list(reversed(a))), bm.faces.new(b)]
    n = len(poly)
    sides = [bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for i in range(n)]
    res = bmesh.ops.triangulate(bm, faces=caps, quad_method="BEAUTY", ngon_method="EAR_CLIP")
    fs = list(res["faces"]) + sides
    tag(fs, key)
    outward(bm, fs)
    return fs


def blob(cu, cv, hu, hv, n=4.0, count=24, rot=0.0):
    pts = []
    for i in range(count):
        t = 2 * math.pi * i / count
        c, s = math.cos(t), math.sin(t)
        u = hu * math.copysign(abs(c) ** (2 / n), c)
        v = hv * math.copysign(abs(s) ** (2 / n), s)
        pts.append((cu + u * math.cos(rot) - v * math.sin(rot), cv + u * math.sin(rot) + v * math.cos(rot)))
    return pts


def ring_sweep(bm, M_, loop, prof, key):
    """The closed profile [(d out from the loop, w)] carried round the closed loop [(u, v)] in the frame M_."""
    n = len(loop)
    rings = []
    for i in range(n):
        p0, p1 = Vector(loop[i - 1]), Vector(loop[(i + 1) % n])
        t = (p1 - p0).normalized()
        out = Vector((t.y, -t.x))
        u, v = loop[i]
        rings.append([bm.verts.new(M_ @ Vector((u + out.x * d, v + out.y * d, w))) for d, w in prof])
    m = len(prof)
    fs = []
    for i in range(n):
        a, b = rings[i], rings[(i + 1) % n]
        for j in range(m):
            fs.append(bm.faces.new((a[j], b[j], b[(j + 1) % m], a[(j + 1) % m])))
    tag(fs, key)
    outward(bm, fs)
    return fs


def revolve(bm, prof, seg, M_, key):
    """About the frame's Z: prof [(r, z)] from tip (r 0) to tip (r 0)."""
    rings = []
    for r, z in prof:
        if r < 1e-7:
            rings.append([bm.verts.new(M_ @ Vector((0, 0, z)))])
        else:
            rings.append([bm.verts.new(M_ @ Vector((r * math.cos(2 * math.pi * i / seg), r * math.sin(2 * math.pi * i / seg), z)))
                          for i in range(seg)])
    fs = []
    for j in range(len(prof) - 1):
        a, b = rings[j], rings[j + 1]
        for i in range(seg):
            i2 = (i + 1) % seg
            if len(a) == 1:
                fs.append(bm.faces.new((a[0], b[i2], b[i])))
            elif len(b) == 1:
                fs.append(bm.faces.new((a[i], a[i2], b[0])))
            else:
                fs.append(bm.faces.new((a[i], a[i2], b[i2], b[i])))
    tag(fs, key)
    outward(bm, fs)
    return fs


def aim(p0, d):
    d = Vector(d).normalized()
    return Matrix.Translation(Vector(p0)) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()


def rod(bm, p0, p1, r0, r1, seg, key):
    p0, p1 = Vector(p0), Vector(p1)
    L = (p1 - p0).length
    return revolve(bm, [(0, 0), (r0, 0), (r1, L), (0, L)], seg, aim(p0, p1 - p0), key)


def strokes(bm, M_, lines, width, w0, w1, key):
    for pts, closed in lines:
        segs = list(zip(pts, pts[1:] + ([pts[0]] if closed else [])))
        for (x0, z0), (x1, z1) in segs:
            d = Vector((x1 - x0, z1 - z0))
            if d.length < 1e-6:
                continue
            d.normalize()
            nn = Vector((-d.y, d.x)) * width / 2
            e = d * width * 0.45
            prism(bm, M_, [(x0 - e.x + nn.x, z0 - e.y + nn.y), (x0 - e.x - nn.x, z0 - e.y - nn.y),
                           (x1 + e.x - nn.x, z1 + e.y - nn.y), (x1 + e.x + nn.x, z1 + e.y + nn.y)], w0, w1, key)


def make(name, build, parent=None, smooth=40.0):
    _mi.clear()
    bm = bmesh.new()
    build(bm)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for key, i in sorted(_mi.items(), key=lambda kv: kv[1]):
        me.materials.append(M[key])
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(smooth))
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    if parent is not None:
        ob.parent = parent
        ob.matrix_parent_inverse = parent.matrix_world.inverted()
    return ob


def empty(name, M_or_at, parent=None):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.15
    coll.objects.link(e)
    if isinstance(M_or_at, Matrix):
        e.matrix_world = M_or_at
    else:
        e.location = M_or_at
    bpy.context.view_layer.update()
    if parent is not None:
        mw = e.matrix_world.copy()
        e.parent = parent
        e.matrix_world = mw
    bpy.context.view_layer.update()
    return e


def _active(ob):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)


def bevel(ob, width, segments=2, angle=35.0):
    mod = ob.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle)
    _active(ob)
    bpy.ops.object.modifier_apply(modifier="bevel")


def cut(ob, builds):
    for k, build in enumerate(builds):
        c = make("%s_cut%d" % (ob.name, k), build)
        mod = ob.modifiers.new("cut%d" % k, "BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        mod.object = c
        try:
            mod.material_mode = "TRANSFER"
        except Exception:
            pass
        _active(ob)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.data.objects.remove(c, do_unlink=True)
    for p in ob.data.polygons:
        p.use_smooth = True
    ob.data.set_sharp_from_angle(angle=math.radians(40))


def lip(name, M_, loop, parent, thick=0.1, rise=0.08, key="ceramic"):
    """A raised rolled lip round a well, its inner edge on the loop (in the frame M_)."""
    prof = [(-0.01, -0.12), (-0.01, rise * 0.4), (thick * 0.35, rise), (thick, rise * 0.25), (thick * 1.1, -0.12)]
    return make(name, lambda bm: ring_sweep(bm, M_, loop, prof, key), parent)


def well(M_, loop, depth):
    return lambda bm: prism(bm, M_, loop, -depth, 1.5, "ceramic_d")


# ---------------------------------------------------------------- the desk

desk_root = empty("Desk", (0.0, 0.0, 0.0))


def desk(bm):
    xs = []
    x = -7.0
    while x < 7.0 - 1e-6:
        xs.append(x)
        x += 0.08 if abs(x) < 3.95 else 0.25
    xs.append(7.0)
    ys = [-2.1 + i * 0.08 for i in range(int(4.6 / 0.08) + 1)]
    floor = -2.6
    top = [[bm.verts.new((x, y, H(x, y))) for x in xs] for y in ys]
    bot = [[bm.verts.new((x, y, floor)) for x in xs] for y in (ys[0], ys[-1])]
    fs = []
    for j in range(len(ys) - 1):
        for i in range(len(xs) - 1):
            fs.append(bm.faces.new((top[j][i], top[j][i + 1], top[j + 1][i + 1], top[j + 1][i])))
    # sides: front, back, left, right, and the floor
    front, back = top[0], top[-1]
    bf, bb = bot
    for i in range(len(xs) - 1):
        fs.append(bm.faces.new((front[i + 1], front[i], bf[i], bf[i + 1])))
        fs.append(bm.faces.new((back[i], back[i + 1], bb[i + 1], bb[i])))
    left = [top[j][0] for j in range(len(ys))]
    right = [top[j][-1] for j in range(len(ys))]
    fs.append(bm.faces.new([bf[0]] + left + [bb[0]]))
    fs.append(bm.faces.new([bb[-1]] + list(reversed(right)) + [bf[-1]]))
    fs.append(bm.faces.new(list(reversed(bf)) + bb))
    tag(fs, "ceramic")
    bmesh.ops.recalc_face_normals(bm, faces=fs)  # a closed piece: wound consistently outward
    outward(bm, fs)


body = make("DeskBody", desk, desk_root, smooth=60)
dec = body.modifiers.new("dec", "DECIMATE")
dec.ratio = 0.5
_active(body)
bpy.ops.object.modifier_apply(modifier="dec")

# frames of everything set into the desk
F_STICK = frame(*STICK)
F_CHART, F_VIEW, F_LAUNCH = frame(*CHART), frame(*VIEW), frame(*LAUNCH)
F_HULL = frame(*HULL)
F_RD, F_RU = frame(*ROCK_DOWN), frame(*ROCK_UP)
F_FIRE = frame(*FIRE)
lever_mid = (LEVER_X, (LEVER_LO + LEVER_HI) / 2)
_a = Vector((LEVER_X, LEVER_LO, H(LEVER_X, LEVER_LO)))
_b = Vector((LEVER_X, LEVER_HI, H(LEVER_X, LEVER_HI)))
_along = (_b - _a).normalized()
_n = Vector((1, 0, 0)).cross(_along).normalized()
F_LEVER = Matrix.Translation((_a + _b) / 2) @ Matrix((Vector((1, 0, 0)), _along, _n)).transposed().to_4x4()
LLEN = (_b - _a).length
lamp_ys = [LEVER_LO + 0.05 + (LEVER_HI - LEVER_LO - 0.1) * k / 4 for k in range(5)]
KEYLOOP = blob(0, 0, KEY / 2 + 0.04, KEY / 2 + 0.04, 3.2, 24, 0.0)


def bowl_cut(bm):
    revolve(bm, [(0, -0.36), (0.25, -0.33), (0.42, -0.22), (BOWL, -0.05), (BOWL, 1.5), (0, 1.5)], 32, F_STICK, "ceramic_d")


cut(body, [bowl_cut,
           well(F_CHART, KEYLOOP, 0.14), well(F_VIEW, KEYLOOP, 0.14), well(F_LAUNCH, KEYLOOP, 0.14),
           well(F_RD, blob(0, 0, ROCKER / 2 + 0.05, ROCKER / 2 + 0.05, 3.5, 24), 0.22),
           well(F_RU, blob(0, 0, ROCKER / 2 + 0.05, ROCKER / 2 + 0.05, 3.5, 24), 0.22),
           well(F_FIRE, blob(0, 0, 0.47, 0.36, 3.0, 28), 0.25),
           well(F_LEVER, blob(0, 0, 0.1, LLEN / 2 + 0.16, 6.0, 28), 0.5),
           well(F_HULL, blob(0, 0, 0.1, 0.1, 2.0, 14), 0.06)]
    + [well(frame(LAMP_X, y), blob(0, 0, 0.065, 0.065, 2.0, 12), 0.05) for y in lamp_ys]
    + [lambda bm: prism(bm, frame(LAMP_X, (LEVER_LO + LEVER_HI) / 2), blob(0, 0, 0.025, (LEVER_HI - LEVER_LO) / 2, 6.0, 12),
                        -0.03, 1.5, "ceramic_d")])

# lips round the wells (rolled, like a cast with the sand worn off)
lip("StickLip", F_STICK, blob(0, 0, BOWL, BOWL, 2.0, 32), desk_root, 0.16, 0.12)
for nm, F in (("ChartLip", F_CHART), ("ViewLip", F_VIEW)):
    lip(nm, F, KEYLOOP, desk_root, 0.08, 0.06)
for nm, F in (("RockDownLip", F_RD), ("RockUpLip", F_RU)):
    lip(nm, F, blob(0, 0, ROCKER / 2 + 0.05, ROCKER / 2 + 0.05, 3.5, 24), desk_root, 0.09, 0.07)

# ---------------------------------------------------------------- the radar: a hill growing out of the desk

cam_dir = Vector((0.0, -math.cos(math.radians(CAM_PITCH)), math.sin(math.radians(CAM_PITCH))))
axis = (Matrix.Rotation(math.radians(-RADAR_TILT), 3, "X") @ cam_dir).normalized()  # leans back: faces up more
GC = Vector((RADAR[0], RADAR[1], H(*RADAR) + RADAR_UP))
F_GLASS = aim(GC, axis)
R = RADAR_R
COLLAR = [(0, -1.6), (1.95, -1.6), (1.75, -0.9), (1.52, -0.42), (1.33, -0.05), (1.22, 0.1), (1.12, 0.1), (R, -0.02),
          (R - 0.01, -0.07), (0, -0.07)]
make("RadarHill", lambda bm: revolve(bm, COLLAR, 48, F_GLASS, "ceramic"), desk_root)
make("RadarBezel", lambda bm: ring_sweep(bm, F_GLASS, blob(0, 0, R, R, 2.0, 48),
                                         [(-0.04, -0.065), (-0.04, -0.01), (0.0, 0.045), (0.07, 0.03), (0.09, -0.065)], "bronze"), desk_root)
# the glass: a disc facing along the axis, its own 0..1 UV
bm = bmesh.new()
mid = bm.verts.new(F_GLASS @ Vector((0, 0, -0.055)))
ring = [bm.verts.new(F_GLASS @ Vector((R * math.cos(t), R * math.sin(t), -0.055)))
        for t in [2 * math.pi * i / 48 for i in range(48)]]
uvl = bm.loops.layers.uv.new("UVMap")
for i in range(48):
    f = bm.faces.new((mid, ring[i], ring[(i + 1) % 48]))
    for lo in f.loops:
        q = F_GLASS.inverted() @ lo.vert.co
        lo[uvl].uv = (q.x / (2 * R) + 0.5, q.y / (2 * R) + 0.5)
bm.normal_update()
bm.faces.ensure_lookup_table()
if (F_GLASS.to_3x3() @ Vector((0, 0, 1))).dot(bm.faces[0].normal) < 0:
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
me = bpy.data.meshes.new("Screen")
bm.to_mesh(me)
bm.free()
me.materials.append(SCREEN_MAT)
screen = bpy.data.objects.new("Screen", me)
coll.objects.link(screen)
screen.parent = desk_root

# the gauges: three arcs of lit segments on the collar's front crest (hull, fuel, fold, left to right)


def collar_w(r):
    """The collar's height (along the axis) at radius r, from its profile."""
    pts = [(rr, zz) for rr, zz in COLLAR[1:-2]]
    pts.sort()
    for (r0, z0), (r1, z1) in zip(pts, pts[1:]):
        if r0 <= r <= r1:
            return z0 + (z1 - z0) * (r - r0) / (r1 - r0)
    return 0.0


GR = 1.4
for g, (nm, a0) in enumerate((("Hull", 208), ("Fuel", 252), ("Fold", 296))):
    for k in range(4):
        a = math.radians(a0 + k * 9.0 + 4.0)
        t = Vector((-math.sin(a), math.cos(a)))
        c = Vector((math.cos(a), math.sin(a))) * GR
        w = collar_w(GR)
        pts = [tuple(c + t * s1 + Vector((math.cos(a), math.sin(a))) * s2) for s1, s2 in
               ((-0.07, -0.04), (0.07, -0.04), (0.07, 0.04), (-0.07, 0.04))]
        # tilted with the collar's slope there: sit the segment on the surface by sampling inner and outer heights
        make("Gauge%s%d" % (nm, k + 1),
             lambda bm, pts=pts: prism(bm, F_GLASS, pts, collar_w(GR) - 0.06, collar_w(GR) + 0.03, "lamp", 0.85),
             desk_root)

# ---------------------------------------------------------------- the helm: stick, keys, hull lamp

stick = empty("Stick", F_STICK @ Matrix.Translation((0, 0, -0.1)), desk_root)
SP = F_STICK @ Vector((0, 0, -0.1))
UP = Vector((0, 0, 1))
make("StickBall", lambda bm: revolve(bm, [(0, -0.26), (0.17, -0.2), (0.26, -0.05), (0.25, 0.08), (0.18, 0.2), (0.08, 0.26),
                                          (0, 0.27)], 16, aim(SP, UP), "bronze"), stick)
make("StickBoot", lambda bm: revolve(bm, [(0, 0.1), (0.3, 0.1), (0.28, 0.2), (0.17, 0.3), (0.12, 0.38), (0, 0.38)], 16,
                                     aim(SP, UP), "bronze"), stick)
make("StickShaft", lambda bm: rod(bm, SP + UP * 0.3, SP + UP * 1.02, 0.1, 0.08, 12, "bronze"), stick)
# a sculpted grip, swept a little toward the viewer like a hand would hold it, with a thumb cap
GRIP_D = Vector((0.0, -0.18, 1.0)).normalized()
make("StickGrip", lambda bm: revolve(bm, [(0, 0.0), (0.17, 0.0), (0.24, 0.09), (0.2, 0.25), (0.19, 0.38), (0.25, 0.53),
                                          (0.29, 0.66), (0.27, 0.77), (0.16, 0.84), (0, 0.85)], 14,
                                     aim(SP + UP * 0.96, GRIP_D), "bronze"), stick)
make("StickThumb", lambda bm: rod(bm, SP + UP * 0.96 + GRIP_D * 0.76 + Vector((0.07, -0.08, 0)),
                                  SP + UP * 0.96 + GRIP_D * 0.9 + Vector((0.07, -0.08, 0)), 0.07, 0.06, 10, "bronze_b"), stick)

lamp = empty("HullLamp", F_HULL, desk_root)
make("HullLampGlow", lambda bm: revolve(bm, [(0, -0.06), (0.09, -0.06), (0.09, 0.02), (0.06, 0.07), (0, 0.09)], 12,
                                        F_HULL, "lamp"), lamp)
lip("HullLip", F_HULL, blob(0, 0, 0.1, 0.1, 2.0, 16), desk_root, 0.06, 0.06)


def key(name, F, parent, symbol):
    """A bronze key in its well: pushed in along its normal; its raised symbol is <name>Glow."""
    pivot = empty(name, F, parent)
    cap = make(name + "Cap", lambda bm: prism(bm, F, blob(0, 0, KEY / 2, KEY / 2, 3.2, 20), -0.12, 0.1, "bronze",
                                              0.9), pivot)
    bevel(cap, 0.03, 1)
    k = KEY / 0.5
    make(name + "Glow", lambda bm: strokes(bm, F, [([(x * k, z * k) for x, z in pts], c) for pts, c in symbol], 0.055 * k,
                                           0.08, 0.125, "bronze_b"), pivot)
    return pivot


def circle(r, n=16):
    return [(r * math.cos(t), r * math.sin(t)) for t in [2 * math.pi * i / n for i in range(n)]]


key("Chart", F_CHART, desk_root, [(circle(0.16), True), ([(-0.03, 0.0), (0.03, 0.0)], False),
                                  ([(0.13, 0.08), (0.17, 0.12)], False)])
key("View", F_VIEW, desk_root, [([(0.0, 0.17), (0.11, -0.1), (0.0, -0.04), (-0.11, -0.1)], True),
                                ([(-0.19, 0.12), (-0.19, 0.19), (-0.12, 0.19)], False),
                                ([(0.19, -0.12), (0.19, -0.19), (0.12, -0.19)], False)])

# ---------------------------------------------------------------- the rockers (layer down, layer up)


def rhombus(cu, cv, w, h):
    return [(cu - w / 2, cv), (cu, cv - h / 2), (cu + w / 2, cv), (cu, cv + h / 2)]


def rocker(name, F, up):
    pivot = empty(name, F @ Matrix.Translation((0, 0, -0.05)), desk_root)
    h = ROCKER
    lo, hi = 0.1, 0.24  # the face's height over the desk at its low and high (pointing) end
    s = 1 if up else -1

    def body(bm):
        # side profile in (v, w), pushed across u
        prof = [(-h / 2, -0.16), (h / 2, -0.16)]
        if up:
            prof += [(h / 2, hi), (h / 2 - 0.1, hi + 0.02), (-h / 2, lo)]
        else:
            prof += [(h / 2, lo), (-h / 2 + 0.1, hi + 0.02), (-h / 2, hi)]
        a = [bm.verts.new(F @ Vector((-h / 2, v, w))) for v, w in prof]
        b = [bm.verts.new(F @ Vector((h / 2, v, w))) for v, w in prof]
        caps = [bm.faces.new(a), bm.faces.new(list(reversed(b)))]
        n = len(prof)
        sides = [bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n])) for i in range(n)]
        res = bmesh.ops.triangulate(bm, faces=caps, quad_method="BEAUTY", ngon_method="EAR_CLIP")
        fs = list(res["faces"]) + sides
        tag(fs, "bronze")
        outward(bm, fs)

    ob = make(name + "Body", body, pivot)
    bevel(ob, 0.035, 2, 30)

    def face_w(v):
        t = (v + h / 2) / h
        return (lo + (hi - lo) * t) if up else (hi + (lo - hi) * t)

    for i in range(3):
        pv = 0.15 - i * 0.12
        w = face_w(pv)
        make("%sPlate%d" % (name, i), lambda bm, pv=pv, w=w: prism(bm, F, rhombus(-0.08, pv, 0.28, 0.09), w - 0.03, w + 0.03,
                                                                  "bronze_b"), pivot)
    ch = [(0.08, -s * 0.07), (0.16, s * 0.1), (0.24, -s * 0.07)]
    w = face_w(0.0)
    make(name + "Sign", lambda bm: strokes(bm, F, [(ch, False)], 0.07, w - 0.03, w + 0.035, "bronze_b"), pivot)


rocker("LayerDown", F_RD, False)
rocker("LayerUp", F_RU, True)

# ---------------------------------------------------------------- the rack: sockets, fire block, fold lever, launch

blank = empty("BlankFireSocket", F_FIRE, desk_root)
b = make("BlankFireCap", lambda bm: prism(bm, F_FIRE, blob(0, 0, 0.46, 0.35, 3.0, 24), -0.2, 0.06, "ceramic", 0.9), blank)
bevel(b, 0.04, 1)
blank = empty("BlankLeverSocket", F_LEVER, desk_root)
b = make("BlankLeverSlab", lambda bm: prism(bm, F_LEVER, blob(-(LEVER_X - LAMP_X) / 2, 0, 0.27, LLEN / 2 + 0.22, 5.0, 24),
                                            -0.1, 0.05, "ceramic", 0.95), blank)
bevel(b, 0.03, 1)
blank = empty("BlankKeySocket1", F_LAUNCH, desk_root)
b = make("BlankKeyPlug", lambda bm: prism(bm, F_LAUNCH, KEYLOOP, -0.14, 0.04, "ceramic", 0.92), blank)
bevel(b, 0.03, 1)

# guns: the trigger block, a heavy bronze wedge with a red slot across its face, between two swept bronze horns
mod = empty("ModFire", F_FIRE, desk_root)
lip("FireLip", F_FIRE, blob(0, 0, 0.47, 0.36, 3.0, 28), mod, 0.1, 0.08)
for s in ():  # the horns read as loose flaps: dropped
    make("FireHorn%d" % (s + 1), lambda bm, s=s: prism(bm, F_FIRE, [(s * 0.5, -0.32), (s * 0.62, -0.25), (s * 0.66, 0.1),
                                                                    (s * 0.6, 0.38), (s * 0.52, 0.2)], -0.1, 0.42, "bronze",
                                                       0.7), mod)
fire = empty("Fire", F_FIRE @ Matrix.Translation((0, 0.3, -0.1)), mod)  # hinged at its back foot


def trigger(bm):
    # side profile (v, w): low at the front, high at the back, the top a long slope toward the viewer
    prof = [(-0.3, -0.18), (0.3, -0.18), (0.3, 0.42), (0.18, 0.47), (-0.24, 0.28), (-0.3, 0.2)]
    a = [bm.verts.new(F_FIRE @ Vector((-0.38, v, w))) for v, w in prof]
    b = [bm.verts.new(F_FIRE @ Vector((0.38, v, w))) for v, w in prof]
    caps = [bm.faces.new(a), bm.faces.new(list(reversed(b)))]
    n = len(prof)
    sides = [bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n])) for i in range(n)]
    res = bmesh.ops.triangulate(bm, faces=caps, quad_method="BEAUTY", ngon_method="EAR_CLIP")
    fs = list(res["faces"]) + sides
    tag(fs, "bronze")
    outward(bm, fs)


t = make("FireBlock", trigger, fire)
bevel(t, 0.05, 2, 30)
# the slot: a red bar sunk along the top slope (the top runs from (v -0.24, w 0.28) to (0.18, 0.47))
_t0, _t1 = Vector((-0.24, 0.28)), Vector((0.18, 0.47))
_dir = (_t1 - _t0).normalized()
_nrm = Vector((-_dir.y, _dir.x))
F_SLOT = F_FIRE @ Matrix.Translation(((0.0), *((_t0 + _t1) / 2 + _nrm * 0.0))) @ Matrix.Rotation(math.atan2(_dir.y, _dir.x), 4, "X")
make("FireGlow", lambda bm: prism(bm, F_SLOT, blob(0, 0, 0.27, 0.06, 6.0, 20), -0.05, 0.012, "enamel"), fire)

# the fold drive: a lever in a deep channel, five lamps in a groove beside it
mod = empty("ModFold", F_LEVER, desk_root)
lip("FoldLip", F_LEVER, blob(0, 0, 0.1, LLEN / 2 + 0.16, 6.0, 32), mod, 0.09, 0.08)
F_LO = frame(LEVER_X, LEVER_LO, 0.0, _n)
F_HI = frame(LEVER_X, LEVER_HI, 0.0, _n)
empty("FoldLo", Matrix.Translation(_a), mod)
empty("FoldHi", Matrix.Translation(_b), mod)
for k, y in enumerate(lamp_ys):
    Fl = frame(LAMP_X, y)
    lp = empty("FoldLamp%d" % (k + 1), Fl, mod)
    make("FoldLamp%dGlow" % (k + 1), lambda bm, Fl=Fl: revolve(bm, [(0, -0.05), (0.06, -0.05), (0.06, 0.01), (0.045, 0.045),
                                                                    (0, 0.06)], 12, Fl, "lamp"), lp)
F_LV = Matrix.Translation(_a) @ F_LEVER.to_3x3().to_4x4()
lever = empty("FoldLever", F_LV, mod)
c = make("FoldCarriage", lambda bm: prism(bm, F_LV, blob(0, 0, 0.08, 0.13, 4.0, 16), -0.3, 0.05, "bronze"), lever)
STEM_TOP = F_LV @ Vector((0, -0.08, 1.1))
make("FoldStem", lambda bm: rod(bm, F_LV @ Vector((0, 0, 0.0)), STEM_TOP, 0.07, 0.055, 12, "bronze"), lever)
make("FoldGrip", lambda bm: rod(bm, STEM_TOP + Vector((-0.27, 0, 0)), STEM_TOP + Vector((0.27, 0, 0)), 0.085, 0.085, 12,
                                "bronze"), lever)
for s in (-1, 1):
    make("FoldKnob%d" % (s + 1), lambda bm, s=s: revolve(bm, [(0, 0), (0.105, 0.0), (0.11, 0.05), (0.08, 0.09), (0, 0.1)], 12,
                                                         aim(STEM_TOP + Vector((s * 0.25, 0, 0)), (s, 0, 0)), "bronze"), lever)

# the fighter bay: the launch key
mod = empty("ModLaunch", F_LAUNCH, desk_root)
lip("LaunchLip", F_LAUNCH, KEYLOOP, mod, 0.08, 0.06)
key("Launch", F_LAUNCH, mod, [([(-0.15, -0.13), (0.0, 0.17), (0.15, -0.13), (0.0, -0.05)], True),
                              ([(0.0, -0.2), (0.0, -0.27)], False)])

# ---------------------------------------------------------------- the camera the game draws it with
cam_data = bpy.data.cameras.new("ConsoleEye")
cam_data.sensor_fit = "HORIZONTAL"
cam_data.sensor_width = 36.0
cam_data.lens = 18.0 / math.tan(math.atan(CAM_FRAME / 2 / CAM_DIST))
cam_data.clip_start = 1.0
cam_data.clip_end = 40.0
cam = bpy.data.objects.new("ConsoleEye", cam_data)
coll.objects.link(cam)
cam.location = Vector(CAM_AT) + cam_dir * CAM_DIST
cam.rotation_euler = (-cam_dir).to_track_quat("-Z", "Y").to_euler()
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 780, int(round(780 / CAM_ASPECT))

# ---------------------------------------------------------------- checks


def _same_way(e):
    if len(e.link_faces) != 2:
        return False
    a, b = e.verts
    dirs = []
    for f in e.link_faces:
        vs = list(f.verts)
        i = vs.index(a)
        dirs.append(vs[(i + 1) % len(vs)] is b)
    return dirs[0] == dirs[1]


def check(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    seen, bad, opened, pieces = set(), 0, 0, 0
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, isl = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop()
            isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        pieces += 1
        if any(not e.is_manifold for g in isl for e in g.edges):
            opened += 1
            continue
        if signed_volume(isl) < 0 or any(_same_way(e) for g in isl for e in g.edges):
            bad += 1
    bm.free()
    if bad or opened:
        print("CHECK %s pieces %d inside-out %d open %d" % (ob.name, pieces, bad, opened))
    return bad, opened


MOVING = ["Stick", "Chart", "View", "HullLamp", "LayerDown", "LayerUp", "ModFire", "ModFold", "ModLaunch"]
BLANKS = ["BlankFireSocket", "BlankLeverSocket", "BlankKeySocket1"]


def meshes_under(name):
    return [o for o in bpy.data.objects[name].children_recursive if o.type == "MESH"]


parts = [o for n in MOVING for o in meshes_under(n)]
blanks = [o for n in BLANKS for o in meshes_under(n)]
static = [o for o in bpy.data.objects if o.type == "MESH" and o not in parts and o not in blanks and o.name != "Screen"]
every = static + parts + blanks
bad = opened = 0
for ob in every:
    b_, o_ = check(ob)
    bad += b_
    opened += o_
sn = screen.matrix_world.to_3x3() @ screen.data.polygons[0].normal
if sn.dot(cam_dir) < 0.3:
    bad += 1
    print("CHECK Screen faces away", sn)
print("INSIDE-OUT total", bad, "open", opened)

# ---------------------------------------------------------------- one atlas, baked under a strong side light

# The desk's top is one island mapped from above (no seams across it: the smart-project seams baked as dark cracks),
# in the top DESK_V of the atlas; everything else is unwrapped and packed into the rest.
DESK_V = 0.55
DESK_U_HALF = 4.3     # |x| mapped at full density; past it (wide screens' ends) squeezed into the last strip
others = [o for o in every if o is not body]
bpy.ops.object.select_all(action="DESELECT")
for o in others:
    o.select_set(True)
bpy.context.view_layer.objects.active = others[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.003, area_weight=0.0, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
cam_pos = cam.location.copy()
for o in others:
    me = o.data
    uv = me.uv_layers.active.data
    mw = o.matrix_world
    nm = mw.to_3x3()
    for p in me.polygons:
        n = (nm @ p.normal).normalized()
        c = mw @ p.center
        far = abs(c.x) > 4.6 or c.z < -1.2  # the ends past a phone's edge and what is under the desk: less atlas
        if n.dot((cam_pos - c).normalized()) < -0.05 or far:
            k = 0.05 if n.dot((cam_pos - c).normalized()) < -0.05 or c.z < -1.2 else 0.35
            cc = sum((uv[i].uv for i in p.loop_indices), Vector((0.0, 0.0))) / len(p.loop_indices)
            for i in p.loop_indices:
                uv[i].uv = cc + (uv[i].uv - cc) * k
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.pack_islands(margin=0.002, rotate=True)
bpy.ops.object.mode_set(mode="OBJECT")
for o in others:
    for l in o.data.uv_layers.active.data:
        l.uv = (l.uv[0], l.uv[1] * (1.0 - DESK_V - 0.01))

# the desk: u from x (squeezed past DESK_U_HALF), v from the length along the surface front to back (at x 0), so
# the front roll is not stretched
_ys = [-2.1 + i * 0.02 for i in range(231)]
_s = [0.0]
for y0, y1 in zip(_ys, _ys[1:]):
    _s.append(_s[-1] + math.hypot(y1 - y0, H(0.0, y1) - H(0.0, y0)))
Y_SEEN = (-1.9, 2.3)


def _arc(y):
    i = max(0, min(len(_ys) - 2, int((y - _ys[0]) / 0.02)))
    t = (y - _ys[i]) / 0.02
    return _s[i] + (_s[i + 1] - _s[i]) * max(0.0, min(1.0, t))


_s0, _s1 = _arc(Y_SEEN[0]), _arc(Y_SEEN[1])


def _u(x):
    ax = abs(x)
    k = 0.94 * min(ax, DESK_U_HALF) / DESK_U_HALF + 0.06 * max(0.0, min(1.0, (ax - DESK_U_HALF) / (7.0 - DESK_U_HALF)))
    return 0.5 + 0.5 * math.copysign(k, x) * 0.998


me = body.data
uv = me.uv_layers.active.data if me.uv_layers else me.uv_layers.new().data
for p in me.polygons:
    floor = p.normal.z < -0.7  # the underside: one line on the bottom edge
    for i in p.loop_indices:
        v = me.vertices[me.loops[i].vertex_index].co
        if floor:
            uv[i].uv = (_u(v.x), 1.0 - DESK_V + 0.002)
            continue
        if v.z < -1.3:  # under the desk and the foot of the walls: squeezed onto the bottom edge, no area
            uv[i].uv = (_u(v.x), (1.0 - DESK_V + 0.002) if v.y < 0.2 else 0.998)  # front foot: bottom edge; back: top
            continue
        t = (max(_s0, min(_s1, _arc(v.y))) - _s0) / (_s1 - _s0)
        uv[i].uv = (_u(v.x), 1.0 - DESK_V + 0.004 + t * (DESK_V - 0.008))

img = bpy.data.images.new("console_v4_atlas", ATLAS_SIZE, ATLAS_SIZE, alpha=False)
img.generated_color = (0.3, 0.22, 0.14, 1)
for mat in M.values():
    nt = mat.node_tree
    node = nt.nodes.new("ShaderNodeTexImage")
    node.name = "BakeTarget"
    node.image = img
    for n in nt.nodes:
        n.select = False
    node.select = True
    nt.nodes.active = node


def bake_world():
    w = bpy.data.worlds.new("bake_sky")
    scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    mp = nt.nodes.new("ShaderNodeMapRange")
    mp.inputs["From Min"].default_value = -1.0
    mp.inputs["From Max"].default_value = 1.0
    nt.links.new(sep.outputs["Z"], mp.inputs["Value"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].color = (0.02, 0.015, 0.01, 1)
    els[1].color = (0.55, 0.5, 0.48, 1)  # a cool dim sky overhead (space), the warm key comes from the sun
    e = els.new(0.55)
    e.color = (0.2, 0.15, 0.1, 1)
    nt.links.new(mp.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.35


if BAKE:
    scene.render.engine = "CYCLES"
    scene.cycles.samples = SAMPLES
    scene.cycles.device = "CPU"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        scene.cycles.device = "GPU"
    except Exception as ex:
        print("no GPU bake:", ex)
    bake_world()
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = 5.0
    sun_data.angle = math.radians(5)
    sun_data.color = (1.0, 0.86, 0.66)
    sun = bpy.data.objects.new("BakeSun", sun_data)
    coll.objects.link(sun)
    L = Vector((-0.72, -0.3, 0.85)).normalized()  # from the upper left, a little in front: long shadows to the right
    sun.rotation_euler = L.to_track_quat("Z", "Y").to_euler()

    def joined(group, name):
        bpy.ops.object.select_all(action="DESELECT")
        for o in group:
            o.select_set(True)
        bpy.context.view_layer.objects.active = group[0]
        bpy.ops.object.duplicate()
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = name
        return ob

    screen.hide_render = True
    for o in every:  # low-poly, smooth-shaded: without these the sun's shadow edge breaks into triangle facets
        o.cycles.shadow_terminator_geometry_offset = 0.6
        o.cycles.shadow_terminator_offset = 0.15
    js, jp, jb = joined(static, "BakeStatic"), joined(parts, "BakeParts"), joined(blanks, "BakeBlanks")
    for o in every:
        o.hide_render = True
    # the desk with the controls standing on it (their shadows land on it); the controls on the desk; the covers alone
    for k, (g, shown) in enumerate(((js, (jp,)), (jp, (js,)), (jb, (js,)))):
        for o in (js, jp, jb):
            o.hide_render = not (o is g or o in shown)
        _active(g)
        print("BAKE", g.name, flush=True)
        bpy.ops.object.bake(type="COMBINED", pass_filter={"DIRECT", "INDIRECT", "DIFFUSE", "GLOSSY", "EMIT"},
                            use_clear=(k == 0), margin=4)
    os.makedirs(os.path.dirname(ATLAS), exist_ok=True)
    img.filepath_raw = ATLAS
    img.file_format = "PNG"
    img.save()
    for o in (js, jp, jb):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.objects.remove(sun, do_unlink=True)
    for o in every + [screen]:
        o.hide_render = False
    print("baked", ATLAS)

# ---------------------------------------------------------------- the glb

final = {}
for name in ("ceramic", "bronze"):
    fm = bpy.data.materials.new(name + "_out")
    fm.use_nodes = True
    bsdf = next(n for n in fm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    if os.path.exists(ATLAS):
        tex = fm.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(ATLAS, check_existing=True)
        fm.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    final[name] = fm
for o in every:
    me = o.data
    keys = [m.name for m in me.materials]
    o["bake_materials"] = ",".join(keys)
    idx = [1 if k in BRONZE_KEYS else 0 for k in keys]
    for p in me.polygons:
        p.material_index = idx[p.material_index] if p.material_index < len(idx) else 0
    me.materials.clear()
    me.materials.append(final["ceramic"])
    me.materials.append(final["bronze"])
for m in M.values():
    m.use_fake_user = True
M["ceramic"].name = "bake_ceramic"
M["bronze"].name = "bake_bronze"
final["ceramic"].name = "ceramic"
final["bronze"].name = "bronze"

os.makedirs(os.path.dirname(GLB), exist_ok=True)
os.makedirs(os.path.dirname(BLEND), exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", export_materials="EXPORT", export_image_format="NONE",
                          export_apply=True, export_yup=True, use_selection=False, export_cameras=True,
                          export_lights=False)
bpy.ops.wm.save_as_mainfile(filepath=BLEND)
tris = 0
for o in every + [screen]:
    o.data.calc_loop_triangles()
    tris += len(o.data.loop_triangles)
print("CONSOLE CAM_PITCH=%s CAM_DIST=%s CAM_FRAME=%s CAM_ASPECT=%.4f lens=%.2f RADAR_R=%s" %
      (CAM_PITCH, CAM_DIST, CAM_FRAME, CAM_ASPECT, cam_data.lens, RADAR_R))
print("triangles", tris, "objects", len(every) + 1)

# ---------------------------------------------------------------- pictures: through the game's camera, and round it
if LOOK:
    os.makedirs(LOOK, exist_ok=True)
    look = bpy.data.materials.new("look")
    look.use_nodes = True
    nt = look.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    outn = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(ATLAS, check_existing=True)
    nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], outn.inputs["Surface"])
    look.use_backface_culling = True
    for o in every:
        for i in range(len(o.data.materials)):
            o.data.materials[i] = look
    scr = bpy.data.materials.new("look_screen")
    scr.use_backface_culling = True
    scr.use_nodes = True
    next(n for n in scr.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.01, 0.02, 0.02, 1)
    screen.data.materials[0] = scr
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.view_settings.view_transform = "Standard"  # as the game shows the atlas: straight, no film curve
    w = bpy.data.worlds.new("look_bg")
    w.use_nodes = True
    next(n for n in w.node_tree.nodes if n.type == "BACKGROUND").inputs["Color"].default_value = (0.25, 0.1, 0.3, 1)
    scene.world = w
    scene.render.filepath = os.path.join(LOOK, "console_v4_game.png")
    bpy.ops.render.render(write_still=True)
    view = bpy.data.objects.new("view", bpy.data.cameras.new("view"))
    coll.objects.link(view)
    scene.camera = view
    scene.render.resolution_x, scene.render.resolution_y = 1400, 700
    target = Vector((0, 0.4, 0.2))
    for nm, at in (("left", (-11, -8, 5)), ("right", (11, -8, 5)), ("top", (0, -2, 16)), ("back", (0, 15, 4)),
                   ("below", (0, -10, -5)), ("low", (0, -14, 0.6))):
        view.location = at
        view.rotation_euler = (target - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        view.data.lens = 40
        scene.render.filepath = os.path.join(LOOK, "console_v4_%s.png" % nm)
        bpy.ops.render.render(write_still=True)
    print("LOOK", LOOK)
