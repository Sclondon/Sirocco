"""Builds the flight console v3 (the approved concept art/concept/ui/03_flight_console.jpeg): one cast, sand-worn ceramic
body in three housings, everything that moves in dark bronze.

    blender -b --factory-startup --python tools/build_console_v3.py [-- --no-bake] [--samples N] [--look <dir>]

Writes assets/models/console_v3.glb, assets/console/console_v3_atlas.png and art/console/console_v3.blend.
(v2, the dark glossy one, is built by tools/build_console.py; retired when v3 is hooked up.)

The coordinator's brief (2026-12-23, the user approved the concept): take from the picture the ceramic body, bronze
moving parts, a thick collar standing up round a near-black radar glass, two heavy rockers under it (layer down, up),
a stick in a sunk socket, a tall lever in a deep channel (flips UP to fold) with small lamps beside it; make the drum a
guarded fire trigger that plainly says fire; no windows or cockpit frame; push the forms stranger, carved and
monumental, "a more brutalist, otherworldly vibe"; few screws and seams; big forms, little fine detail.
Claude's picks: the radar glass is a squircle (between round and square: ~80% of the old screen's area, where a round
glass would keep ~60%), GLASS_N 2 makes it round; each housing rises toward the middle, so the three read as one
mass; low tongues behind the centre housing run in behind the side housings, so they look joined when close and
stay finished when the layout spreads them apart (nothing is ever stretched).

Three housings, origin at the middle of each foot, face toward -Y (Godot's +Z, the camera), Z up; the face is y = FACE.
Parts by name (moving parts are empties on their pivots, meshes under them):
  Helm    > Stick (pivot: the ball in its socket; the grip rests tilted up STICK_TILT), HullLamp (> HullLampGlow),
            Chart, View (keys: push in along +Y; > <Key>Glow, the raised symbol)
  Centre  > Screen (squircle, own 0..1 UV over its bounding box, material "screen"), LayerDown, LayerUp (rockers:
            hinge along X at their middle; > <Key>Plate0..2 top to bottom, <Key>Sign the chevron: glow parts)
  Rack    > BlankFireSocket, BlankLeverSocket, BlankKeySocket1 (covers shown where nothing is fitted)
            ModFire   > FireGuard (a bail hinged along X at its top: tips back while firing), Fire (the trigger:
                        sinks along +Y; > FireGlow, the red face)
            ModFold   > FoldLamp1..5 (> FoldLamp<n>Glow), FoldHi, FoldLo (markers), FoldLever (at FoldHi)
            ModLaunch > Launch (a key)
Materials in the glb: "ceramic", "bronze" (both read the one atlas) and "screen". Meshes named ...Glow, ...Plate<n>
and ...Sign are the parts a lamp or symbol light is added to (their own material copies in the game).
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
GLB = os.path.join(ROOT, "assets", "models", "console_v3.glb")
ATLAS = os.path.join(ROOT, "assets", "console", "console_v3_atlas.png")
BLEND = os.path.join(ROOT, "art", "console", "console_v3.blend")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
BAKE = "--no-bake" not in ARGS
SAMPLES = int(ARGS[ARGS.index("--samples") + 1]) if "--samples" in ARGS else 64
LOOK = ARGS[ARGS.index("--look") + 1] if "--look" in ARGS else ""
ATLAS_SIZE = 1024

# shared with scripts/ui/console_model.gd (printed as the CONSOLE line at the end)
SIDE_WIDE = 2.05
SIDE_TALL = 2.4
MID_WIDE = 2.9
MID_TALL = 3.2
FACE = -0.02
GLASS_W = 2.24      # the radar glass's width and height (its bounding box: the screen picture's 0..1, 512:389)
GLASS_H = 1.70
GLASS_Z = 1.93      # its middle
GLASS_N = 3.2       # squircle power: 2 round, higher squarer
SCREEN_Y = FACE + 0.06  # the glass's depth (Blender y; Godot z = -SCREEN_Y)
DEPTH = 0.5
STICK_AT = (0.0, 0.82)
STICK_TILT = 30.0   # degrees the grip rests tipped up from straight at the camera
FIRE_AT = (-0.3, 0.86)
LAUNCH_AT = (-0.3, 1.82)
CHANNEL_X = 0.66
LEVER_HI = 1.8
LEVER_LO = 0.5
LAMP_X = 0.38
KEY = 0.46
KEYS_Z = 1.82       # the helm's chart and view keys
CHART_X = -0.42
VIEW_X = 0.48
ROCKER_X = 0.55
ROCKER_Z = 0.44
ROCKER = 0.58
CHAMFER = 0.3       # the outer top corner of each side housing, cut off
BROW = 0.12         # the heavy brow along the side housings' tops

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
coll = scene.collection
cutters = bpy.data.collections.new("cutters")
coll.children.link(cutters)


# ---------------------------------------------------------------- materials (for the bake only)

def _wear(nt, width=0.03):
    """0 on flat faces, 1 on the rounded edges."""
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.inputs["Radius"].default_value = width
    bev.samples = 8
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs["Normal"], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    edge = nt.nodes.new("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.99
    edge.inputs["From Max"].default_value = 0.9
    edge.clamp = True
    nt.links.new(dot.outputs["Value"], edge.inputs["Value"])
    return edge.outputs["Result"]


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


def _noise(nt, scale, detail=4.0, lo=0.4, hi=0.7):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    r = nt.nodes.new("ShaderNodeMapRange")
    r.inputs["From Min"].default_value = lo
    r.inputs["From Max"].default_value = hi
    r.clamp = True
    nt.links.new(n.outputs["Fac"], r.inputs["Value"])
    return r.outputs["Result"]


def _cavity(nt, dist=0.12):
    """1 in the open, toward 0 in creases and wells."""
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = dist
    ao.samples = 12
    return ao.outputs["AO"]


def surface(name, base, stain=None, grime=None, edge=None, metal=0.0, rough=0.6, noise=6.0):
    """base, faintly stained toward `stain` in blotches, `grime` in creases, `edge` on the worn edges."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    col = _mix(nt, base, (base[0] * 0.93, base[1] * 0.92, base[2] * 0.9), _noise(nt, noise * 3, 6, 0.3, 0.7))
    if stain:
        col = _mix(nt, col, stain, _noise(nt, noise, 5, 0.52, 0.75))
    if grime:
        inv = nt.nodes.new("ShaderNodeMath")
        inv.operation = "SUBTRACT"
        inv.inputs[0].default_value = 1.0
        nt.links.new(_cavity(nt), inv.inputs[1])
        col = _mix(nt, col, grime, inv.outputs[0])
    if edge:
        col = _mix(nt, col, edge, _wear(nt))
    nt.links.new(col, b.inputs["Base Color"])
    return mat


M = {
    # sand-worn cast ceramic: cream, sand settled in the creases, worn paler on the edges
    "ceramic": surface("ceramic", (0.70, 0.58, 0.42), stain=(0.50, 0.38, 0.24), grime=(0.26, 0.18, 0.11),
                       edge=(0.80, 0.74, 0.62), rough=0.75, noise=3.0),
    "ceramic_d": surface("ceramic_d", (0.20, 0.15, 0.10), stain=(0.30, 0.22, 0.13), grime=(0.06, 0.045, 0.035),
                         rough=0.85, noise=5.0),
    # dark bronze, rubbed bright on the edges
    "bronze": surface("bronze", (0.22, 0.13, 0.065), stain=(0.12, 0.08, 0.05), grime=(0.05, 0.035, 0.025),
                      edge=(0.62, 0.40, 0.22), metal=1.0, rough=0.42, noise=8.0),
    "bronze_b": surface("bronze_b", (0.50, 0.32, 0.16), edge=(0.85, 0.62, 0.38), metal=1.0, rough=0.3, noise=10.0),
    "enamel": surface("enamel", (0.42, 0.045, 0.02), stain=(0.30, 0.03, 0.015), edge=(0.75, 0.25, 0.12), rough=0.35,
                      noise=8.0),
    "lamp": surface("lamp", (0.10, 0.07, 0.14), rough=0.15, noise=12.0),
    "glass_d": surface("glass_d", (0.012, 0.014, 0.016), rough=0.2, noise=12.0),
}
SCREEN_MAT = bpy.data.materials.new("screen")
BRONZE_KEYS = {"bronze", "bronze_b", "enamel", "lamp"}  # bake materials that become "bronze" in the glb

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


def extrude(bm, poly, y0, y1, key):
    """A closed prism from a polygon in (x, z), from y0 to y1."""
    a = [bm.verts.new((x, y0, z)) for x, z in poly]
    b = [bm.verts.new((x, y1, z)) for x, z in poly]
    caps = [bm.faces.new(list(reversed(a))), bm.faces.new(b)]
    n = len(poly)
    sides = [bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for i in range(n)]
    res = bmesh.ops.triangulate(bm, faces=caps, quad_method="BEAUTY", ngon_method="EAR_CLIP")
    fs = list(res["faces"]) + sides
    tag(fs, key)
    outward(bm, fs)
    return fs


def box(bm, cx, cz, w, h, y0, y1, key):
    return extrude(bm, [(cx - w / 2, cz - h / 2), (cx + w / 2, cz - h / 2), (cx + w / 2, cz + h / 2),
                        (cx - w / 2, cz + h / 2)], y0, y1, key)


def squircle(cx, cz, hw, hh, n, count=48):
    pts = []
    for i in range(count):
        t = 2 * math.pi * i / count
        c, s = math.cos(t), math.sin(t)
        pts.append((cx + hw * math.copysign(abs(c) ** (2 / n), c), cz + hh * math.copysign(abs(s) ** (2 / n), s)))
    return pts


def circle(cx, cz, r, count=24):
    return squircle(cx, cz, r, r, 2.0, count)


def sweep(bm, loop, prof, key, k=None):
    """A closed ring: the closed profile [(d out from the loop, y)] carried round the closed loop [(x, z)] (CCW);
    k(x, z): how much thicker (d > 0) the ring is at that point of the loop."""
    n = len(loop)
    rings = []
    for i in range(n):
        p0, p1 = Vector(loop[i - 1]), Vector(loop[(i + 1) % n])
        t = (p1 - p0).normalized()
        out = Vector((t.y, -t.x))
        x, z = loop[i]
        kk = k(x, z) if k else 1.0
        rings.append([bm.verts.new((x + out.x * d * (kk if d > 0 else 1.0), y, z + out.y * d * (kk if d > 0 else 1.0)))
                      for d, y in prof])
    m = len(prof)
    fs = []
    for i in range(n):
        a, b = rings[i], rings[(i + 1) % n]
        for j in range(m):
            j2 = (j + 1) % m
            fs.append(bm.faces.new((a[j], b[j], b[j2], a[j2])))
    tag(fs, key)
    outward(bm, fs)
    return fs


def revolve(bm, prof, seg, mat, key):
    """A solid of revolution about local Z: prof [(r, z)] from the bottom tip (r 0) to the top tip (r 0)."""
    rings = []
    for r, z in prof:
        if r < 1e-7:
            rings.append([bm.verts.new(mat @ Vector((0, 0, z)))])
        else:
            rings.append([bm.verts.new(mat @ Vector((r * math.cos(2 * math.pi * i / seg),
                                                     r * math.sin(2 * math.pi * i / seg), z))) for i in range(seg)])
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


def strokes(bm, lines, width, y0, y1, key):
    """Raised lines (a symbol): one small prism per segment."""
    for pts, closed in lines:
        segs = list(zip(pts, pts[1:] + ([pts[0]] if closed else [])))
        for (x0, z0), (x1, z1) in segs:
            d = Vector((x1 - x0, z1 - z0))
            if d.length < 1e-6:
                continue
            d.normalize()
            nn = Vector((-d.y, d.x)) * width / 2
            e = d * width * 0.45
            extrude(bm, [(x0 - e.x + nn.x, z0 - e.y + nn.y), (x0 - e.x - nn.x, z0 - e.y - nn.y),
                         (x1 + e.x - nn.x, z1 + e.y - nn.y), (x1 + e.x + nn.x, z1 + e.y + nn.y)], y0, y1, key)


def make(name, build, parent=None, smooth=40.0):
    """A mesh object from a build(bm) that tags faces by material key; built in world place, parented keeping it."""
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


def empty(name, at, parent=None):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.15
    coll.objects.link(e)
    e.location = at
    if parent is not None:
        e.parent = parent
        e.matrix_parent_inverse = parent.matrix_world.inverted()
    bpy.context.view_layer.update()
    return e


def _active(ob):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)


def bevel(ob, width, segments=3, angle=35.0):
    mod = ob.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle)
    mod.harden_normals = False
    _active(ob)
    bpy.ops.object.modifier_apply(modifier="bevel")


def cut(ob, builds):
    """Carves each build(bm) (a closed solid tagged "ceramic_d") out of ob: the walls and floors of the cuts take
    the cutter's dark ceramic."""
    for k, build in enumerate(builds):
        c = make("%s_cut%d" % (ob.name, k), build)
        coll.objects.unlink(c)
        cutters.objects.link(c)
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
    me = ob.data
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(40))


# ---------------------------------------------------------------- shared pieces

def well_cyl(cx, cz, r, deep, count=28):
    return lambda bm: extrude(bm, circle(cx, cz, r, count), FACE - 0.6, FACE + deep, "ceramic_d")


def well_box(cx, cz, w, h, deep, n=6.0, count=32):
    return lambda bm: extrude(bm, squircle(cx, cz, w / 2, h / 2, n, count), FACE - 0.6, FACE + deep, "ceramic_d")


def lip(name, loop, parent, thick=0.12, rise=0.09, key="ceramic"):
    """A raised rounded lip round a well (its inner edge on the loop, dipping into the well a little)."""
    prof = [(-0.01, FACE + 0.06), (-0.01, FACE - rise * 0.6), (thick * 0.4, FACE - rise),
            (thick, FACE - rise * 0.3), (thick, FACE + 0.06)]
    return make(name, lambda bm: sweep(bm, loop, prof, key), parent)


def key(name, parent, cx, cz, symbol, size=KEY):
    """A square bronze key in a carved well, with a raised symbol (its own mesh: <name>Glow)."""
    pivot = empty(name, (cx, FACE, cz), parent)
    cap = make(name + "Cap", lambda bm: extrude(bm, squircle(cx, cz, size / 2, size / 2, 5.0, 20), FACE + 0.1,
                                                 FACE - 0.1, "bronze"), pivot)
    bevel(cap, 0.035, 1)
    k = size / 0.5
    make(name + "Glow", lambda bm: strokes(bm, [([(cx + x * k, cz + z * k) for x, z in pts], c) for pts, c in symbol],
                                           0.055 * k, FACE - 0.125, FACE - 0.09, "bronze_b"), pivot)
    return pivot


def rhombus(cx, cz, w, h):
    return [(cx - w / 2, cz), (cx, cz - h / 2), (cx + w / 2, cz), (cx, cz + h / 2)]


def rocker(name, parent, cx, cz, up):
    """A heavy bronze rocker in its own well: proud at the end it points to; hinged along X at its middle. Its face
    carries three stacked plates (Plate0..2, top to bottom) and a chevron (Sign) toward its layer."""
    pivot = empty(name, (cx, FACE + 0.06, cz), parent)
    s = 1 if up else -1
    w, h = ROCKER, ROCKER
    # side profile in (y, z): flat face, the pointing end raised into a heel
    lo, hi = FACE - 0.07, FACE - 0.19
    if up:
        prof = [(FACE + 0.12, cz - h / 2), (FACE + 0.12, cz + h / 2), (hi, cz + h / 2), (hi - 0.02, cz + h / 2 - 0.12),
                (lo, cz - h / 2 + 0.04), (lo + 0.02, cz - h / 2)]
    else:
        prof = [(FACE + 0.12, cz - h / 2), (hi, cz - h / 2), (hi - 0.02, cz - h / 2 + 0.12), (lo, cz + h / 2 - 0.04),
                (lo + 0.02, cz + h / 2), (FACE + 0.12, cz + h / 2)]

    def body(bm):
        a = [bm.verts.new((cx - w / 2, y, z)) for y, z in prof]
        b = [bm.verts.new((cx + w / 2, y, z)) for y, z in prof]
        caps = [bm.faces.new(a), bm.faces.new(list(reversed(b)))]
        n = len(prof)
        sides = [bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n])) for i in range(n)]
        res = bmesh.ops.triangulate(bm, faces=caps, quad_method="BEAUTY", ngon_method="EAR_CLIP")
        fs = list(res["faces"]) + sides
        tag(fs, "bronze")
        outward(bm, fs)

    ob = make(name + "Body", body, pivot)
    bevel(ob, 0.03, 2, 30)

    # the face's depth at height z (the slope between heel and toe), for the relief
    def face_y(z):
        t = (z - (cz - h / 2)) / h
        return (lo + (hi - lo) * t) if up else (hi + (lo - hi) * t)

    sx = cx - 0.07
    for i in range(3):
        pz = cz + 0.14 - i * 0.13
        y = face_y(pz) - 0.0
        make("%sPlate%d" % (name, i),
             lambda bm, pz=pz, y=y: extrude(bm, rhombus(sx, pz, 0.30, 0.1), y + 0.03, y - 0.028, "bronze_b"), pivot)
    ch = [(cx + 0.1, cz - s * 0.07), (cx + 0.18, cz + s * 0.11), (cx + 0.26, cz - s * 0.07)]
    yc = face_y(cz)
    make(name + "Sign", lambda bm: strokes(bm, [(ch, False)], 0.075, yc - 0.028, yc + 0.03, "bronze_b"), pivot)
    return pivot


def housing_body(name, root, poly, x, cuts, extras):
    def b(bm):
        extrude(bm, [(x + px, pz) for px, pz in poly], FACE, DEPTH, "ceramic")
    body = make(name + "Body", b, root)
    bevel(body, 0.11, 1, 35)
    cut(body, cuts)
    for e in extras:
        e()
    return body


# ---------------------------------------------------------------- the helm (left)

HX = -(SIDE_WIDE + MID_WIDE) / 2 - 0.1
RX = (SIDE_WIDE + MID_WIDE) / 2 + 0.1
SW2 = SIDE_WIDE / 2
helm = empty("Helm", (HX, 0.0, 0.0))
sx, sz = HX + STICK_AT[0], STICK_AT[1]
kxl, kxr, kz = HX + CHART_X, HX + VIEW_X, KEYS_Z
hl = ((kxl + kxr) / 2, SIDE_TALL - BROW / 2 - 0.01)  # the hull lamp: a red bead set in the brow between the keys
BOWL = 0.52


def side_outline(outer):
    """A side housing's outline (relative x): the outer top corner cut off; outer -1 for the helm, 1 for the rack."""
    pts = [(-SW2, 0), (SW2, 0), (SW2, SIDE_TALL), (-SW2 + CHAMFER, SIDE_TALL), (-SW2, SIDE_TALL - CHAMFER)]
    if outer == 1:
        pts = [(-x, z) for x, z in reversed(pts)]
    return pts


def brow(name, x, outer, parent):
    """The heavy brow along a side housing's top and down its cut corner, standing forward of the face."""
    k = BROW * math.sqrt(2.0)
    pts = [(-SW2, SIDE_TALL - CHAMFER), (-SW2 + CHAMFER, SIDE_TALL), (SW2, SIDE_TALL), (SW2, SIDE_TALL - BROW),
           (-SW2 + CHAMFER + BROW * 0.41, SIDE_TALL - BROW), (-SW2, SIDE_TALL - CHAMFER - k)]
    if outer == 1:
        pts = [(-px, pz) for px, pz in reversed(pts)]
    ob = make(name, lambda bm: extrude(bm, [(x + px, pz) for px, pz in pts], FACE - 0.12, FACE + 0.1, "ceramic"), parent)
    bevel(ob, 0.04, 2)


def helm_extras():
    # a thick foot, a pilaster up the outer side and a brow over the top: the cast's heavy frame
    f = make("HelmFoot", lambda bm: box(bm, HX, 0.08, SIDE_WIDE - 0.16, 0.16, FACE - 0.07, FACE + 0.1, "ceramic"), helm)
    bevel(f, 0.05, 1)
    p = make("HelmPier", lambda bm: extrude(bm, [(HX - SW2 + 0.06, 0.1), (HX - SW2 + 0.26, 0.1), (HX - SW2 + 0.22, 1.5),
                                                  (HX - SW2 + 0.06, 1.66)], FACE - 0.06, FACE + 0.1, "ceramic"), helm)
    bevel(p, 0.05, 1)
    brow("HelmBrow", HX, -1, helm)
    lip("HelmBowlLip", circle(sx, sz, BOWL, 24), helm, thick=0.15, rise=0.11)
    for kx in (kxl, kxr):
        lip("HelmKeyLip%d" % int(kx > HX), squircle(kx, kz, KEY / 2 + 0.05, KEY / 2 + 0.05, 5.0, 20), helm, 0.07, 0.05)


housing_body("Helm", helm, side_outline(-1), HX,
             [well_cyl(sx, sz, BOWL, 0.3, 40),
              well_box(kxl, kz, KEY + 0.1, KEY + 0.1, 0.13), well_box(kxr, kz, KEY + 0.1, KEY + 0.1, 0.13)],
             [helm_extras])

# the stick: a bronze ball in the socket, a short shaft, a sculpted grip tipped up toward the top
stick = empty("Stick", (sx, FACE + 0.12, sz), helm)
P = Vector((sx, FACE + 0.12, sz))
D = Vector((0.0, -math.cos(math.radians(STICK_TILT)), math.sin(math.radians(STICK_TILT))))
make("StickBall", lambda bm: revolve(bm, [(0, -0.27), (0.16, -0.22), (0.25, -0.1), (0.27, 0.0), (0.24, 0.12),
                                          (0.14, 0.23), (0, 0.27)], 14, aim(P, D), "bronze"), stick)
make("StickShaft", lambda bm: rod(bm, P + D * 0.2, P + D * 0.66, 0.11, 0.095, 12, "bronze"), stick)
make("StickGrip", lambda bm: revolve(bm, [(0, 0.0), (0.15, 0.0), (0.21, 0.06), (0.19, 0.18), (0.17, 0.28), (0.21, 0.38),
                                          (0.25, 0.47), (0.24, 0.55), (0.15, 0.61), (0, 0.62)], 12,
                                     aim(P + D * 0.6, D), "bronze"), stick)
make("StickThumb", lambda bm: rod(bm, P + D * 1.16 + Vector((0.07, 0, 0.06)), P + D * 1.25 + Vector((0.07, 0, 0.06)),
                                  0.065, 0.06, 10, "bronze_b"), stick)

lamp = empty("HullLamp", (hl[0], FACE - 0.12, hl[1]), helm)
make("HullLampGlow", lambda bm: revolve(bm, [(0, 0.1), (0.075, 0.1), (0.075, 0.0), (0.055, -0.04), (0, -0.055)], 12,
                                        aim((hl[0], FACE - 0.12, hl[1]), (0, 1, 0)), "lamp"), lamp)

orbit = circle(0, 0, 0.16, 16)
key("Chart", helm, kxl, kz, [(orbit, True), ([(-0.03, 0.0), (0.03, 0.0)], False), ([(0.13, 0.08), (0.17, 0.12)], False)])
key("View", helm, kxr, kz, [([(0.0, 0.17), (0.11, -0.1), (0.0, -0.04), (-0.11, -0.1)], True),
                             ([(-0.19, 0.12), (-0.19, 0.19), (-0.12, 0.19)], False),
                             ([(0.19, -0.12), (0.19, -0.19), (0.12, -0.19)], False)])

# ---------------------------------------------------------------- the centre: the radar under its collar, the rockers

centre = empty("Centre", (0.0, 0.0, 0.0))
MW2 = MID_WIDE / 2
gloop = squircle(0.0, GLASS_Z, GLASS_W / 2, GLASS_H / 2, GLASS_N, 32)
arc = [p for p in squircle(0.0, GLASS_Z, MW2, MID_TALL - GLASS_Z - 0.02, GLASS_N, 64) if p[1] >= GLASS_Z - 1e-6]
arc.sort(key=lambda p: -p[0])
centre_poly = [(-MW2, 0.0), (MW2, 0.0)] + arc


def centre_extras():
    f = make("CentreFoot", lambda bm: box(bm, 0.0, 0.08, MID_WIDE - 0.16, 0.16, FACE - 0.07, FACE + 0.1, "ceramic"), centre)
    bevel(f, 0.05, 1)
    # tongues behind the side housings: joined when close, finished ends when spread
    for s in (-1, 1):
        t = make("CentreTongue%d" % (s + 1), lambda bm, s=s: box(bm, s * (MW2 + 0.3), 0.62, 0.9, 1.1, 0.12, DEPTH - 0.04,
                                                                "ceramic"), centre)
        bevel(t, 0.08, 2)
        # buttresses down from the collar
        bu = make("CentreButtress%d" % (s + 1),
                  lambda bm, s=s: extrude(bm, [(s * 1.0, 0.12), (s * 1.4, 0.12), (s * 1.4, 1.05), (s * 1.2, 1.3)],
                                          FACE - 0.1, FACE + 0.1, "ceramic"), centre)
        bevel(bu, 0.05, 1)

    # the collar: a thick ring standing up round the glass, heavier over the top like a brow, and a thin bronze bezel
    def heavy(x, z):
        u = (z - GLASS_Z) / (GLASS_H / 2)
        return 1.0 + 0.65 * u * u if u > 0 else 1.0 - 0.25 * u * u
    prof = [(0.03, FACE + 0.1), (0.03, FACE - 0.12), (0.08, FACE - 0.21), (0.17, FACE - 0.24), (0.23, FACE - 0.16),
            (0.25, FACE - 0.03), (0.22, FACE + 0.1)]
    make("RadarCollar", lambda bm: sweep(bm, gloop, prof, "ceramic", heavy), centre)
    bz = [(-0.025, FACE + 0.1), (-0.025, FACE - 0.05), (0.04, FACE - 0.07), (0.04, FACE + 0.1)]
    make("RadarBezel", lambda bm: sweep(bm, gloop, bz, "bronze"), centre)
    for s in (-1, 1):
        lip("RockerLip%d" % (s + 1), squircle(s * ROCKER_X, ROCKER_Z, ROCKER / 2 + 0.06, ROCKER / 2 + 0.06, 5.0, 20),
            centre, 0.08, 0.06)


housing_body("Centre", centre, centre_poly, 0.0,
             [lambda bm: extrude(bm, gloop, FACE - 0.6, SCREEN_Y + 0.05, "glass_d"),
              well_box(-ROCKER_X, ROCKER_Z, ROCKER + 0.12, ROCKER + 0.12, 0.2),
              well_box(ROCKER_X, ROCKER_Z, ROCKER + 0.12, ROCKER + 0.12, 0.2)],
             [centre_extras])

# the glass: a squircle facing the camera, its own UV over the bounding box (not in the atlas)
bm = bmesh.new()
mid = bm.verts.new((0.0, SCREEN_Y, GLASS_Z))
ring = [bm.verts.new((x, SCREEN_Y, z)) for x, z in gloop]
uvl = bm.loops.layers.uv.new("UVMap")
for i in range(len(ring)):
    f = bm.faces.new((mid, ring[i], ring[(i + 1) % len(ring)]))
    for loop in f.loops:
        v = loop.vert.co
        loop[uvl].uv = ((v.x + GLASS_W / 2) / GLASS_W, (v.z - (GLASS_Z - GLASS_H / 2)) / GLASS_H)
me = bpy.data.meshes.new("Screen")
bm.to_mesh(me)
bm.free()
me.materials.append(SCREEN_MAT)
screen = bpy.data.objects.new("Screen", me)
coll.objects.link(screen)
screen.parent = centre
screen.matrix_parent_inverse = centre.matrix_world.inverted()

rocker("LayerDown", centre, -ROCKER_X, ROCKER_Z, False)
rocker("LayerUp", centre, ROCKER_X, ROCKER_Z, True)

# ---------------------------------------------------------------- the rack (right): sockets, fire, fold lever, launch

rack = empty("Rack", (RX, 0.0, 0.0))
fx, fz = RX + FIRE_AT[0], FIRE_AT[1]
cxl = RX + CHANNEL_X
lx = RX + LAMP_X
lkx, lkz = RX + LAUNCH_AT[0], LAUNCH_AT[1]
lmid = (LEVER_LO + LEVER_HI) / 2
llen = LEVER_HI - LEVER_LO
FIRE_R = 0.46
lamp_z = [LEVER_LO + 0.06 + (llen - 0.12) * k / 4 for k in range(5)]


def rack_extras():
    f = make("RackFoot", lambda bm: box(bm, RX, 0.08, SIDE_WIDE - 0.16, 0.16, FACE - 0.07, FACE + 0.1, "ceramic"), rack)
    bevel(f, 0.05, 1)
    p = make("RackPier", lambda bm: extrude(bm, [(RX + SW2 - 0.06, 0.1), (RX + SW2 - 0.06, 1.66), (RX + SW2 - 0.16, 1.52),
                                                  (RX + SW2 - 0.18, 0.1)], FACE - 0.06, FACE + 0.1, "ceramic"), rack)
    bevel(p, 0.04, 1)
    brow("RackBrow", RX, 1, rack)


housing_body("Rack", rack, side_outline(1), RX,
             [well_cyl(fx, fz, FIRE_R, 0.17, 36), well_box(cxl, lmid, 0.2, llen + 0.3, 0.4, 8.0, 32),
              well_box(lkx, lkz, KEY + 0.1, KEY + 0.1, 0.13),
              lambda bm: box(bm, lx, lmid, 0.035, llen - 0.12, FACE - 0.6, FACE + 0.025, "ceramic_d")]
             + [well_cyl(lx, z, 0.07, 0.05, 14) for z in lamp_z],
             [rack_extras])

# blank covers (shown where nothing is fitted)
blank = empty("BlankFireSocket", (fx, FACE, fz), rack)
b = make("BlankFirePlug", lambda bm: extrude(bm, circle(fx, fz, FIRE_R - 0.01, 28), FACE + 0.16, FACE - 0.03, "ceramic"), blank)
bevel(b, 0.04, 1)
make("BlankFireMark", lambda bm: extrude(bm, circle(fx, fz, 0.12, 20), FACE - 0.02, FACE - 0.06, "ceramic"), blank)
blank = empty("BlankLeverSocket", (cxl, FACE, lmid), rack)
b = make("BlankLeverSlab", lambda bm: extrude(bm, squircle((lx + cxl) / 2 + 0.03, lmid, 0.31, llen / 2 + 0.25, 6.0, 32),
                                              FACE + 0.02, FACE - 0.05, "ceramic"), blank)
bevel(b, 0.03, 1)
blank = empty("BlankKeySocket1", (lkx, FACE, lkz), rack)
b = make("BlankKeyPlug", lambda bm: extrude(bm, squircle(lkx, lkz, KEY / 2 + 0.04, KEY / 2 + 0.04, 5.0, 28), FACE + 0.12,
                                            FACE - 0.02, "ceramic"), blank)
bevel(b, 0.03, 1)

# guns: the guarded fire trigger
mod = empty("ModFire", (fx, FACE, fz), rack)
lip("FireLip", circle(fx, fz, FIRE_R, 24), mod, thick=0.12, rise=0.1)
fire = empty("Fire", (fx, FACE, fz), mod)
t = make("FireTrigger", lambda bm: extrude(bm, circle(fx, fz, FIRE_R - 0.06, 28), FACE + 0.16, FACE - 0.2, "bronze"), fire)
bevel(t, 0.04, 1)
make("FireGlow", lambda bm: extrude(bm, circle(fx, fz, 0.3, 32), FACE - 0.19, FACE - 0.23, "enamel"), fire)
cross = [(circle(fx, fz, 0.17, 20), True)] + [([(fx + 0.07 * math.cos(a), fz + 0.07 * math.sin(a)),
                                                (fx + 0.26 * math.cos(a), fz + 0.26 * math.sin(a))], False)
                                              for a in (0, math.pi / 2, math.pi, 3 * math.pi / 2)]
make("FireSign", lambda bm: strokes(bm, cross, 0.05, FACE - 0.255, FACE - 0.215, "bronze_b"), fire)
# the guard: a bronze bail hinged above the trigger, its hoop standing in front of it
HINGE = Vector((fx, FACE - 0.06, fz + FIRE_R + 0.04))
guard = empty("FireGuard", tuple(HINGE), mod)


def guard_mesh(bm):
    R, r = FIRE_R + 0.02, 0.045
    y = FACE - 0.36
    segs, cs = 16, 6
    rings = []
    for i in range(segs):
        a = 2 * math.pi * i / segs
        c = Vector((math.cos(a), 0.0, math.sin(a)))
        rings.append([bm.verts.new(Vector((fx, y, fz)) + c * (R + r * math.cos(2 * math.pi * k / cs))
                                   + Vector((0, r * math.sin(2 * math.pi * k / cs), 0))) for k in range(cs)])
    fs = []
    for i in range(segs):
        A, B = rings[i], rings[(i + 1) % segs]
        for k in range(cs):
            fs.append(bm.faces.new((A[k], A[(k + 1) % cs], B[(k + 1) % cs], B[k])))
    tag(fs, "bronze")
    outward(bm, fs)
    for s in (-1, 1):
        a = math.radians(90 - 40 * s)
        top = Vector((fx + R * math.cos(a), y, fz + R * math.sin(a)))
        rod(bm, Vector((top.x, HINGE.y, HINGE.z)), top, 0.05, 0.045, 10, "bronze")
    rod(bm, Vector((fx - R * 0.66, HINGE.y, HINGE.z)), Vector((fx + R * 0.66, HINGE.y, HINGE.z)), 0.06, 0.06, 12, "bronze")


make("FireGuardBail", guard_mesh, guard)

# the fold drive: a lever in a deep channel, five lamps beside it
mod = empty("ModFold", (cxl, FACE, lmid), rack)
lip("FoldLip", squircle(cxl, lmid, 0.1, llen / 2 + 0.15, 8.0, 32), mod, thick=0.09, rise=0.08)
empty("FoldHi", (cxl, FACE, LEVER_HI), mod)
empty("FoldLo", (cxl, FACE, LEVER_LO), mod)
for k, z in enumerate(lamp_z):
    lp = empty("FoldLamp%d" % (k + 1), (lx, FACE, z), mod)
    make("FoldLamp%dGlow" % (k + 1), lambda bm, z=z: revolve(bm, [(0, 0.1), (0.06, 0.1), (0.06, 0.0), (0.045, -0.035),
                                                                  (0, -0.05)], 12, aim((lx, FACE, z), (0, 1, 0)), "lamp"), lp)
lever = empty("FoldLever", (cxl, FACE, LEVER_HI), mod)
c = make("FoldCarriage", lambda bm: box(bm, cxl, LEVER_HI, 0.15, 0.22, FACE + 0.3, FACE - 0.04, "bronze"), lever)
bevel(c, 0.03, 2)
make("FoldStem", lambda bm: rod(bm, (cxl, FACE, LEVER_HI), (cxl, FACE - 0.5, LEVER_HI + 0.04), 0.065, 0.055, 12, "bronze"), lever)
make("FoldGrip", lambda bm: rod(bm, (cxl - 0.24, FACE - 0.52, LEVER_HI + 0.04), (cxl + 0.24, FACE - 0.52, LEVER_HI + 0.04),
                                0.085, 0.085, 14, "bronze"), lever)
for s in (-1, 1):
    make("FoldKnob%d" % (s + 1), lambda bm, s=s: revolve(bm, [(0, 0), (0.1, 0.0), (0.105, 0.05), (0.08, 0.09), (0, 0.1)], 10,
                                                         aim((cxl + s * 0.22, FACE - 0.52, LEVER_HI + 0.04), (s, 0, 0)),
                                                         "bronze"), lever)

# the fighter bay: the launch key
mod = empty("ModLaunch", (lkx, FACE, lkz), rack)
lip("LaunchLip", squircle(lkx, lkz, KEY / 2 + 0.05, KEY / 2 + 0.05, 5.0, 20), mod, 0.07, 0.05)
key("Launch", mod, lkx, lkz, [([(-0.15, -0.13), (0.0, 0.17), (0.15, -0.13), (0.0, -0.05)], True),
                              ([(0.0, -0.2), (0.0, -0.27)], False)])

bpy.data.collections.remove(cutters)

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
    """Pieces wound inside out (negative volume or faces against their neighbours) and open pieces."""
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
    b, o = check(ob)
    bad += b
    opened += o
sn = screen.matrix_world.to_3x3() @ screen.data.polygons[0].normal
if sn.y > -0.9:
    bad += 1
    print("CHECK Screen faces", sn)
print("INSIDE-OUT total", bad, "open", opened)

# ---------------------------------------------------------------- one atlas, baked

bpy.ops.object.select_all(action="DESELECT")
for o in every:
    o.select_set(True)
bpy.context.view_layer.objects.active = every[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
for o in every:
    me = o.data
    uv = me.uv_layers.active.data
    nm = o.matrix_world.to_3x3()
    for p in me.polygons:
        n = (nm @ p.normal).normalized()
        if n.y > 0.6 or n.z < -0.7:  # never seen (backs and undersides): shrunk to a speck of the atlas
            cc = sum((uv[i].uv for i in p.loop_indices), Vector((0.0, 0.0))) / len(p.loop_indices)
            for i in p.loop_indices:
                uv[i].uv = cc + (uv[i].uv - cc) * 0.06
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
bpy.ops.object.mode_set(mode="OBJECT")

img = bpy.data.images.new("console_v3_atlas", ATLAS_SIZE, ATLAS_SIZE, alpha=False)
img.generated_color = (0.3, 0.25, 0.2, 1)
for mat in M.values():
    nt = mat.node_tree
    node = nt.nodes.new("ShaderNodeTexImage")
    node.name = "BakeTarget"
    node.image = img
    for n in nt.nodes:
        n.select = False
    node.select = True
    nt.nodes.active = node


def studio_world():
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
    els[0].color = (0.08, 0.07, 0.06, 1)
    els[1].color = (1.0, 0.96, 0.9, 1)
    e = els.new(0.5)
    e.color = (0.45, 0.42, 0.38, 1)
    e = els.new(0.6)
    e.color = (0.9, 0.86, 0.8, 1)
    nt.links.new(mp.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.85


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
    scene.render.bake.margin = 4
    studio_world()
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = 3.4
    sun_data.angle = math.radians(10)
    sun_data.color = (1.0, 0.93, 0.82)
    sun = bpy.data.objects.new("BakeSun", sun_data)
    coll.objects.link(sun)
    sun.rotation_euler = Vector((0.5, 0.62, -0.6)).normalized().to_track_quat("Z", "Y").to_euler()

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
    js, jp, jb = joined(static, "BakeStatic"), joined(parts, "BakeParts"), joined(blanks, "BakeBlanks")
    for o in every:
        o.hide_render = True
    for k, (g, others) in enumerate(((js, (jp, jb)), (jp, (js, jb)), (jb, (js, jp)))):
        for o in others:
            o.hide_render = True
        g.hide_render = False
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

# ---------------------------------------------------------------- the glb: two materials (ceramic, bronze) + screen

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
# the glb's names must be exactly ceramic / bronze: free them from the bake materials first
M["ceramic"].name = "bake_ceramic"
M["bronze"].name = "bake_bronze"
final["ceramic"].name = "ceramic"
final["bronze"].name = "bronze"

os.makedirs(os.path.dirname(GLB), exist_ok=True)
os.makedirs(os.path.dirname(BLEND), exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", export_materials="EXPORT", export_image_format="NONE",
                          export_apply=True, export_yup=True, use_selection=False, export_cameras=False,
                          export_lights=False)
bpy.ops.wm.save_as_mainfile(filepath=BLEND)
tris = 0
for o in every + [screen]:
    o.data.calc_loop_triangles()
    tris += len(o.data.loop_triangles)
print("CONSOLE SIDE_WIDE=%s SIDE_TALL=%s MID_WIDE=%s MID_TALL=%s FACE=%s GLASS_W=%s GLASS_H=%s GLASS_Z=%s GLASS_N=%s SCREEN_Y=%.3f"
      % (SIDE_WIDE, SIDE_TALL, MID_WIDE, MID_TALL, FACE, GLASS_W, GLASS_H, GLASS_Z, GLASS_N, SCREEN_Y))
print("triangles", tris, "objects", len(every) + 1)

# ---------------------------------------------------------------- pictures for checking by eye (backfaces culled)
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
    scr.diffuse_color = (0.02, 0.05, 0.05, 1)
    screen.data.materials[0] = scr
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x, scene.render.resolution_y = 1400, 700
    w = bpy.data.worlds.new("look_bg")
    w.use_nodes = True
    next(n for n in w.node_tree.nodes if n.type == "BACKGROUND").inputs["Color"].default_value = (0.25, 0.1, 0.3, 1)
    scene.world = w
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    coll.objects.link(cam)
    scene.camera = cam
    target = Vector((0, 0.2, 1.4))
    for nm, at in (("front", (0, -16, 1.6)), ("left", (-12, -9, 3.5)), ("right", (12, -9, 3.5)), ("top", (0, -4, 14)),
                   ("back", (0, 16, 2.0)), ("below", (0, -9, -6))):
        cam.location = at
        cam.rotation_euler = (target - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = 50
        scene.render.filepath = os.path.join(LOOK, "console_v3_%s.png" % nm)
        bpy.ops.render.render(write_still=True)
    print("LOOK", LOOK)
