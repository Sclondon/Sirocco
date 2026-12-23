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

v5 (the coordinator, 2026-12-23: the v4 body "looks like melted sand or dough"): three crisp cast shelves (Helm, Mid,
Rack: closed slabs over rounded plans, broad nearly flat tops rising toward the back, a firm bevel, narrow dark seams
between them, the middle a step lower and jutting forward, a dark drop under each front lip); wells cut by booleans,
wear in the texture only. Lighter cream ceramic with brown in the creases, near-neutral light. Rockers stacked beside
the stick, Chart and View on the middle's front; the rack in order launch, lever (tall T in its channel, lamps on its
outer side), fire biggest. Collar lamps in three groups of four, each with its symbol.
Second pass (the user: "The buttons are too cramped", "the shoot button doesnt look like a shoot button now", "The
layer switch icons should just be simple carots"): controls spread to the sides and front (stick back left, the layer
pair side by side in front of its bowl, map and ship keys wider apart, a smaller radar; on the right fire alone at the
front, launch behind it, lever at the outer edge with its lamps inside); fire a big domed red button in a heavy bronze
ring with a crosshair in relief (FireGlow the dome, FireCross); one raised caret per layer key; no hull lamp (fire is
the only red thing; the collar's hull lamps warn); the bake darker (ceramic ~75% bright, bronze 25-40%), chipped
edges and two carved lines round each side shelf. SideL and SideR hold everything left and right of the centre shelf.
Held sideways the game cuts the upright view at the seams (tools/console_v4_look.gd): helm to the left corner, rack
to the right, the centre in the middle, the view open between.

Blender: Z up, the viewer toward -Y. The shelves' tops are H(x, y) (flat planes, a step for the middle); controls stand on them along the normal. The camera the game draws it with is in the glb: ConsoleEye (looking down CAM_PITCH degrees, framing the desk
CAM_FRAME wide at the aspect CAM_ASPECT); a strip of screen wider than that aspect shows more of the desk's ends.
Parts by name (moving parts are empties on their pivots, meshes under them):
  ShelfHelm, ShelfMid, ShelfRack, DropHelm, DropMid, DropRack, DeskUnder (the body),
  Stick (pivot: on its base plate; > StickCollar, StickGrip, StickRidge0..2, StickThumb0, StickThumb2; StickPlate and StickScrew0..3 stay put), Chart, View, Ship, Launch (keys: push in along their
  normal; > <Key>Glow),
  Screen (round glass, own 0..1 UV, material "screen"), Tanks (the right panel and the fuel globe's collar: Bubble,
  BubbleRim), Band (the shield band's caps: BandC, BandX, BandY, BandEnd0, BandEnd1), Plate (the leave plate: PlateGlow, PlateDimGlow; PlateHi, PlateLo, PlateShutter),
  Ledger (the money and cards panel: LedgerTL, LedgerTR, LedgerBR, LedgerBL the glass's corners), BlankFireSocket, BlankLeverSocket (covers
  where nothing is fitted; the launch key has none),
  ModFire > Fire (the button: pressed in along its normal; > FireGlow, the red dome, FireCross),
  ModFold > FoldLamp1..5 (> FoldLamp<n>Glow), FoldLo, FoldHi (markers; the lever rests at FoldLo, flips UP = back to
  FoldHi), FoldLever (> FoldCollar, FoldGrip), ModLaunch > Launch.
Materials in the glb: "ceramic", "bronze" (one atlas) and "screen". Glow parts: names ending Glow or Sign.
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
DRY = "--dry" in ARGS
SAMPLES = int(ARGS[ARGS.index("--samples") + 1]) if "--samples" in ARGS else 64
LOOK = ARGS[ARGS.index("--look") + 1] if "--look" in ARGS else ""
ATLAS_SIZE = 1024
if DRY:  # (the bake goes beside the pictures)
    ATLAS = os.path.join(LOOK, "atlas_dry.png")

# the view (shared with the game: the camera is in the glb)
CAM_PITCH = 40.0      # degrees the camera looks down
CAM_DIST = 9.0
CAM_AT = (0.0, 0.2, 0.35)
CAM_FRAME = 8.0       # metres across at CAM_AT's distance
CAM_ASPECT = 390.0 / 200.0  # the strip: 200 px tall on a 390 x 844 phone (24%; 219 before the shelf was tightened)

# where things stand on the desk (x, y)
STICK = (-2.5, -0.4)  # the helm's own: no layer keys since the user removed layers (2026-12-23)
CHART = (-0.6, -0.92)  # the chart and overlay keys under the radar, even margins all round (the user, 2026-12-23)
VIEW = (0.6, -0.92)
RADAR = (0.0, 0.74)
RADAR_R = 1.0         # the glass's radius (0.92 before: it shows more now, and its names were small)
RADAR_UP = 0.62       # how high the glass's middle stands over the desk
RADAR_TILT = 32.0     # degrees the glass leans back from facing the camera square (it faces up-and-toward)
# The rack (the user, 2026-12-23, drawing on the desk: "The panel needs to surround the fire button not just have it
# hanging over the edge, and the elements above it need some buffer space between each other and the panel edges"):
# the fire button in a tongue of the desk that comes forward round it (RACK_PLAN), ~0.2 m of flat ceramic and the
# bevel round its ring on every side; above it, left to right, the launch socket, the five lamps and the fold lever's
# channel at the outer side (the user, 2026-12-23: "Lever should go on the outside"), ~0.14 m apart and from the
# piece's inner edge, the lamps 0.1 from the channel they belong to, the channel ~0.2 short of the gauges' plinth.
# The lever is short (STEM_H) so that, thrown, it stands below the fuel globe's glass; its big T-grip (GRIP_IN,
# GRIP_OUT) may run past the screen's edge (the user's word); the travel starts a little back (LEVER_LO).
FIRE = (2.45, -0.95)  # large and alone at the front
FIRE_R = 0.5         # the fire button's radius
LEVER_X = 3.36       # at the outer side
LEVER_LO = 0.3
LEVER_HI = 1.38
LAMP_X = 2.95  # the lamps on the lever's inner side
SHIPKEY = (2.28, 0.8)  # the ship key (the viewer: your components), in the socket left of the lamps
# the fighters' launch key, on hulls with a bay only: raised on the helm right of the stick, clear of its grip at rest
LAUNCH = (-2.08, 0.72)
SLOT_HALF = 0.1   # the lever's channel, half its width
STEM_H = 0.62     # the lever's stem, carriage to grip
# the T-grip (the user, 2026-12-23: "The hyperspace jump toggle needs a bigger handle (its okay if it goes off the
# screen a bit to the right)"): about twice the old bar, a ceramic wrapped middle in bronze rings between heavy
# bronze end knobs; its outer end may run past the screen's edge. GRIP_IN / GRIP_OUT: the bar's reach toward the
# lamps and outward, GRIP_R its radius.
GRIP_IN = 0.2
GRIP_OUT = 0.3
GRIP_R = 0.15
KEY = 0.62
BOWL = 0.64

# the shelves: three cast sections with narrow seams, plan outlines (x, y) rounded by corner cutting
TOP_SIDE = 0.3        # the side shelves' top at y 0 (they rise 0.1 per metre toward the back)
TOP_MID = 0.1         # the centre shelf sits a step lower and juts forward
SLOPE = 0.1
SLAB = 0.34           # the cast top's thickness; under it the dark drop
HELM_PLAN = [(-14.0, -1.35), (-13.2, -1.62), (-1.52, -1.62), (-1.58, 0.2), (-1.58, 2.4), (-14.0, 2.4)]
MID_PLAN = [(-1.28, -1.68), (1.28, -1.68), (1.44, -0.4), (1.48, 2.4), (-1.48, 2.4), (-1.44, -0.4)]
# the rack is the helm mirrored, but for a tongue that comes forward round the fire button and an inner edge that
# follows the centre's taper (a seam ~0.08 wide all down it)
RACK_PLAN = [(14.0, -1.35), (13.2, -1.62), (9.0, -1.62), (4.6, -1.62), (4.0, -1.66), (3.6, -1.97), (1.75, -1.97), (1.45, -1.85),
             (1.38, -1.6), (1.52, -0.4),
             (1.58, 0.2), (1.58, 2.4), (14.0, 2.4)]

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
coll = scene.collection


# ---------------------------------------------------------------- the desk's surface

def _smooth(a, b, t):
    t = max(0.0, min(1.0, (t - a) / (b - a)))
    return t * t * (3 - 2 * t)


def H(x, y):
    """The top of the shelf at (x, y): flat cast panels rising gently toward the back, the centre a step lower."""
    return (TOP_MID if abs(x) < 1.5 else TOP_SIDE) + SLOPE * y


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
            cavity=0.35, chips=0.0):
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
    if chips:
        # chips and scuffs over the flat: sparse blots of the worn colour
        _c = nt.nodes.new("ShaderNodeMath")
        _c.operation = "MULTIPLY"
        _c.inputs[1].default_value = chips
        nt.links.new(_noise(nt, 14.0, 10, 0.66, 0.74), _c.inputs[0])
        col = _mix(nt, col, worn, _c.outputs[0])
    nt.links.new(col, b.inputs["Base Color"])
    return mat


M = {
    "ceramic": surface("ceramic", (0.74, 0.59, 0.39), worn=(0.36, 0.23, 0.12), grime=(0.16, 0.09, 0.04),
                       streak=(0.58, 0.44, 0.28), rough=0.7, noise=2.5, edge_w=0.11, cavity=1.1, chips=0.9),
    "ceramic_d": surface("ceramic_d", (0.13, 0.085, 0.05), grime=(0.03, 0.02, 0.012), rough=0.85, noise=5.0),
    "bronze": surface("bronze", (0.38, 0.22, 0.095), worn=(0.80, 0.55, 0.29), grime=(0.03, 0.02, 0.012), metal=1.0,
                      rough=0.3, noise=8.0, edge_w=0.025, cavity=0.15),
    "bronze_b": surface("bronze_b", (0.62, 0.43, 0.22), worn=(0.92, 0.72, 0.45), metal=1.0, rough=0.25, noise=10.0),
    "enamel": surface("enamel", (0.42, 0.03, 0.012), worn=(0.75, 0.22, 0.06), rough=0.25, noise=8.0, edge_w=0.05),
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
        before = ob.data.copy()
        bpy.ops.object.modifier_apply(modifier=mod.name)
        if len(ob.data.polygons) < len(before.polygons) * 0.5:  # the exact solver gave up: the fast one, else say so
            ob.data = before.copy()
            mod = ob.modifiers.new("cut%d" % k, "BOOLEAN")
            mod.operation = "DIFFERENCE"
            mod.solver = "FAST"
            mod.object = c
            bpy.ops.object.modifier_apply(modifier=mod.name)
            if len(ob.data.polygons) < len(before.polygons) * 0.5:
                print("CUT FAILED", ob.name, k, len(before.polygons), "->", len(ob.data.polygons))
                ob.data = before
            else:
                print("CUT FAST", ob.name, k)
        bpy.data.objects.remove(c, do_unlink=True)
    # (a cut that leaves the piece wound inward as a whole has gone wrong: say so)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1.2e-3)  # the solver's zero-length crumbs where cuts graze a bevel
    bmesh.ops.dissolve_degenerate(bm, dist=1.2e-3, edges=bm.edges)
    bm.to_mesh(ob.data)
    if signed_volume(bm.faces) < 0:
        print("CUT INSIDE-OUT", ob.name)
    bm.free()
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


def _round(poly, k=4):
    """Corner cutting (Chaikin): long clean curves from a few control points."""
    pts = [Vector(p) for p in poly]
    for _ in range(k):
        out = []
        n = len(pts)
        for i in range(n):
            a, b = pts[i], pts[(i + 1) % n]
            out += [a.lerp(b, 0.25), a.lerp(b, 0.75)]
        pts = out
    return [(p.x, p.y) for p in pts]


def _ccw(poly):
    s = sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))
    return poly if s > 0 else list(reversed(poly))


def _inset(poly, d):
    """Each point moved d inward along the outline's normal (the outline counter-clockwise)."""
    n = len(poly)
    out = []
    for i in range(n):
        p0, p1, p2 = Vector(poly[i - 1]), Vector(poly[i]), Vector(poly[(i + 1) % n])
        t = ((p1 - p0).normalized() + (p2 - p1).normalized()).normalized()
        inward = Vector((-t.y, t.x))
        out.append(tuple(p1 + inward * d))
    return out


def slab(bm, poly, top, bottom, key):
    """A closed slab over the plan outline: its top following top(x, y), its floor flat at bottom."""
    a = [bm.verts.new((x, y, bottom)) for x, y in poly]
    b = [bm.verts.new((x, y, top(x, y))) for x, y in poly]
    n = len(poly)
    caps = [bm.faces.new(list(reversed(a))), bm.faces.new(b)]
    sides = [bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for i in range(n)]
    # (concave outlines, the rack's tongue: split into convex pieces first; ear clipping a long concave outline laid a
    # triangle across the outside)
    res = bmesh.ops.connect_verts_concave(bm, faces=caps)
    res = bmesh.ops.triangulate(bm, faces=list({f for f in list(res["faces"]) + caps if f.is_valid}),
                                quad_method="BEAUTY", ngon_method="EAR_CLIP")
    fs = list(res["faces"]) + sides
    tag(fs, key)
    outward(bm, fs)
    return fs


def grid_cut(bm, fs):
    """Cuts the broad faces into cells no bigger than about half a metre (finer near the middle), so a texture laid as
    the camera sees it bends with the view across them instead of sliding along long slivers."""
    xs = [-3.93 + x * 1.0 for x in range(9)] + [-6.0, -9.0, 6.0, 9.0]  # (off every control's centre: cuts there left slivers)
    # finer toward the frame's ends, where a phone's strip shows past the camera's frame and the tops' mapping is
    # squeezed (2026-12-23; the black patches seen there then were Godot's generated LODs, see the glb's .import)
    xs += [s * x for s in (-1.0, 1.0) for x in (4.3, 4.65, 5.05, 5.5, 7.0, 8.0, 11.0)]
    for x in xs:
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(x, 0, 0), plane_no=(1, 0, 0))
    for y in [-1.13, -0.37, 0.43, 1.17, 1.97]:
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, y, 0), plane_no=(0, 1, 0))
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])


SECTIONS = []  # (name, plan, x range): the cast tops, each with its dark drop under it
for nm, plan in (("Helm", HELM_PLAN), ("Mid", MID_PLAN), ("Rack", RACK_PLAN)):
    plan = _ccw(_round(_ccw(plan), 3))
    h = TOP_MID if nm == "Mid" else TOP_SIDE
    top = (lambda x, y, h=h: h + SLOPE * y)
    cast = make("Shelf" + nm, lambda bm, plan=plan, top=top, h=h: slab(bm, plan, top, -SLAB + h - 0.1, "ceramic"), desk_root,
                smooth=50)
    # firm rounded edges, modelled: a wide bevel of several segments round the top and the foot of the cast
    mod = cast.modifiers.new("edge", "BEVEL")
    mod.width = 0.13
    mod.segments = 5
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(40)
    mod.profile = 0.6
    _active(cast)
    bpy.ops.object.modifier_apply(modifier="edge")
    drop = make("Drop" + nm, lambda bm, plan=plan, h=h: slab(bm, _inset(plan, 0.14), lambda x, y: h - SLAB + 0.02 + SLOPE * y,
                                                                -2.4, "ceramic_d"), desk_root)
    xs = [p[0] for p in plan]
    SECTIONS.append((cast, drop, min(xs), max(xs)))
    if nm != "Mid":
        # two carved lines following the shelf round its outer end and along its back, clear of the controls: dark
        # inlays a hair proud, in a frame sheared with the top's slope
        shear = Matrix(((1, 0, 0, 0), (0, 1, 0, 0), (0, SLOPE, 1, h), (0, 0, 0, 1)))
        runs = []
        for d in (0.26, 0.36):
            ring = _inset(plan, d)
            keep = [abs(x) > 3.75 or y > 1.75 for x, y in ring]
            k0 = keep.index(False)  # start the walk at a dropped point so runs don't wrap
            run = []
            for i in range(1, len(ring) + 1):
                j = (k0 + i) % len(ring)
                if keep[j]:
                    run.append(ring[j])
                elif len(run) > 1:
                    runs.append((run, False))
                    run = []
                else:
                    run = []
            if len(run) > 1:
                runs.append((run, False))
        make("Carve" + nm, lambda bm, runs=runs, shear=shear: strokes(bm, shear, runs, 0.045, -0.02, 0.006, "ceramic_d"),
             desk_root)
# the floor of the seams and under everything: dark
under = make("DeskUnder", lambda bm: slab(bm, _ccw(_round([(-13.9, -1.3), (13.9, -1.3), (13.9, 2.3), (-13.9, 2.3)], 2)),
                                          lambda x, y: -0.12 + SLOPE * y, -2.5, "ceramic_d"), desk_root)

# frames of everything set into the desk
F_STICK = frame(*STICK)
F_CHART, F_VIEW, F_LAUNCH, F_SHIPKEY = frame(*CHART), frame(*VIEW), frame(*LAUNCH), frame(*SHIPKEY)
F_FIRE = frame(*FIRE)
lever_mid = (LEVER_X, (LEVER_LO + LEVER_HI) / 2)
_a = Vector((LEVER_X, LEVER_LO, H(LEVER_X, LEVER_LO)))
_b = Vector((LEVER_X, LEVER_HI, H(LEVER_X, LEVER_HI)))
_along = (_b - _a).normalized()
_n = Vector((1, 0, 0)).cross(_along).normalized()
F_LEVER = Matrix.Translation((_a + _b) / 2) @ Matrix((Vector((1, 0, 0)), _along, _n)).transposed().to_4x4()
LLEN = (_b - _a).length
lamp_ys = [LEVER_LO + 0.1 + (LEVER_HI - LEVER_LO - 0.2) * k / 4 for k in range(5)]  # beside the lever
KEYLOOP = blob(0, 0, KEY / 2 + 0.04, KEY / 2 + 0.04, 3.2, 24, 0.0)


def bowl_cut(bm):
    revolve(bm, [(0, -0.1), (BOWL - 0.1, -0.1), (BOWL - 0.02, -0.05), (BOWL, 0.0), (BOWL, 1.5), (0, 1.5)], 40, F_STICK,
            "ceramic_d")


CUTS = [(STICK[0], bowl_cut),
        (CHART[0], well(F_CHART, KEYLOOP, 0.14)), (VIEW[0], well(F_VIEW, KEYLOOP, 0.14)),
        (SHIPKEY[0], well(F_SHIPKEY, KEYLOOP, 0.14)),
        (FIRE[0], well(F_FIRE, blob(0, 0, FIRE_R + 0.03, FIRE_R + 0.03, 2.0, 40), 0.25)),
        # (the channel only as deep as the camera sees its far wall through it: the tops are mapped as the camera sees
        # them, so a deeper wall's hidden foot took the same texels as the desk beside the lip, a black smudge there)
        (LEVER_X, well(F_LEVER, blob(0, 0, SLOT_HALF, LLEN / 2 + 0.18, 6.0, 28), 0.3))]
CUTS += [(LAMP_X, well(frame(LAMP_X, y), blob(0, 0, 0.1, 0.1, 2.0, 14), 0.05)) for y in lamp_ys]
CUTS += [(LAMP_X, lambda bm: prism(bm, frame(LAMP_X, (lamp_ys[0] + lamp_ys[-1]) / 2),
                                   blob(0, 0, 0.03, (lamp_ys[-1] - lamp_ys[0]) / 2, 6.0, 12), -0.03, 1.5, "ceramic_d"))]
for cast, drop, x0, x1 in SECTIONS:
    mine = [b for x, b in CUTS if x0 < x < x1]
    cut(cast, mine)
    cut(drop, mine)
    _bm = bmesh.new()  # the grid after the cuts: booleans on the gridded tops went wrong
    _bm.from_mesh(cast.data)
    grid_cut(_bm, None)
    _bm.to_mesh(cast.data)
    _bm.free()
    for p in cast.data.polygons:  # the broad panels flat-shaded: smooth normals fanned streaks across them
        if p.normal.z > 0.985:
            p.use_smooth = False

# frames round the wells: thin bronze bezels for keys, rockers and the lever's channel, a rolled lip round the bowl
lip("StickLip", F_STICK, blob(0, 0, BOWL, BOWL, 2.0, 32), desk_root, 0.12, 0.07)
for nm, F in (("ChartLip", F_CHART), ("ViewLip", F_VIEW)):
    lip(nm, F, KEYLOOP, desk_root, 0.07, 0.05, "bronze")

# ---------------------------------------------------------------- the radar: a hill growing out of the desk

cam_dir = Vector((0.0, -math.cos(math.radians(CAM_PITCH)), math.sin(math.radians(CAM_PITCH))))
axis = (Matrix.Rotation(math.radians(-RADAR_TILT), 3, "X") @ cam_dir).normalized()  # leans back: faces up more
GC = Vector((RADAR[0], RADAR[1], H(*RADAR) + RADAR_UP))
F_GLASS = aim(GC, axis)
R = RADAR_R
_k = R / 1.05
COLLAR = [(0, -1.6), (1.62 * _k, -1.6), (1.5 * _k, -0.9), (1.38 * _k, -0.42), (1.28 * _k, -0.08), (1.2 * _k, 0.08),
          (1.12 * _k, 0.1), (R, -0.02),
          (R - 0.01, -0.07), (0, -0.07)]
make("RadarHill", lambda bm: revolve(bm, COLLAR, 48, F_GLASS, "ceramic"), desk_root)
make("RadarBezel", lambda bm: ring_sweep(bm, F_GLASS, blob(0, 0, R, R, 2.0, 48),
                                         [(-0.04, -0.065), (-0.04, -0.01), (0.0, 0.045), (0.07, 0.03), (0.09, -0.065)], "bronze"), desk_root)
# the glass: a shallow dome facing along the axis (the user, 2026-12-23: "The radar screen needs to be slightly
# bubbled"), its own 0..1 UV pulled toward the rim as a lens would (DOME_K: the middle drawn 1 / (1 - DOME_K) larger),
# so the picture swells gently in the middle; ConsoleScreen.dome() maps touches the same way.
DOME_H = 0.22  # (its crown stands proud of the bezel lip)
DOME_K = 0.2
DOME_FOOT = -0.055
_dome_rings = 8
bm = bmesh.new()
uvl = bm.loops.layers.uv.new("UVMap")
def _dome_v(r, t):
    return bm.verts.new(F_GLASS @ Vector((r * math.cos(t), r * math.sin(t), DOME_FOOT + DOME_H * (1 - (r / R) ** 2))))
def _dome_uv(co):
    q = F_GLASS.inverted() @ co
    rr = math.hypot(q.x, q.y) / R
    k = (1 - DOME_K * (1 - rr * rr))
    return (q.x * k / (2 * R) + 0.5, q.y * k / (2 * R) + 0.5)
mid = _dome_v(0.0, 0.0)
rings = [[_dome_v(R * j / _dome_rings, 2 * math.pi * i / 48) for i in range(48)] for j in range(1, _dome_rings + 1)]
for i in range(48):
    bm.faces.new((mid, rings[0][i], rings[0][(i + 1) % 48]))
    for j in range(1, _dome_rings):
        bm.faces.new((rings[j - 1][i], rings[j][i], rings[j][(i + 1) % 48], rings[j - 1][(i + 1) % 48]))
bmesh.ops.triangulate(bm, faces=bm.faces[:])
for f in bm.faces:
    for lo in f.loops:
        lo[uvl].uv = _dome_uv(lo.vert.co)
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

# (the collar's fold gauge is retired, 2026-12-23: tools/retired/console_collar_gauge_v1.py.txt; the five lamps
# by the fold lever show the charge)

# ---------------------------------------------------------------- the helm: stick, keys, hull lamp

make("StickPlate", lambda bm: revolve(bm, [(0, -0.12), (0.5, -0.12), (0.5, 0.0), (0.46, 0.05), (0.36, 0.07), (0, 0.07)], 36,
                                      F_STICK, "bronze"), desk_root)
for k in range(4):
    a = math.radians(45 + 90 * k)
    make("StickScrew%d" % k, lambda bm, a=a: revolve(bm, [(0, 0.0), (0.045, 0.0), (0.045, 0.085), (0, 0.09)], 8,
                                                     F_STICK @ Matrix.Translation((0.42 * math.cos(a), 0.42 * math.sin(a), -0.03)),
                                                     "ceramic_d"), desk_root)
stick = empty("Stick", F_STICK @ Matrix.Translation((0, 0, 0.07)), desk_root)
SP = F_STICK @ Vector((0, 0, 0.07))
UP = Vector((0, 0, 1))
make("StickCollar", lambda bm: revolve(bm, [(0, 0), (0.32, 0), (0.32, 0.05), (0.25, 0.09), (0.24, 0.14), (0.19, 0.17),
                                            (0, 0.17)], 20, aim(SP, UP), "bronze"), stick)


def loft(bm, rings, key, n=16):
    """A closed tube through rings of (centre, rx, ry): ellipses across X and Y, capped at both ends."""
    vs = []
    for c, rx, ry in rings:
        vs.append([bm.verts.new(Vector(c) + Vector((rx * math.cos(t), ry * math.sin(t), 0)))
                   for t in [2 * math.pi * i / n for i in range(n)]])
    fs = []
    for a, b in zip(vs, vs[1:]):
        for i in range(n):
            fs.append(bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])))
    for ring, c, top in ((vs[0], rings[0][0], False), (vs[-1], rings[-1][0], True)):
        m = bm.verts.new(Vector(c) + Vector((0, 0, 0.02 if top else -0.02)))
        for i in range(n):
            fs.append(bm.faces.new((ring[i], ring[(i + 1) % n], m) if top else (ring[(i + 1) % n], ring[i], m)))
    tag(fs, key)
    outward(bm, fs)


# the grip's spine (x, y toward the back, z up from the pivot) with its half widths across and front to back
GRIP = [((0, 0.0, 0.15), 0.16, 0.17), ((0, -0.01, 0.26), 0.14, 0.155), ((0, -0.03, 0.42), 0.165, 0.19),
        ((0, -0.04, 0.6), 0.175, 0.2), ((0, -0.02, 0.78), 0.18, 0.21), ((0, 0.02, 0.94), 0.185, 0.22),
        ((0, 0.01, 1.06), 0.19, 0.24), ((0, -0.06, 1.16), 0.18, 0.28), ((0, -0.1, 1.24), 0.14, 0.25),
        ((0, -0.11, 1.28), 0.08, 0.16)]
make("StickGrip", lambda bm: loft(bm, [(SP + Vector(c), rx, ry) for c, rx, ry in GRIP], "bronze"), stick)
for k in range(3):  # finger grooves down the front: soft ribs between them
    make("StickRidge%d" % k, lambda bm, k=k: revolve(bm, [(0, -0.04), (0.1, -0.025), (0.11, 0.0), (0.1, 0.025), (0, 0.04)], 12,
                                                     aim(SP + Vector((0, -0.2, 0.5 + 0.16 * k)), (0, -1, 0.1)), "bronze"),
         stick)
for s in (-1, 1):  # two thumb buttons on the head
    make("StickThumb%d" % (s + 1), lambda bm, s=s: revolve(bm, [(0, 0), (0.062, 0), (0.062, 0.04), (0.05, 0.065), (0, 0.07)], 12,
                                                          aim(SP + Vector((s * 0.075, -0.16, 1.22)), (0, -0.35, 1)),
                                                          "bronze_b"), stick)
STICK_K = 1.3
_sm = Matrix.Translation(SP) @ Matrix.Scale(STICK_K, 4) @ Matrix.Translation(-SP)
for ob in stick.children:
    ob.data.transform(_sm)  # (meshes hold world places: make() parents with the inverse)

# panel work on the desk (plainer than the concept without it): a recessed plate behind the stick with four screws, a
# carved line across the centre shelf behind the keys and one along the rack's front


def desk_frame(h):
    return Matrix(((1, 0, 0, 0), (0, 1, 0, 0), (0, SLOPE, 1, h), (0, 0, 0, 1)))


def rounded_rect(x0, y0, x1, y1, r, n=4):
    pts = []
    for cx, cy, a0 in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        pts += [(cx + r * math.cos(math.radians(a0 + 90 * i / n)), cy + r * math.sin(math.radians(a0 + 90 * i / n)))
                for i in range(n + 1)]
    return pts


PLATE = (-3.45, 0.6, -2.05, 1.4)
make("PanelHelm", lambda bm: strokes(bm, desk_frame(TOP_SIDE), [(rounded_rect(*PLATE, 0.12), True)], 0.05, -0.02, 0.004,
                                     "ceramic_d"), desk_root)
make("PanelHelmFace", lambda bm: prism(bm, desk_frame(TOP_SIDE), rounded_rect(PLATE[0] + 0.05, PLATE[1] + 0.05,
                                                                              PLATE[2] - 0.05, PLATE[3] - 0.05, 0.08),
                                       -0.02, 0.012, "ceramic"), desk_root)
for k, (sx, sy) in enumerate(((PLATE[0] + 0.14, PLATE[1] + 0.14), (PLATE[2] - 0.14, PLATE[1] + 0.14),
                              (PLATE[0] + 0.14, PLATE[3] - 0.14), (PLATE[2] - 0.14, PLATE[3] - 0.14))):
    make("PanelScrew%d" % k, lambda bm, sx=sx, sy=sy: revolve(bm, [(0, -0.02), (0.04, -0.02), (0.04, 0.01), (0, 0.02)], 8,
                                                              frame(sx, sy), "bronze"), desk_root)
# the chart and overlay keys share one carved frame (the user, 2026-12-23: "too much dead space below the radar")
KEYS_FRAME = (CHART[0] - 0.53, CHART[1] - 0.5, VIEW[0] + 0.53, CHART[1] + 0.5)
make("CarveMidKeys", lambda bm: strokes(bm, desk_frame(TOP_MID), [(rounded_rect(*KEYS_FRAME, 0.22), True)], 0.045, -0.02,
                                        0.006, "ceramic_d"), desk_root)
make("CarveRackFront", lambda bm: strokes(bm, desk_frame(TOP_SIDE), [([(3.15, -1.58), (5.5, -1.58)], False)], 0.045, -0.02,
                                          0.006, "ceramic_d"), desk_root)

# (the red hull lamp is gone: fire is the only red thing on the desk; the collar's hull lamps warn instead)


def key(name, F, parent, symbol, fill=None):
    """A bronze key in its well: pushed in along its normal; its raised symbol is <name>Glow (strokes, or filled
    shapes given as `fill`, in key units like the strokes)."""
    pivot = empty(name, F, parent)
    cap = make(name + "Cap", lambda bm: prism(bm, F, blob(0, 0, KEY / 2, KEY / 2, 3.2, 20), -0.12, 0.1, "bronze",
                                              0.9), pivot)
    bevel(cap, 0.03, 1)
    k = KEY / 0.5
    if fill:
        make(name + "Glow", lambda bm: [prism(bm, F, [(x * k, z * k) for x, z in poly], 0.08, 0.125, "bronze_b")
                                        for poly in fill], pivot)
    else:
        make(name + "Glow", lambda bm: strokes(bm, F, [([(x * k, z * k) for x, z in pts], c) for pts, c in symbol],
                                               0.055 * k, 0.08, 0.125, "bronze_b"), pivot)
    return pivot


def circle(r, n=16):
    return [(r * math.cos(t), r * math.sin(t)) for t in [2 * math.pi * i / n for i in range(n)]]


# the chart key wears the game's logo (the user, 2026-12-23: "The map button icon should look lile the sirocco logo"):
# Gust, the mark of the card back and the title, from the same sums as tools/bake_backs.gd mark_polys(1) (arm, rot180,
# star4), filled, not redrawn; drawn y-down there, so v = -y here keeps it the way it is seen. GUST_KEY its reach.
GUST_KEY = 0.2


def _gust_arm(r0, r1, a0, sweep, w0, n=80):  # bake_backs.gd arm()
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        r = r0 + (r1 - r0) * t ** 0.85
        a = a0 + sweep * t
        d = (math.cos(a), math.sin(a))
        x = min(max(t / 0.14, 0.0), 1.0)
        grow = x * x * (3 - 2 * x) * 0.45 + 0.55
        w = w0 * grow * (1.0 - t) ** 0.75 * 0.5
        left.append((d[0] * (r + w), d[1] * (r + w)))
        right.append((d[0] * max(r - w, 0.0), d[1] * max(r - w, 0.0)))
    return left + right[::-1][1:]  # (the tip's two points are one)


def _gust():
    a = _gust_arm(0.36, 1.0, math.pi * 0.02, math.pi * 1.42, 0.27)
    star = [(math.cos(-math.pi / 2 + math.pi / 4 * i) * (0.22 if i % 2 == 0 else 0.06),
             math.sin(-math.pi / 2 + math.pi / 4 * i) * (0.22 if i % 2 == 0 else 0.06)) for i in range(8)]
    return [[(x * GUST_KEY, -y * GUST_KEY) for x, y in poly] for poly in (a, [(-x, -y) for x, y in a], star)]


key("Chart", F_CHART, desk_root, [], _gust())
# the overlay key (the user, 2026-12-23; the symbol agreed with the overlay's owner; made simpler and bolder on the
# coordinator's "a muddle at phone size"): one route curving up across the key with a big dot at each end (ViewGlow,
# lit for routes), over one border line along the bottom (ViewBorderGlow, lit for territory)
_ra = [(-0.15 + 0.3 * t, -0.01 + 0.15 * t + 0.05 * math.sin(t * math.pi)) for t in [k / 8 for k in range(9)]]
_dot = lambda c: ([(c[0] + 0.045 * math.cos(a), c[1] + 0.045 * math.sin(a)) for a in [2 * math.pi * i / 10 for i in range(10)]], True)
view_key = key("View", F_VIEW, desk_root, [(_ra, False), _dot(_ra[0]), _dot(_ra[-1])])
_kk = KEY / 0.5
make("ViewBorderGlow", lambda bm: strokes(bm, F_VIEW, [([(-0.19 * _kk, -0.13 * _kk), (0.19 * _kk, -0.13 * _kk)], False)],
                                          0.075 * _kk, 0.08, 0.125, "bronze_b"), view_key)

# ---------------------------------------------------------------- the pop-up plate (left of the radar)
# The user, 2026-12-23: "The leave button then instead should pop up above the radar, and not just a disembodied button
# but like a digetic panel pops up out of rhe controls"; then, on a phone in orbit: "The exit button should pop up right
# here, not block your ship" (circled at the back of the helm shelf, between the stick and the radar, as high as the
# gauges on the right). A slot at the back of the helm shelf, closed by a bronze shutter (PlateShutter, hinged at its
# back edge); a round ceramic plate on two bronze arms, a rolled bronze rim round a dark round glass in the radar's
# style (the user, 2026-12-23: "The leave button panel should be circular as well"), carrying the leave symbol, the
# user's pick (FlightGlyphs.LEAVE, scripts/ui/flight_glyphs.gd: two chevrons rising off a world's curve; PlateGlow the
# curve and the near chevron, PlateDimGlow the far one at 0.55). The plate is built standing up (PlateHi) and exported
# folded away under the desk (PlateLo); ConsoleModel moves "Plate" between the two.
# General: another symbol on the same plate later is one more <X>Glow under "Plate".
SLOT = (-2.01, 1.72)  # (0.08 right of where it was, for the ledger's room, 2026-12-23)
SLOT_W = 0.3           # the slot's half width
PLATE_ARM = 0.36       # along the plate's up from the slot to its foot
PLATE_R = 0.62         # the round plate's radius (its middle PLATE_H / 2 up the plate)
PLATE_H = 2 * PLATE_R
PLATE_GLASS = PLATE_R - 0.17  # the glass inside the rim
_P0 = Vector((SLOT[0], SLOT[1], H(*SLOT)))
_pn = (Vector((0.0, -6.69, 6.14)) - (_P0 + Vector((0, 0.5, 1.5)))).normalized()  # its face toward the camera
_pn = Vector((0, _pn.y, _pn.z)).normalized()
_pv = Vector((0, _pn.z, -_pn.y))  # up the plate, leaning back (x cross up = the face's normal)
F_PLATE = Matrix((Vector((1, 0, 0)), _pv, _pn)).transposed().to_4x4()
F_PLATE.translation = _P0 + _pv * PLATE_ARM
_sx0, _sx1 = SLOT[0] - SLOT_W, SLOT[0] + SLOT_W
make("PlateSlot", lambda bm: prism(bm, desk_frame(TOP_SIDE), rounded_rect(_sx0, SLOT[1] - 0.2, _sx1, SLOT[1] + 0.17, 0.08),
                                   -0.02, 0.008, "glass_d"), desk_root)
make("PlateSlotLip", lambda bm: strokes(bm, desk_frame(TOP_SIDE), [(rounded_rect(_sx0 - 0.04, SLOT[1] - 0.24, _sx1 + 0.04,
                                                                                  SLOT[1] + 0.21, 0.1), True)],
                                        0.05, -0.02, 0.03, "bronze"), desk_root)
_hinge = Vector((SLOT[0], SLOT[1] + 0.17, H(SLOT[0], SLOT[1] + 0.17) + 0.012))
shutter = empty("PlateShutter", Matrix.Translation(_hinge), desk_root)
make("PlateShutterLeaf", lambda bm: prism(bm, desk_frame(TOP_SIDE),
                                          rounded_rect(_sx0 + 0.02, SLOT[1] - 0.19, _sx1 - 0.02, SLOT[1] + 0.16, 0.07),
                                          0.008, 0.04, "bronze"), shutter)
plate_pivot = empty("Plate", Matrix.Translation(_P0), desk_root)
empty("PlateHi", Matrix.Translation(_P0), desk_root)
empty("PlateLo", Matrix.Translation(_P0 - Vector((0, 0, 2.2))) @ Matrix.Rotation(math.radians(-30), 4, "X"), desk_root)
make("PlateBody", lambda bm: prism(bm, F_PLATE, blob(0, PLATE_R, PLATE_R, PLATE_R, 2.0, 48), -0.07, 0.05, "ceramic"),
     plate_pivot)
lip("PlateFrame", F_PLATE @ Matrix.Translation((0, PLATE_R, 0.03)), blob(0, 0, PLATE_GLASS, PLATE_GLASS, 2.0, 48),
    plate_pivot, 0.12, 0.08, "bronze")
make("PlateFace", lambda bm: prism(bm, F_PLATE, blob(0, PLATE_R, PLATE_GLASS + 0.02, PLATE_GLASS + 0.02, 2.0, 48),
                                   0.03, 0.06, "glass_d"), plate_pivot)
# FlightGlyphs.LEAVE, point for point: drawn in a unit square (y down), here GLYPH_S across (1.25 x the glass's radius:
# its curve's ends ~0.8 of the way to the rim, as the land symbol sits in its ring on the radar), its middle on the face's
GLYPH_S = 1.25 * PLATE_GLASS
_gm = (0.5, 0.57)  # (the glyph's own middle: the curve runs to y 0.99, the far chevron's tip to y 0.06)


def _g(x, y):
    return ((x - _gm[0]) * GLYPH_S, PLATE_H / 2 - (y - _gm[1]) * GLYPH_S)


def _chev_line(x, y, w, h, t=0.09):  # FlightGlyphs._chev (rising): the band's middle line
    return [_g(x - w, y + h * 0.5 - t / 2), _g(x, y - h * 0.5 - t / 2), _g(x + w, y + h * 0.5 - t / 2)]


_curve = [_g(0.5 + 1.04 * math.cos(a), 1.9 + 1.04 * math.sin(a))
          for a in [-math.pi / 2 - 0.5 + 1.0 * k / 16 for k in range(17)]]
make("PlateGlow", lambda bm: strokes(bm, F_PLATE, [(_curve, False), (_chev_line(0.5, 0.42, 0.24, 0.14), False)],
                                     0.09 * GLYPH_S, 0.06, 0.1, "bronze_b"), plate_pivot)
make("PlateDimGlow", lambda bm: strokes(bm, F_PLATE, [(_chev_line(0.5, 0.22, 0.24, 0.14), False)],
                                        0.09 * GLYPH_S, 0.06, 0.1, "bronze_b"), plate_pivot)
for _sx in (-0.2, 0.2):
    make("PlateArm%d" % (1 if _sx > 0 else 0), lambda bm, _sx=_sx: rod(bm, _P0 + Vector((_sx, 0, 0)) - _pv * 0.7,
                                                                        F_PLATE @ Vector((_sx, 0.22, -0.07)), 0.06, 0.05, 10,
                                                                        "bronze"), plate_pivot)
make("PlateBar", lambda bm: rod(bm, F_PLATE @ Vector((-0.3, 0.12, -0.08)), F_PLATE @ Vector((0.3, 0.12, -0.08)), 0.055, 0.055, 10,
                                "bronze"), plate_pivot)

# ---------------------------------------------------------------- the fuel globe's panel (right)
# The user, 2026-12-23: "The panels feel unbalanced, make it more symmetrical like this and instead have the shield
# gauge wrap above the radar screen". The right panel is the ledger's mirror (built after it, below: same height,
# slant, rim and foot, running off the right edge) and holds only the fuel globe ("The fuel gauge should be larger
# than the containeing panel"; about 1.5x the first ball, the coordinator): a glass ball drawn in 2D over a dark
# socket (Console's FuelBubble, at the marker Bubble, its radius to BubbleRim), rising past the panel's top in a heavy
# bronze collar with three claws on a ceramic boss. The shield is the band over the radar (below). The whole stands
# on the pivot "Tanks". Static: baked with the desk.
TANK_AT = (2.3, 2.02)
TANK_EDGE = 2.12               # where the screen's right edge crosses the face
TANK_H = 1.7
_T0 = Vector((TANK_AT[0], TANK_AT[1], H(*TANK_AT)))
_tn = (Vector((0.0, -6.69, 6.14)) - (_T0 + Vector((0, 0.4, 0.8)))).normalized()
_tn = Vector((0, _tn.y, _tn.z)).normalized()
_tv = Vector((0, _tn.z, -_tn.y))
F_TANK = Matrix((Vector((1, 0, 0)), _tv, _tn)).transposed().to_4x4()
F_TANK.translation = _T0 + _tv * 0.22
tanks = empty("Tanks", Matrix.Translation(_T0), desk_root)
BUBBLE_R = 0.9
# its right side a margin short of the screen's edge, its foot just inside the panel's lower rim
BUBBLE = (TANK_EDGE - 0.08 - BUBBLE_R, 1.2)
_bx, _by = BUBBLE
_circ = lambda r, n=40: [(_bx + r * math.cos(a), _by + r * math.sin(a)) for a in [2 * math.pi * i / n for i in range(n)]]
make("TankBubbleBoss", lambda bm: prism(bm, F_TANK, _circ(BUBBLE_R * 1.2), -0.09, 0.06, "ceramic"), tanks)
make("TankBubbleSocket", lambda bm: prism(bm, F_TANK, _circ(BUBBLE_R * 1.02), 0.0, 0.07, "glass_d"), tanks)
make("TankBubbleRing", lambda bm: strokes(bm, F_TANK, [(_circ(BUBBLE_R * 1.08), True)], 0.12, 0.06, 0.16, "bronze"), tanks)
make("TankBubbleLip", lambda bm: strokes(bm, F_TANK, [(_circ(BUBBLE_R * 1.17), True)], 0.035, 0.05, 0.09, "bronze_b"), tanks)
for _ck, _cang in enumerate((-90, 40, 140)):  # three claws out of the collar
    _ca = math.radians(_cang)
    _cc = Vector((math.cos(_ca), math.sin(_ca)))
    _ct = Vector((-_cc.y, _cc.x))
    make("TankClaw%d" % _ck, lambda bm, c=_cc, t=_ct: prism(bm, F_TANK, [
        (_bx + c.x * BUBBLE_R * 1.3 + t.x * 0.05, _by + c.y * BUBBLE_R * 1.3 + t.y * 0.05),
        (_bx + c.x * BUBBLE_R * 1.02 + t.x * 0.13, _by + c.y * BUBBLE_R * 1.02 + t.y * 0.13),
        (_bx + c.x * BUBBLE_R * 0.92, _by + c.y * BUBBLE_R * 0.92),
        (_bx + c.x * BUBBLE_R * 1.02 - t.x * 0.13, _by + c.y * BUBBLE_R * 1.02 - t.y * 0.13),
        (_bx + c.x * BUBBLE_R * 1.3 - t.x * 0.05, _by + c.y * BUBBLE_R * 1.3 - t.y * 0.05)], 0.05, 0.2, "bronze_b"), tanks)
empty("Bubble", F_TANK @ Vector((_bx, _by, 0.1)), tanks)
empty("BubbleRim", F_TANK @ Vector((_bx + BUBBLE_R, _by, 0.1)), tanks)

# ---------------------------------------------------------------- the ledger (money, cards held) on the left
# The user, 2026-12-23, drawing at the back of the helm: "money and cargo space should go on a screen panel right
# here". The gauge panel's partner: the same ceramic, bronze and foot, running off the screen's left edge, its inner
# side slanting down toward the Leave plate as drawn; dark glass in a bronze rim in its upper part, above the stick's
# grip. The readouts are drawn in 2D on the glass by Console (Ledger), between the markers LedgerTL/TR/BR/BL. The glass
# fills the face (the user, 2026-12-23: "a little too cramped, needs some margins"), its right side slanted with the
# panel's, an even strip of ceramic round it (LEDGER_STRIP), running to a margin short of the screen's left edge.
LEDGER_AT = (-2.3, 2.02)
LEDGER_H = TANK_H
LEDGER_IN = (-0.2, -0.44)  # the inner side's x across the face at the foot and at the top, from LEDGER_AT (the slant
# less than first drawn: the glass needs ~70 px across at 390 wide for "12/12" and six figures with margins)
LEDGER_GLASS = (-2.07, 0.14, 1.56)  # its left side (a margin short of the screen's edge), foot and top on the face
LEDGER_STRIP = 0.12
_L0 = Vector((LEDGER_AT[0], LEDGER_AT[1], H(*LEDGER_AT)))
F_LEDGER = F_TANK.copy()
F_LEDGER.translation = _L0 + _tv * 0.22


def _fillet(poly, r, n=4):
    """Each corner of a convex outline rounded with radius r."""
    out = []
    m = len(poly)
    for i in range(m):
        p0, p1, p2 = Vector(poly[i - 1]), Vector(poly[i]), Vector(poly[(i + 1) % m])
        a, b = (p0 - p1).normalized(), (p2 - p1).normalized()
        half = math.acos(max(-1.0, min(1.0, a.dot(b)))) / 2
        d = r / math.tan(half)
        s0, s1 = p1 + a * d, p1 + b * d
        c = p1 + (a + b).normalized() * (r / math.sin(half))
        a0 = math.atan2(s0.y - c.y, s0.x - c.x)
        a1 = math.atan2(s1.y - c.y, s1.x - c.x)
        da = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
        out += [(c.x + r * math.cos(a0 + da * k / n), c.y + r * math.sin(a0 + da * k / n)) for k in range(n + 1)]
    return out


_lp = _ccw(_fillet([(-3.2, 0.0), (LEDGER_IN[0], 0.0), (LEDGER_IN[1], LEDGER_H), (-3.2, LEDGER_H)], 0.13))
ledger = empty("Ledger", Matrix.Translation(_L0), desk_root)
make("LedgerPlinth", lambda bm: prism(bm, desk_frame(TOP_SIDE), rounded_rect(LEDGER_AT[0] - 3.25, LEDGER_AT[1] - 0.2,
                                                                           LEDGER_AT[0] + LEDGER_IN[0] + 0.05,
                                                                           LEDGER_AT[1] + 0.3, 0.12),
                                      -0.02, 0.1, "ceramic", 0.94), ledger)
make("LedgerBody", lambda bm: prism(bm, F_LEDGER, _lp, -0.09, 0.05, "ceramic"), ledger)
make("LedgerFrame", lambda bm: strokes(bm, F_LEDGER, [(_inset(_lp, 0.07), True)], 0.06, 0.03, 0.08, "bronze"), ledger)
for _k, _ux in enumerate((-0.9, -2.3)):
    make("LedgerStrut%d" % _k, lambda bm, _ux=_ux: rod(bm, F_LEDGER @ Vector((_ux, 0.4, -0.09)),
                                                       _L0 + Vector((_ux, 0.3, 0.05)), 0.09, 0.1, 10, "bronze"), ledger)
_gx0, _gy0, _gy1 = LEDGER_GLASS
_slope = (LEDGER_IN[1] - LEDGER_IN[0]) / LEDGER_H
_in = LEDGER_STRIP * math.sqrt(1 + _slope * _slope)  # (across, for a strip LEDGER_STRIP wide square to the slant)
_gr = lambda y: LEDGER_IN[0] + _slope * y - _in   # the glass's right side at a height
_gq = [(_gx0, _gy0), (_gr(_gy0), _gy0), (_gr(_gy1), _gy1), (_gx0, _gy1)]
make("LedgerGlass", lambda bm: prism(bm, F_LEDGER, _ccw(_fillet(_gq, 0.1)), 0.0, 0.06, "glass_d"), ledger)
make("LedgerRim", lambda bm: strokes(bm, F_LEDGER, [(_ccw(_fillet([(_gx0 - 0.03, _gy0 - 0.03), (_gr(_gy0 - 0.03) + 0.035, _gy0 - 0.03),
                                                                  (_gr(_gy1 + 0.03) + 0.035, _gy1 + 0.03), (_gx0 - 0.03, _gy1 + 0.03)],
                                                                 0.12)), True)], 0.05, 0.04, 0.1, "bronze_b"), ledger)
for _nm, (_qx, _qy) in zip(("LedgerBL", "LedgerBR", "LedgerTR", "LedgerTL"), _gq):
    empty(_nm, F_LEDGER @ Vector((_qx, _qy, 0.07)), ledger)

# the right panel: the ledger's outline mirrored about the desk's middle (its own pivot TANK_AT mirrors LEDGER_AT)
_rp = _ccw([(-x, y) for x, y in _lp])
make("TankPlinth", lambda bm: prism(bm, desk_frame(TOP_SIDE), rounded_rect(TANK_AT[0] - LEDGER_IN[0] - 0.05, TANK_AT[1] - 0.2,
                                                                          TANK_AT[0] + 3.25, TANK_AT[1] + 0.3, 0.12),
                                    -0.02, 0.1, "ceramic", 0.94), tanks)
make("TankBody", lambda bm: prism(bm, F_TANK, _rp, -0.09, 0.05, "ceramic"), tanks)
make("TankFrame", lambda bm: strokes(bm, F_TANK, [(_inset(_rp, 0.07), True)], 0.06, 0.03, 0.08, "bronze"), tanks)
for _k, _ux in enumerate((0.9, 2.3)):
    make("TankStrut%d" % _k, lambda bm, _ux=_ux: rod(bm, F_TANK @ Vector((_ux, 0.4, -0.09)), _T0 + Vector((_ux, 0.3, 0.05)),
                                                     0.09, 0.1, 10, "bronze"), tanks)

# ---------------------------------------------------------------- the shield band over the radar
# The user, 2026-12-23: "have the shield gauge wrap above the radar screen". A curved glass tube concentric with the
# radar's glass, standing just clear of its rim over the top, between two heavy bronze end caps on short stands down
# into the radar's hill. The glass and the energy in it are drawn in 2D (Console's ShieldBand) between the markers:
# BandC the glass's middle, BandX / BandY one unit along the glass's own x / y (so the band's plane maps to the screen),
# BandEnd0 / BandEnd1 the two ends (where the caps hold it). BAND_R its middle's radius, BAND_HALF the tube's half width.
BAND_R = 1.46 * RADAR_R
BAND_HALF = 0.19
BAND_SPAN = math.radians(62)   # each end this far round from the top
BAND_Z = 0.06                  # in front of the glass's plane
_cam_up = Vector((0.0, math.sin(math.radians(CAM_PITCH)), math.cos(math.radians(CAM_PITCH))))
_ul = F_GLASS.inverted().to_3x3() @ _cam_up
BAND_UP = math.atan2(_ul.y, _ul.x)  # the glass's own angle that is up on the screen
band = empty("Band", F_GLASS, desk_root)
empty("BandC", F_GLASS @ Vector((0, 0, BAND_Z)), band)
empty("BandX", F_GLASS @ Vector((1, 0, BAND_Z)), band)
empty("BandY", F_GLASS @ Vector((0, 1, BAND_Z)), band)
for _e, _sg in enumerate((1, -1)):
    _ba = BAND_UP + _sg * BAND_SPAN
    _d = Vector((math.cos(_ba), math.sin(_ba), 0.0))
    _t = Vector((-_d.y, _d.x, 0.0)) * _sg  # along the band, outward past its end
    empty("BandEnd%d" % _e, F_GLASS @ (_d * BAND_R + Vector((0, 0, BAND_Z))), band)
    _c0 = F_GLASS @ (_d * BAND_R + Vector((0, 0, BAND_Z)) - _t * 0.04)
    _c1 = F_GLASS @ (_d * BAND_R + Vector((0, 0, BAND_Z)) + _t * 0.2)
    make("BandCap%d" % _e, lambda bm, a=_c0, b=_c1: rod(bm, a, b, BAND_HALF + 0.07, BAND_HALF + 0.05, 16, "bronze"), band)
    make("BandCapRing%d" % _e, lambda bm, a=_c0, b=_c1: rod(bm, a.lerp(b, 0.3), a.lerp(b, 0.45), BAND_HALF + 0.1,
                                                          BAND_HALF + 0.1, 16, "bronze_b"), band)
    make("BandStand%d" % _e, lambda bm, b=_c1, d=_d: rod(bm, b.lerp(F_GLASS @ (d * BAND_R + Vector((0, 0, BAND_Z))), 0.5),
                                                       F_GLASS @ (d * 1.18 * RADAR_R + Vector((0, 0, -0.25))), 0.07, 0.09,
                                                       10, "bronze"), band)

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

    # one bold raised caret (the user, 2026-12-23: "The layer switch icons should just be simple carots"); it glows
    # teal when the switch can be made
    ch = [(-0.17, -s * 0.085), (0.0, s * 0.1), (0.17, -s * 0.085)]
    w = face_w(0.0)
    make(name + "Sign", lambda bm: strokes(bm, F, [(ch, False)], 0.085, w - 0.045, w + 0.045, "bronze_b"), pivot)



# ---------------------------------------------------------------- the rack: sockets, fire block, fold lever, launch

blank = empty("BlankFireSocket", F_FIRE, desk_root)
b = make("BlankFireCap", lambda bm: prism(bm, F_FIRE, blob(0, 0, FIRE_R, FIRE_R, 2.0, 32), -0.2, 0.06, "ceramic", 0.9), blank)
bevel(b, 0.04, 1)
blank = empty("BlankLeverSocket", F_LEVER, desk_root)
# (over the lamps' wells and the channel, 0.08 past each)
_bl0, _bl1 = min(LAMP_X - 0.18, LEVER_X - SLOT_HALF - 0.08) - LEVER_X, max(LAMP_X + 0.18, LEVER_X + SLOT_HALF + 0.08) - LEVER_X
b = make("BlankLeverSlab", lambda bm: prism(bm, F_LEVER, blob((_bl0 + _bl1) / 2, 0, (_bl1 - _bl0) / 2, LLEN / 2 + 0.22, 5.0, 24),
                                            -0.1, 0.05, "ceramic", 0.95), blank)
bevel(b, 0.03, 1)
bevel(b, 0.03, 1)

# guns: what everyone reads as fire (the user, 2026-12-23: "the shoot button doesnt look like a shoot button now"):
# a big round domed red button in a heavy bronze ring sunk in the desk, a crosshair in relief, lit from inside
mod = empty("ModFire", F_FIRE, desk_root)
lip("FireLip", F_FIRE, blob(0, 0, FIRE_R + 0.03, FIRE_R + 0.03, 2.0, 40), mod, 0.15, 0.1, "bronze")
fire = empty("Fire", F_FIRE, mod)  # pressed in along its normal
FR = FIRE_R - 0.03
make("FireGlow", lambda bm: revolve(bm, [(0, -0.15), (FR, -0.15), (FR, 0.04), (FR * 0.9, 0.12), (FR * 0.6, 0.19),
                                         (FR * 0.3, 0.215), (0, 0.22)], 40, F_FIRE, "enamel"), fire)
DOME = [(0.0, 0.22), (FR * 0.3, 0.215), (FR * 0.6, 0.19), (FR * 0.9, 0.12), (FR, 0.04)]


def dome_h(r):
    for (r0, z0), (r1, z1) in zip(DOME, DOME[1:]):
        if r <= r1:
            return z0 + (z1 - z0) * (r - r0) / (r1 - r0)
    return DOME[-1][1]


def cross_centre():
    """Where on the dome the crosshair's centre must sit to look centred from the seat: the camera's ray through the
    middle of the dome's body (half its height over the base) meets the dome there. The apex looks high and toward
    the desk's end, so the centre moves toward the viewer and the middle."""
    inv = F_FIRE.inverted()
    eye = inv @ (Vector(CAM_AT) + cam_dir * CAM_DIST)
    p = Vector((0.0, 0.0, 0.11))
    lo, hi = 0.0, 1.0
    for _ in range(40):
        t = (lo + hi) / 2
        q = p + (eye - p) * t
        if q.z < dome_h(math.hypot(q.x, q.y)):
            lo = t
        else:
            hi = t
    q = p + (eye - p) * lo
    return q.x, q.y


CX, CY = cross_centre()
print("FIRE CROSS centre offset %.3f %.3f (dome radius %.3f)" % (CX, CY, FR))


def on_dome(bm):
    # every stroke cut into short pieces, each sitting on the dome where it lies, round the centre seen from the seat
    lines = [([(CX + 0.17 * math.cos(t), CY + 0.17 * math.sin(t)) for t in [2 * math.pi * i / 32 for i in range(33)]], False)]
    for dx, dy in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        lines.append(([(CX + dx * (0.07 + 0.03 * i), CY + dy * (0.07 + 0.03 * i)) for i in range(9)], False))
    for pts, _ in lines:
        for p0, p1 in zip(pts, pts[1:]):
            r = math.hypot((p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2)
            h = dome_h(r)
            strokes(bm, F_FIRE, [([p0, p1], False)], 0.045, h - 0.03, h + 0.028, "bronze_b")


make("FireCross", on_dome, fire)

# the fold drive: a lever in a deep channel, five lamps in a groove beside it
mod = empty("ModFold", F_LEVER, desk_root)
lip("FoldLip", F_LEVER, blob(0, 0, SLOT_HALF, LLEN / 2 + 0.18, 6.0, 32), mod, 0.08, 0.07, "bronze")
F_LO = frame(LEVER_X, LEVER_LO, 0.0, _n)
F_HI = frame(LEVER_X, LEVER_HI, 0.0, _n)
empty("FoldLo", Matrix.Translation(_a), mod)
empty("FoldHi", Matrix.Translation(_b), mod)
for k, y in enumerate(lamp_ys):
    Fl = frame(LAMP_X, y)
    lp = empty("FoldLamp%d" % (k + 1), Fl, mod)
    make("FoldLamp%dGlow" % (k + 1), lambda bm, Fl=Fl: revolve(bm, [(0, -0.05), (0.09, -0.05), (0.09, 0.01), (0.07, 0.05),
                                                                    (0, 0.07)], 14, Fl, "lamp"), lp)
F_LV = Matrix.Translation(_a) @ F_LEVER.to_3x3().to_4x4()
lever = empty("FoldLever", F_LV, mod)
c = make("FoldCarriage", lambda bm: prism(bm, F_LV, blob(0, 0, SLOT_HALF - 0.02, 0.18, 4.0, 16), -0.3, 0.08, "bronze"),
         lever)
STEM_TOP = F_LV @ Vector((0, -0.06, STEM_H))
make("FoldStem", lambda bm: rod(bm, F_LV @ Vector((0, 0, 0.0)), STEM_TOP, 0.1, 0.085, 12, "bronze"), lever)
make("FoldCollar", lambda bm: rod(bm, F_LV @ Vector((0, 0, 0.05)), F_LV @ Vector((0, -0.005, 0.16)), 0.095, 0.08, 12,
                                  "bronze_b"), lever)
make("FoldGrip", lambda bm: rod(bm, STEM_TOP + Vector((-GRIP_IN, 0, 0)), STEM_TOP + Vector((GRIP_OUT, 0, 0)), GRIP_R,
                                GRIP_R, 16, "ceramic"), lever)
make("FoldHub", lambda bm: rod(bm, STEM_TOP + Vector((-0.07, 0, 0)), STEM_TOP + Vector((0.07, 0, 0)), GRIP_R + 0.03,
                               GRIP_R + 0.03, 16, "bronze"), lever)
for _gk in range(6):  # the wrap's rings
    _gx = -GRIP_IN + 0.06 + (GRIP_IN + GRIP_OUT - 0.12) * _gk / 5
    if abs(_gx) < 0.1:
        continue
    make("FoldRib%d" % _gk, lambda bm, x=_gx: rod(bm, STEM_TOP + Vector((x - 0.015, 0, 0)), STEM_TOP + Vector((x + 0.015, 0, 0)),
                                                GRIP_R + 0.015, GRIP_R + 0.015, 16, "bronze_b"), lever)
for s in (-1, 1):
    _gend = GRIP_OUT if s > 0 else GRIP_IN
    make("FoldKnob%d" % (s + 1), lambda bm, s=s, e=_gend: revolve(bm, [(0, 0), (0.2, 0.0), (0.21, 0.06), (0.17, 0.13),
                                                                       (0.08, 0.16), (0, 0.165)],
                                                                 16, aim(STEM_TOP + Vector((s * (e - 0.03), 0, 0)), (s, 0, 0)),
                                                                 "bronze"), lever)

# the ship key (the user, 2026-12-23, circling the blank socket: "This should become the ship component button"): always
# there, the top bar's ship symbol (Icon "ship": a long hull between two engine pods) filled, opening the ship viewer
def _icon_poly(pts):  # Icon's 0..1, y down -> key units about the middle
    return _ccw([((x - 0.5) * 0.44, (0.5 - y) * 0.44) for x, y in pts])


lip("ShipLip", F_SHIPKEY, KEYLOOP, desk_root, 0.07, 0.05, "bronze")
key("Ship", F_SHIPKEY, desk_root, [], [_icon_poly([(0.5, 0.06), (0.64, 0.4), (0.6, 0.9), (0.4, 0.9), (0.36, 0.4)]),
                                       _icon_poly([(0.13, 0.46), (0.3, 0.46), (0.3, 0.86), (0.13, 0.86)]),
                                       _icon_poly([(0.7, 0.46), (0.87, 0.46), (0.87, 0.86), (0.7, 0.86)])])

# the fighter bay: the launch key, raised on the helm (no well: hulls without a bay show the bare desk there)
mod = empty("ModLaunch", F_LAUNCH, desk_root)
lip("LaunchLip", F_LAUNCH, KEYLOOP, mod, 0.07, 0.05, "bronze")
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


MOVING = ["Stick", "Chart", "View", "Ship", "ModFire", "ModFold"]
# (baked alone over the desk, casting nothing on it; the launch key with them, so hulls without a bay show bare desk)
BLANKS = ["BlankFireSocket", "BlankLeverSocket", "PlateShutter", "ModLaunch"]
PLATES = ["Plate"]  # (baked standing up, alone over the desk: it casts nothing on the desk's own bake)


def meshes_under(name):
    return [o for o in bpy.data.objects[name].children_recursive if o.type == "MESH"]


parts = [o for n in MOVING for o in meshes_under(n)]
blanks = [o for n in BLANKS for o in meshes_under(n)]
plates = [o for n in PLATES for o in meshes_under(n)]
static = [o for o in bpy.data.objects if o.type == "MESH" and o not in parts and o not in blanks and o not in plates
          and o.name != "Screen"]
every = static + parts + blanks + plates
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

# The cast shelves' tops are mapped as the game's camera sees them (each texel about the same size on screen, no seams
# across a panel: smart-project seams baked as dark cracks), into the top DESK_V of the atlas; past the portrait frame
# (the ends a wide screen shows) squeezed into a margin. Faces turned from the camera get no room. Everything else is
# unwrapped and packed into the rest.
from bpy_extras.object_utils import world_to_camera_view

DESK_V = 0.55
DESK_WIDE = 1.14  # the tops are mapped straight (unsqueezed) over this much the frame's width: a strip wider than
# CAM_ASPECT shows past the frame's ends (2026-12-23)
# The glb must import with meshes/generate_lods=false: the tops' UVs are the camera's view, and Godot's simplified LOD
# meshes, picked because the console view is small, stretch them over the black under the stick's lip and the slots
casts = [s[0] for s in SECTIONS]
others = [o for o in every if o not in casts]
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


def _squeeze(t, m):
    """0..1 kept (shrunk into m..1-m); outside it folded softly into the margins."""
    if t < 0.0:
        return m * math.exp(t / (m * 4.0)) * 0.98
    if t > 1.0:
        return 1.0 - m * math.exp((1.0 - t) / (m * 4.0)) * 0.98
    return m + t * (1.0 - 2 * m)


bpy.context.view_layer.update()
for o in casts:
    me = o.data
    uv = me.uv_layers.active.data if me.uv_layers else me.uv_layers.new().data
    mw = o.matrix_world
    nm = mw.to_3x3()
    for p in me.polygons:
        c = mw @ p.center
        n = (nm @ p.normal).normalized()
        away = n.dot((cam_pos - c).normalized()) < 0.02
        pts = [world_to_camera_view(scene, cam, c)] if away else None
        for i in p.loop_indices:
            q = pts[0] if away else world_to_camera_view(scene, cam, mw @ me.vertices[me.loops[i].vertex_index].co)
            uv[i].uv = (_squeeze(0.5 + (q.x - 0.5) / DESK_WIDE, 0.08), 1.0 - DESK_V + 0.003 + _squeeze(q.y, 0.05) * (DESK_V - 0.006))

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
    sun_data.energy = 2.4
    sun_data.angle = math.radians(5)
    sun_data.color = (1.0, 0.95, 0.88)  # near neutral: the planet view must not tint it brown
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
    jl = joined(plates, "BakePlate")
    for o in every:
        o.hide_render = True
    # the desk with the controls standing on it (their shadows land on it); the controls on the desk; the covers alone;
    # the plate standing up over the desk
    for k, (g, shown) in enumerate(((js, (jp,)), (jp, (js,)), (jb, (js,)), (jl, (js,)))):
        for o in (js, jp, jb, jl):
            o.hide_render = not (o is g or o in shown)
        _active(g)
        print("BAKE", g.name, flush=True)
        bpy.ops.object.bake(type="COMBINED", pass_filter={"DIRECT", "INDIRECT", "DIFFUSE", "GLOSSY", "EMIT"},
                            use_clear=(k == 0), margin=4)
    os.makedirs(os.path.dirname(ATLAS), exist_ok=True)
    img.filepath_raw = ATLAS
    img.file_format = "PNG"
    img.save()
    for o in (js, jp, jb, jl):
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

# the two side groups, so a wide screen can slide the helm into the left corner and the rack into the right (the
# split layout held sideways): SideL holds everything standing left of the centre shelf, SideR everything right
side_l = empty("SideL", (0.0, 0.0, 0.0), desk_root)
side_r = empty("SideR", (0.0, 0.0, 0.0), desk_root)
for o in list(desk_root.children):
    if o in (side_l, side_r) or o.name == "DeskUnder" or o.type not in ("MESH", "EMPTY"):
        continue
    if o.type == "MESH":
        cx = sum((o.matrix_world @ Vector(c)).x for c in o.bound_box) / 8
    else:
        cx = o.matrix_world.translation.x
    if abs(cx) > 1.5:
        mw = o.matrix_world.copy()
        o.parent = side_l if cx < 0 else side_r
        o.matrix_parent_inverse = Matrix.Identity(4)
        o.matrix_world = mw
os.makedirs(os.path.dirname(GLB), exist_ok=True)
os.makedirs(os.path.dirname(BLEND), exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
_plate_hi = plate_pivot.matrix_world.copy()
plate_pivot.matrix_world = bpy.data.objects["PlateLo"].matrix_world.copy()  # exported folded away
bpy.context.view_layer.update()
if not DRY:  # (--dry: pictures only, nothing the game reads is written)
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
    if "--plate-up" in ARGS:  # (the pictures with the plate standing and the shutter open)
        plate_pivot.matrix_world = _plate_hi
        shutter.rotation_euler = (math.radians(-105), 0, 0)
        bpy.context.view_layer.update()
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
