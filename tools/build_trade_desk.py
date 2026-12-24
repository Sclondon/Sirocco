"""Builds the trade desk: the lower part of the port's trade screen as one physical desk seen from the pilot's seat, in
the flight console's family (the user, 2026-12-23: "The trade panel should be in the 3d model style of the controls. The
buttons on the bottom should be rounded like so, the trade button being in the center"; then "The 3d spice gauge
should go here"). Same materials, light and bake as the console (tools/build_console_v4.py, af50922ea7bbf7e3d's) and
the notice projector (tools/build_projector.py, whose material and mesh helpers this copies), drawn in the game by the
console's one unshaded shader (shaders/console.gdshader) through orthographic cameras the game sets up.

    blender -b --factory-startup --python tools/build_trade_desk.py [-- --no-bake] [--samples N] [--look <dir>]

Writes assets/models/trade_desk.glb, assets/console/trade_desk_atlas.png and art/console/trade_desk.blend.

Laid out as the screen is, so the game places it with no guessing: 1 m = 100 UI units, 7.2 m across (a portrait
screen's 720 units), X across and Z up from the screen's foot (glTF: X, Y), the viewer toward -Y (glTF +Z).
From the foot up: the three rounded keys (KeyYard left, KeyTrade in the middle and largest, a broad hump, KeyShips
right) in dark wells with bronze trims, on the ceramic Face; behind the trade key's hump the spice globe's bronze Collar
(the globe itself is FuelBubble, drawn in 2D: GLOBE_C, GLOBE_R) and two Claws over its shoulders; the money and hold
glasses either side of it (GlassMoney, GlassHold); the Lip with twelve card lamps (Lamp00-11 in bronze cups) and the
round KeySets and KeySort at its ends; the tray behind the hand: a dark felt Bed, side Posts and the arched Rim with
a bronze trim. KeyLeave and KeyAccept, the deal row's round keys, are modelled away from the rest (DEAL_C): the game
shows each in its own little view where the deal row is.
Materials in the glb: "ceramic", "bronze", "glass", "felt" (one atlas).
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
GLB = os.path.join(ROOT, "assets", "models", "projector.glb")
ATLAS = os.path.join(ROOT, "assets", "console", "projector_atlas.png")
BLEND = os.path.join(ROOT, "art", "console", "projector.blend")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
BAKE = "--no-bake" not in ARGS
SAMPLES = int(ARGS[ARGS.index("--samples") + 1]) if "--samples" in ARGS else 64
LOOK = ARGS[ARGS.index("--look") + 1] if "--look" in ARGS else ""
ATLAS_SIZE = 256

# the view (shared with the game: the camera is in the glb)
LOOK_UP = 12.0       # degrees the camera looks up at it
CAM_DIST = 8.0
CAM_AT = (0.0, 0.0, 0.12)
FRAME = 2.1          # metres across at CAM_AT's distance
ASPECT = 2.0         # width over height (the game reads it from the camera)
POD_X = 1.45         # the pod is this much wider than deep

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
coll = scene.collection


# ---------------------------------------------------------------- materials (as the console's, for the bake only)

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


def _noise(nt, scale, detail, lo, hi):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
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
    r = nt.nodes.new("ShaderNodeMapRange")
    r.inputs["From Max"].default_value = 0.45
    r.clamp = True
    nt.links.new(inv.outputs[0], r.inputs["Value"])
    return r.outputs["Result"]


def surface(name, base, worn=None, grime=None, metal=0.0, rough=0.6, noise=6.0, edge_w=0.03, cavity=0.35):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if metal == 0.0:
        b.inputs["Specular IOR Level"].default_value = 0.12
    col = _mix(nt, base, tuple(c * 0.82 for c in base), _noise(nt, noise * 3, 6, 0.3, 0.7))
    if grime:
        col = _mix(nt, col, grime, _cavity(nt, cavity))
    if worn:
        col = _mix(nt, col, worn, _edges(nt, edge_w))
    nt.links.new(col, b.inputs["Base Color"])
    return mat


# the console's own numbers (build_console_v4.py M), edge wear scaled to this smaller piece
M = {
    "ceramic": surface("ceramic", (0.74, 0.59, 0.39), worn=(0.36, 0.23, 0.12), grime=(0.16, 0.09, 0.04),
                       rough=0.7, noise=2.5, edge_w=0.04, cavity=0.45),
    "ceramic_d": surface("ceramic_d", (0.13, 0.085, 0.05), grime=(0.03, 0.02, 0.012), rough=0.85, noise=5.0),
    "bronze": surface("bronze", (0.38, 0.22, 0.095), worn=(0.80, 0.55, 0.29), grime=(0.03, 0.02, 0.012), metal=1.0,
                      rough=0.3, noise=8.0, edge_w=0.015, cavity=0.08),
    "glass_d": surface("glass_d", (0.01, 0.009, 0.008), rough=0.15, noise=12.0),
    # the tray's bed: a deep dark felt, so the cards read on it
    "felt": surface("felt", (0.045, 0.03, 0.03), grime=(0.015, 0.01, 0.01), rough=0.95, noise=40.0, cavity=0.2),
    # polished bezels round the keys (the flight desk's key rims)
    "bronze_p": surface("bronze_p", (0.6, 0.4, 0.18), worn=(0.92, 0.7, 0.42), grime=(0.05, 0.03, 0.015), metal=1.0,
                        rough=0.2, noise=8.0, edge_w=0.012, cavity=0.05),
}
BRONZE_KEYS = {"bronze", "glass_d"}
_mi = {}


# ---------------------------------------------------------------- geometry (closed, wound outward)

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


def revolve(bm, prof, seg, M_, key, sx=1.0):
    """About the frame's Z: prof [(r, z)] from tip (r 0) to tip (r 0); sx stretches it along X."""
    rings = []
    for r, z in prof:
        if r < 1e-7:
            rings.append([bm.verts.new(M_ @ Vector((0, 0, z)))])
        else:
            rings.append([bm.verts.new(M_ @ Vector((sx * r * math.cos(2 * math.pi * i / seg), r * math.sin(2 * math.pi * i / seg), z)))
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


def prism(bm, M_, poly, w0, w1, key):
    a = [bm.verts.new(M_ @ Vector((u, v, w0))) for u, v in poly]
    b = [bm.verts.new(M_ @ Vector((u, v, w1))) for u, v in poly]
    caps = [bm.faces.new(list(reversed(a))), bm.faces.new(b)]
    n = len(poly)
    sides = [bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for i in range(n)]
    res = bmesh.ops.triangulate(bm, faces=caps, quad_method="BEAUTY", ngon_method="EAR_CLIP")
    fs = list(res["faces"]) + sides
    tag(fs, key)
    outward(bm, fs)
    return fs


def blob(hu, hv, n=4.0, count=24):
    pts = []
    for i in range(count):
        t = 2 * math.pi * i / count
        c, s = math.cos(t), math.sin(t)
        pts.append((hu * math.copysign(abs(c) ** (2 / n), c), hv * math.copysign(abs(s) ** (2 / n), s)))
    return pts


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
    return ob


def bevel(ob, width, segments=2, angle=35.0):
    mod = ob.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="bevel")



# ================================================================ the trade desk
# Paths and numbers for this model (the block above is build_projector.py's: the console's materials and helpers)
GLB = os.path.join(ROOT, "assets", "models", "trade_desk.glb")
ATLAS = os.path.join(ROOT, "assets", "console", "trade_desk_atlas.png")
BLEND = os.path.join(ROOT, "art", "console", "trade_desk.blend")
ATLAS_SIZE = 1024

W = 7.2          # metres across = 720 UI units (a portrait screen's width): 1 m = 100 units
MID = W / 2
LIP_LO, LIP_HI = 2.05, 2.4    # the tray's front lip (the card lamps); the hand's feet stand on LIP_HI
ARCH_SIDE, ARCH_TOP = 4.40, 5.20  # the tray's top edge (its arch's underside) at the sides and the middle
RIM = 0.09       # the arch: one bronze rail (the coordinator: "a clean single bronze rim with the felt behind")
POST = 0.2       # the tray's side posts
# the spice globe (FuelBubble, drawn in 2D over the picture): as large as the user drew it (~125 px of 390), its top
# just under the lip, its upper ~40% over the trade key (the user drew the key as the big hump: it comes first)
GLOBE_C, GLOBE_R = (MID, 0.97), 1.0
DOME_RX, DOME_RY, DOME_V = 1.65, 0.5, 0.6  # the trade key: a full domed hump (top ~1.1 m, ~y 578 of 638), base at the foot
BASE = 0.1
GAP = 0.12       # between keys
PANEL_W = 0.3    # the desk's face stands this far toward the viewer
KEY_W = 0.16     # a key's height over its well
LAMPS = 12
SETS_C = (0.42, 2.22)  # the sets and sort keys at the lip's ends (mirrored)
KEY_R = 0.3
# the crest (the user, 2026-12-23: "There should be a spinning coin here in the center under the deal value, and slightly
# under that should be your money"): a round dark glass in a polished bronze ring, centred on the arch's rail at the
# middle, the rail running into the ring from either side; the coin and the money are drawn over it in 2D
CREST_R = 0.44   # the glass's radius (the ring stands CREST_RING past it)
CREST_RING = 0.06
DEAL_C = {"KeyLeave": (0.65, 6.24, 0.44), "KeyAccept": (6.55, 6.24, 0.52)}  # (only their own views: placed in the game)

# Blender: u across (X), v up (Z), w toward the viewer (-Y)
F = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def at(u, v, w=0.0):
    return F @ Matrix.Translation((u, v, w))


def chaikin(pts, n=2, closed=True):
    for _ in range(n):
        out = []
        m = len(pts)
        for i in range(m if closed else m - 1):
            a, b = Vector(pts[i]), Vector(pts[(i + 1) % m])
            out += [tuple(a * 0.75 + b * 0.25), tuple(a * 0.25 + b * 0.75)]
        pts = out
    return pts


def offset(pts, d):
    """The closed polygon (counter-clockwise) moved out by d."""
    n = len(pts)
    out = []
    for i in range(n):
        p0, p1, p2 = Vector(pts[i - 1]), Vector(pts[i]), Vector(pts[(i + 1) % n])
        t = ((p1 - p0).normalized() + (p2 - p1).normalized()).normalized()
        nrm = Vector((t.y, -t.x))
        out.append(tuple(p1 + nrm * d))
    return out


def ccw(pts):
    a = sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))
    return pts if a > 0 else list(reversed(pts))


def dome_v(x, g=0.0):
    """The trade key's top edge (grown by g) at x, or None past its sides."""
    dx = (x - MID) / (DOME_RX + g)
    if abs(dx) >= 1.0:
        return None
    return DOME_V + (DOME_RY + g) * math.sqrt(1 - dx * dx)


def trade_outline(g=0.0):
    pts = [(MID - DOME_RX - g, -0.12 - g)]  # (down past the screen's foot: the globe never shows under it)
    for i in range(33):
        a = math.pi * (1 - i / 32)
        pts.append((MID + (DOME_RX + g) * math.cos(a), DOME_V + (DOME_RY + g) * math.sin(a)))
    pts.append((MID + DOME_RX + g, -0.12 - g))
    return ccw(chaikin(pts, 2))


def side_outline(s, g=0.0):
    """The left (s -1) or right (+1) key: from the screen's edge to the trade key, its top sloping down to it."""
    gg = GAP - g
    inner = []
    for i in range(7):  # up the offset dome from its foot to 150 degrees round
        a = math.pi - math.radians(30) * i / 6
        inner.append((MID + (DOME_RX + gg) * math.cos(a), DOME_V + (DOME_RY + gg) * math.sin(a)))
    foot = (MID - DOME_RX - gg, BASE - g)
    edge = 0.12 - g
    top0 = (edge, 1.55 + g)
    c = (1.45, 1.52 + g)
    top = []
    p_end = Vector(inner[-1])
    for i in range(1, 12):
        t = i / 12
        q = (1 - t) ** 2 * Vector(top0) + 2 * (1 - t) * t * Vector(c) + t * t * p_end
        top.append(tuple(q))
    pts = [(edge, BASE - g), foot] + inner[::-1][:-1] + [tuple(p_end)]
    pts = [(edge, BASE - g), foot] + inner + list(reversed(top)) + [top0]
    # mirror for the right
    if s > 0:
        pts = [(W - x, y) for x, y in pts]
    return ccw(chaikin(pts, 2))


def round_outline(c, r, n=40):
    return [(c[0] + r * math.cos(2 * math.pi * i / n), c[1] + r * math.sin(2 * math.pi * i / n)) for i in range(n)]


def arch_v(x):
    dx = (x - MID) / MID
    return ARCH_SIDE + (ARCH_TOP - ARCH_SIDE) * max(0.0, math.cos(dx * math.pi / 2)) ** 0.7


root = bpy.data.objects.new("TradeDesk", None)
coll.objects.link(root)
I = Matrix.Identity(4)


def sweep_open(bm, pts, prof, key, w0=0.0):
    """A closed profile [(d out, w)] carried along an open polyline in the face's plane (ends capped)."""
    rings = []
    n = len(pts)
    for i in range(n):
        p0, p1 = Vector(pts[max(i - 1, 0)]), Vector(pts[min(i + 1, n - 1)])
        t = (p1 - p0).normalized()
        out = Vector((t.y, -t.x))
        rings.append([bm.verts.new(F @ Vector((pts[i][0] + out.x * d, pts[i][1] + out.y * d, w0 + w))) for d, w in prof])
    m = len(prof)
    fs = []
    for i in range(n - 1):
        a, b = rings[i], rings[i + 1]
        for j in range(m):
            fs.append(bm.faces.new((a[j], b[j], b[(j + 1) % m], a[(j + 1) % m])))
    fs.append(bm.faces.new(list(reversed(rings[0]))))
    fs.append(bm.faces.new(rings[-1]))
    tag(fs, key)
    bmesh.ops.recalc_face_normals(bm, faces=fs)  # (the caps and the sides agree, whichever way the profile runs)
    outward(bm, fs)
    return fs


# ---- the desk's face: ceramic from the screen's foot to the lip, the lip, the tray behind the hand
FACE = [(0.0, -0.05), (W, -0.05), (W, LIP_LO), (0.0, LIP_LO)]
face = make("Face", lambda bm: prism(bm, F, FACE, 0.0, PANEL_W, "ceramic"), root)
bevel(face, 0.03, 2, 35)


def _lip(bm):
    prism(bm, F, [(0.0, LIP_LO), (W, LIP_LO), (W, LIP_HI), (0.0, LIP_HI)], 0.0, PANEL_W + 0.14, "ceramic")
    # a bronze bead along its top and its foot, between the round keys' sockets (so a put-away key's cap lies level)
    x0 = SETS_C[0] + KEY_R + 0.06
    for v in (LIP_HI - 0.035, LIP_LO + 0.03):
        sweep_open(bm, [(x0, v), (W - x0, v)], [(-0.025, 0.0), (0.025, 0.0), (0.02, 0.03), (0.0, 0.04), (-0.02, 0.03)],
                   "bronze", PANEL_W + 0.14)


lip = make("Lip", _lip, root)
bevel(lip, 0.02, 2, 35)


# the card lamps: a row of small glass beads in bronze cups along the lip
def lamp_x(i):
    return MID + (i - (LAMPS - 1) / 2) * 0.36


LAMP_V = (LIP_LO + LIP_HI) / 2
for i in range(LAMPS):
    x = lamp_x(i)
    make("Cup%02d" % i, lambda bm, x=x: revolve(bm, [(0, PANEL_W + 0.14), (0.085, PANEL_W + 0.14), (0.085, PANEL_W + 0.17),
                                                     (0.065, PANEL_W + 0.19), (0, PANEL_W + 0.19)], 20, at(x, LAMP_V), "bronze"),
         root)
    make("Lamp%02d" % i, lambda bm, x=x: revolve(bm, [(0, PANEL_W + 0.17), (0.058, PANEL_W + 0.17), (0.05, PANEL_W + 0.2),
                                                      (0.03, PANEL_W + 0.225), (0, PANEL_W + 0.232)], 16, at(x, LAMP_V),
                                                 "glass_d"), root)


# the tray: a dark felt bed, ceramic posts at the sides, an arched band over it with a bronze trim
def _bed(bm):
    poly = [(0.0, LIP_HI - 0.05)]
    for i in range(41):
        x = W * i / 40
        poly.append((x, arch_v(x) + 0.02))
    poly = [(0.0, LIP_HI - 0.05), (W, LIP_HI - 0.05)] + list(reversed(poly[1:]))
    prism(bm, F, ccw(poly), -0.05, 0.02, "felt")


make("Bed", _bed, root)


def _posts(bm):
    for x0 in (0.0, W - POST):
        poly = [(x0, LIP_HI - 0.02), (x0 + POST, LIP_HI - 0.02), (x0 + POST, ARCH_SIDE + 0.05), (x0, ARCH_SIDE + 0.05)]
        prism(bm, F, poly, 0.0, PANEL_W, "ceramic")


posts = make("Posts", _posts, root)
bevel(posts, 0.03, 2, 35)


CREST_C = (MID, ARCH_TOP + RIM * 0.5)
RAIL = [(-RIM * 0.5, 0.0), (RIM * 0.5, 0.0), (RIM * 0.45, 0.06), (RIM * 0.2, 0.1), (-RIM * 0.2, 0.1), (-RIM * 0.45, 0.06)]


def _rim(bm):
    # one rounded bronze rail along the arch, nothing else on it (the felt shows right up to it), in two halves that run
    # into the crest's ring (their ends tucked under it)
    pts = [(W * i / 120, arch_v(W * i / 120) + RIM * 0.5) for i in range(121)]
    cut = CREST_R + CREST_RING * 0.5
    left = [p for p in pts if p[0] < MID and math.hypot(p[0] - CREST_C[0], p[1] - CREST_C[1]) > cut]
    right = [p for p in pts if p[0] > MID and math.hypot(p[0] - CREST_C[0], p[1] - CREST_C[1]) > cut]
    sweep_open(bm, left, RAIL, "bronze_p", PANEL_W - 0.06)
    sweep_open(bm, right, RAIL, "bronze_p", PANEL_W - 0.06)


rim = make("Rim", _rim, root)


# the crest: dark glass domed a little, in a polished bronze ring a touch prouder than the rail
def _crest(bm):
    w0 = PANEL_W - 0.07
    r = CREST_R
    revolve(bm, [(0, w0), (r, w0), (r, w0 + 0.05), (r * 0.8, w0 + 0.085), (r * 0.4, w0 + 0.1), (0, w0 + 0.105)], 48,
            at(*CREST_C), "glass_d")


def _crest_ring(bm):
    rr = CREST_R + CREST_RING * 0.5
    loop = [(rr * math.cos(2 * math.pi * i / 48), rr * math.sin(2 * math.pi * i / 48)) for i in range(48)]
    ring_sweep(bm, at(*CREST_C, PANEL_W - 0.08), loop, [(-CREST_RING * 0.5, 0.0), (CREST_RING * 0.5, 0.0), (CREST_RING * 0.5, 0.1),
                                                       (CREST_RING * 0.15, 0.15), (-CREST_RING * 0.3, 0.14), (-CREST_RING * 0.5, 0.09)],
               "bronze_p")


make("Crest", _crest, root)
make("CrestRing", _crest_ring, root)


# ---- the keys, as the flight desk's under the radar: a dark recess, a polished bronze bezel, a domed bronze key whose
# face reads dark (the teal symbol is drawn over it in 2D)
def _wells(bm):
    for o in (trade_outline(GAP * 0.5), side_outline(-1, GAP * 0.4), side_outline(1, GAP * 0.4)):
        prism(bm, F, o, PANEL_W - 0.01, PANEL_W + 0.012, "ceramic_d")
    for c in (SETS_C, (W - SETS_C[0], SETS_C[1])):
        prism(bm, F, round_outline(c, KEY_R + 0.05), PANEL_W + 0.13, PANEL_W + 0.152, "ceramic_d")


make("Wells", _wells, root)

BEZEL = [(-0.03, 0.0), (0.05, 0.0), (0.05, 0.05), (0.025, 0.085), (-0.01, 0.075), (-0.03, 0.04)]


def _trims(bm):
    for o in (side_outline(-1, GAP * 0.4 + 0.03), side_outline(1, GAP * 0.4 + 0.03)):
        ring_sweep(bm, F @ Matrix.Translation((0, 0, PANEL_W)), o[::2], BEZEL, "bronze_p")


trims = make("Trims", _trims, root)


def loft(bm, outline, prof, key):
    """A closed outline lofted through [(d out, w)] rings (offset), bottom and top capped: a domed key cap."""
    rings = [[bm.verts.new(F @ Vector((u, v, w))) for u, v in offset(outline, d)] for d, w in prof]
    n = len(outline)
    fs = []
    for a, b in zip(rings, rings[1:]):
        fs += [bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for i in range(n)]
    caps = [bm.faces.new(list(reversed(rings[0]))), bm.faces.new(rings[-1])]
    res = bmesh.ops.triangulate(bm, faces=caps, quad_method="BEAUTY", ngon_method="EAR_CLIP")
    fs += list(res["faces"])
    tag(fs, key)
    outward(bm, fs)
    return fs


CAP = [(-0.03, 0.0), (-0.03, 0.08), (-0.05, 0.12), (-0.085, 0.15), (-0.12, 0.165)]


def keycap(name, outline, w0):
    ob = make(name, lambda bm: loft(bm, outline, [(d, w0 + w) for d, w in CAP], "bronze"), root)
    bevel(ob, 0.012, 1, 40)
    return ob


keycap("KeyYard", side_outline(-1), PANEL_W)
keycap("KeyShips", side_outline(1), PANEL_W)
keycap("KeyTrade", trade_outline(), PANEL_W)
# the trade key's bezel (in front of the globe: drawn in the front view with the key)
make("TradeTrim", lambda bm: ring_sweep(bm, F @ Matrix.Translation((0, 0, PANEL_W)), trade_outline(GAP * 0.5 + 0.03)[::2],
                                        BEZEL, "bronze_p"), root)


def round_key(name, c, r, w0):
    """Dark glass domed in a polished bronze ring (sets, sort, leave and accept alike)."""
    prof = [(0, w0), (r, w0), (r, w0 + 0.08), (r * 0.85, w0 + 0.13), (r * 0.5, w0 + 0.16), (0, w0 + 0.17)]
    make(name, lambda bm: revolve(bm, prof, 40, at(c[0], c[1]), "glass_d"), root)

    def br(bm):
        loop = [((r + 0.04) * math.cos(2 * math.pi * i / 40), (r + 0.04) * math.sin(2 * math.pi * i / 40)) for i in range(40)]
        ring_sweep(bm, at(c[0], c[1], w0 - 0.01), loop, [(-0.045, 0.0), (0.045, 0.0), (0.045, 0.08), (0.015, 0.12),
                                                         (-0.025, 0.11), (-0.045, 0.07)], "bronze_p")
    make(name + "Ring", br, root)


round_key("KeySets", SETS_C, KEY_R, PANEL_W + 0.152)
round_key("KeySort", (W - SETS_C[0], SETS_C[1]), KEY_R, PANEL_W + 0.152)


# the lip's round keys put away (the game's key_bare on pages they don't serve): a plain ceramic cap over the socket,
# about level with the lip, with a thin bronze seam round it. Hidden in the game until then; baked off to the side,
# away from the key's dome over it (CAP_AWAY), so its paint is the lip's own light.
CAPS = []


def lip_cap(name, c):
    r = KEY_R + 0.05
    CAPS.append(make(name + "Cap", lambda bm: prism(bm, F, round_outline(c, r, 48), PANEL_W + 0.13, PANEL_W + 0.156,
                                                     "ceramic"), root))
    CAPS.append(make(name + "Seam", lambda bm: ring_sweep(bm, F @ Matrix.Translation((0, 0, PANEL_W + 0.156)),
                                                           round_outline(c, r, 48),
                                                           [(-0.012, -0.004), (0.012, -0.004), (0.01, 0.006), (-0.01, 0.006)],
                                                           "bronze"), root))


lip_cap("KeySets", SETS_C)
lip_cap("KeySort", (W - SETS_C[0], SETS_C[1]))
CAP_AWAY = Vector((60.0, 0.0, 0.0))
for nm, (x, v, r) in DEAL_C.items():
    round_key(nm, (x, v), r, 0.0)


# ---- the globe's seat: a bronze collar round it behind the trade key, two claws gripping its sides (front view)
def _collar(bm):
    loop = [(GLOBE_R * math.cos(2 * math.pi * i / 64), GLOBE_R * math.sin(2 * math.pi * i / 64)) for i in range(64)]
    ring_sweep(bm, at(*GLOBE_C, PANEL_W), loop, [(0.0, 0.0), (0.1, 0.0), (0.1, 0.06), (0.06, 0.12), (0.0, 0.1)], "bronze_p")
    loop2 = [((GLOBE_R + 0.13) * math.cos(2 * math.pi * i / 64), (GLOBE_R + 0.13) * math.sin(2 * math.pi * i / 64)) for i in range(64)]
    ring_sweep(bm, at(*GLOBE_C, PANEL_W), loop2, [(0.0, 0.0), (0.08, 0.0), (0.07, 0.05), (0.01, 0.06)], "ceramic_d")


collar = make("Collar", _collar, root)


def _claws(bm):
    for deg in (14, 166):
        a = math.radians(deg)
        base = Vector((GLOBE_C[0] + (GLOBE_R + 0.16) * math.cos(a), GLOBE_C[1] + (GLOBE_R + 0.16) * math.sin(a)))
        tip = Vector((GLOBE_C[0] + (GLOBE_R - 0.05) * math.cos(a), GLOBE_C[1] + (GLOBE_R - 0.05) * math.sin(a)))
        pts = [tuple(base.lerp(tip, t)) for t in (0.0, 0.35, 0.7, 1.0)]
        sweep_open(bm, pts, [(-0.06, 0.0), (0.06, 0.0), (0.04, 0.12), (0.0, 0.15), (-0.04, 0.12)], "bronze_p", PANEL_W + 0.05)


claws = make("Claws", _claws, root)
bevel(claws, 0.015, 1, 40)


# ---- the money glass, left of the globe: dark glass in a bronze bezel (the hold is the lip's lamps)
GLASS = {}  # (the money glass left of the globe went into the crest, 2026-12-23)
for nm, (x0, y0, x1, y1) in GLASS.items():
    blob_pts = [(c[0] + (x0 + x1) / 2, c[1] + (y0 + y1) / 2) for c in blob((x1 - x0) / 2, (y1 - y0) / 2, 6.0, 40)]
    make(nm, lambda bm, p=blob_pts: prism(bm, F, p, PANEL_W - 0.02, PANEL_W + 0.02, "glass_d"), root)
    make(nm + "Bezel", lambda bm, p=blob_pts: ring_sweep(bm, F @ Matrix.Translation((0, 0, PANEL_W)), p,
                                                         [(-0.01, 0.0), (0.05, 0.0), (0.045, 0.05), (0.0, 0.06), (-0.01, 0.04)],
                                                         "bronze_p"), root)

# carved lines on the face: one following each side key's top, a little above it
for s in (-1, 1):
    o = side_outline(s, GAP * 0.4 + 0.16)
    top = [p for p in o if p[1] > 0.7 and (p[0] < MID - DOME_RX if s < 0 else p[0] > MID + DOME_RX)]
    top.sort(key=lambda p: p[0])
    top = [p for p in top if p[1] > 0.95]
    if len(top) > 3:
        make("Carve%s" % ("L" if s < 0 else "R"), lambda bm, t=top: sweep_open(bm, t, [(-0.01, 0.0), (0.01, 0.0), (0.0, 0.008)],
                                                                              "ceramic_d", PANEL_W), root)

every = [o for o in bpy.data.objects if o.type == "MESH"]

# the layout for the game (scripts/ui/trade_desk.gd): outlines and places in metres, X across, Z up from the foot
import json
LAYOUT = os.path.join(ROOT, "assets", "models", "trade_desk.json")
with open(LAYOUT, "w") as fh:
    json.dump({"width": W, "lip": [LIP_LO, LIP_HI], "arch": [ARCH_SIDE, ARCH_TOP], "rim": RIM,
               "keys": {"KeyYard": side_outline(-1), "KeyTrade": trade_outline(), "KeyShips": side_outline(1)},
               "round": {"KeySets": [*SETS_C, KEY_R], "KeySort": [W - SETS_C[0], SETS_C[1], KEY_R],
                         **{k: list(v) for k, v in DEAL_C.items()}},
               "globe": [*GLOBE_C, GLOBE_R], "dome": [MID, DOME_V, DOME_RX, DOME_RY],
               "lamps": [[lamp_x(i), LAMP_V] for i in range(LAMPS)],
               "glass": {k: list(v) for k, v in GLASS.items()},
               "crest": [*CREST_C, CREST_R, CREST_RING]}, fh, indent=1)
print("layout", LAYOUT)


# ---------------------------------------------------------------- checks (closed pieces, wound outward)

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


bad = opened = 0
for ob in every:
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    seen = set()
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
        if any(not e.is_manifold for g in isl for e in g.edges):
            opened += 1
            print("CHECK open", ob.name)
        elif signed_volume(isl) < 0 or any(_same_way(e) for g in isl for e in g.edges):
            bad += 1
            print("CHECK inside-out", ob.name)
    bm.free()
print("INSIDE-OUT total", bad, "open", opened)

# ---------------------------------------------------------------- a camera for the look (the game makes its own)
cam_data = bpy.data.cameras.new("DeskEye")
cam_data.type = "ORTHO"
cam_data.ortho_scale = W
cam = bpy.data.objects.new("DeskEye", cam_data)
coll.objects.link(cam)
cam.location = (MID, -20.0, 2.7)
cam.rotation_euler = (math.radians(90), 0, 0)
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 720, 550

# ---------------------------------------------------------------- one atlas, baked as the console's
bpy.ops.object.select_all(action="DESELECT")
for o in every:
    o.select_set(True)
bpy.context.view_layer.objects.active = every[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.0, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
for o in every:  # faces turned from the viewer get little room
    uv = o.data.uv_layers.active.data
    mw = o.matrix_world
    for p in o.data.polygons:
        n = (mw.to_3x3() @ p.normal).normalized()
        if n.y > 0.3:
            cc = sum((uv[i].uv for i in p.loop_indices), Vector((0.0, 0.0))) / len(p.loop_indices)
            for i in p.loop_indices:
                uv[i].uv = cc + (uv[i].uv - cc) * 0.08
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
bpy.ops.object.mode_set(mode="OBJECT")

img = bpy.data.images.new("trade_desk_atlas", ATLAS_SIZE, ATLAS_SIZE, alpha=False)
img.generated_color = (0.3, 0.22, 0.14, 1)
for mat in M.values():
    nt = mat.node_tree
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = img
    for n in nt.nodes:
        n.select = False
    node.select = True
    nt.nodes.active = node

if BAKE:
    scene.render.engine = "CYCLES"
    scene.cycles.samples = SAMPLES
    scene.cycles.device = "CPU"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for dv in prefs.devices:
            dv.use = True
        scene.cycles.device = "GPU"
    except Exception as ex:
        print("no GPU bake:", ex)
    w = bpy.data.worlds.new("bake_sky")  # the console's sky: cool and dim overhead, warm low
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
    els[1].color = (0.55, 0.5, 0.48, 1)
    e = els.new(0.55)
    e.color = (0.2, 0.15, 0.1, 1)
    nt.links.new(mp.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.38
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = 2.4
    sun_data.angle = math.radians(5)
    sun_data.color = (1.0, 0.95, 0.88)
    sun = bpy.data.objects.new("BakeSun", sun_data)
    coll.objects.link(sun)
    L = Vector((-0.5, -0.78, 0.42)).normalized()  # from the upper left, mostly in front: the face is upright (the viewer at -Y)
    sun.rotation_euler = L.to_track_quat("Z", "Y").to_euler()
    for o in every:
        o.cycles.shadow_terminator_geometry_offset = 0.6
        o.cycles.shadow_terminator_offset = 0.15
    bpy.ops.object.select_all(action="DESELECT")
    for o in every:
        o.select_set(True)
    bpy.context.view_layer.objects.active = every[0]
    print("BAKE", flush=True)
    for o in CAPS:
        o.location += CAP_AWAY
    bpy.ops.object.bake(type="COMBINED", pass_filter={"DIRECT", "INDIRECT", "DIFFUSE", "GLOSSY", "EMIT"},
                        use_clear=True, margin=4)
    for o in CAPS:
        o.location -= CAP_AWAY
    os.makedirs(os.path.dirname(ATLAS), exist_ok=True)
    img.filepath_raw = ATLAS
    img.file_format = "PNG"
    img.save()
    bpy.data.objects.remove(sun, do_unlink=True)
    print("baked", ATLAS)

# ---------------------------------------------------------------- the glb: four materials on one atlas (the game sets shine by name)
GROUP = {"ceramic": "ceramic", "ceramic_d": "ceramic", "bronze": "bronze", "bronze_p": "bronze", "glass_d": "glass", "felt": "felt"}
final = {}
for name in ("ceramic", "bronze", "glass", "felt"):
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
    keys = [GROUP[m.name] for m in me.materials]
    order = sorted(set(keys))
    for p in me.polygons:
        p.material_index = order.index(keys[p.material_index])
    me.materials.clear()
    for k in order:
        me.materials.append(final[k])
for m in M.values():
    m.use_fake_user = True
    m.name = "bake_" + m.name
for k, fm in final.items():
    fm.name = k
os.makedirs(os.path.dirname(GLB), exist_ok=True)
os.makedirs(os.path.dirname(BLEND), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", export_materials="EXPORT", export_image_format="NONE",
                          export_apply=True, export_yup=True, use_selection=False, export_cameras=False, export_lights=False)
bpy.ops.wm.save_as_mainfile(filepath=BLEND)
tris = 0
for o in every:
    o.data.calc_loop_triangles()
    tris += len(o.data.loop_triangles)
print("DESK triangles", tris)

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
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.view_settings.view_transform = "Standard"
    wl = bpy.data.worlds.new("look_bg")
    wl.use_nodes = True
    next(n for n in wl.node_tree.nodes if n.type == "BACKGROUND").inputs["Color"].default_value = (0.25, 0.1, 0.3, 1)
    scene.world = wl
    scene.render.filepath = os.path.join(LOOK, "desk_front.png")
    bpy.ops.render.render(write_still=True)
    cam_data.type = "PERSP"
    cam_data.lens = 35
    for nm, loc in (("left", (-4, -6, 4)), ("right", (11, -6, 4)), ("above", (MID, -4, 10)), ("below", (MID, -6, -3))):
        cam.location = loc
        cam.rotation_euler = (Vector((MID, 0, 2.5)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(LOOK, "desk_%s.png" % nm)
        bpy.ops.render.render(write_still=True)
    print("LOOK", LOOK)
