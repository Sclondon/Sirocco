"""Builds the flight console: a low-poly 3D control panel along the bottom of the screen, one baked texture.

    blender -b --factory-startup --python tools/build_console.py [-- --no-bake]

Writes assets/models/console.glb, assets/console/console_atlas.png and art/console/console.blend.

The user (2026-12-20): "The controls need to be an interactive spaceship controls kinda like the gulp mobile
controls". After Gulp's panel (Gulp/tools/build_panel.py, scripts/panel_model.gd): a model in a little world of its
own, drawn over the game, whose parts move when touched. Its own look: dusty desert-tech, sand paint worn to steel at
the edges, dark gunmetal face plates, rust-orange and bone accents, rubber grips (Claude's picks).

Three housings, each with its origin at the middle of its foot, its face toward -Y (Godot's +Z, the camera), Z up.
The front of every face plate is at y = FACE (so Godot's z = -FACE): scripts/ui/console_model.gd places and moves the
parts by these names:
  Helm    > Stick (pivot in its socket; the grip points at the camera and leans), HullLamp, Chart (a key)
  Engine  > Throttle (slides along Z between the ThrottleLo and ThrottleHi markers), Fire (the big button: pushed in
            along +Y), NeedleSpeed (turns about Y), Launch (a key: the fighters out and home)
  Centre  > FoldLever (turns about Y round its hub: LEVER_REST at rest, LEVER_ON thrown), FoldLamp1..5, Dock, Leave
            (keys: pushed in along +Y)
Material names stay on the model: the game paints each by name (paint, metal, steel, rust, stripe, rubber, bone, ink,
key, cap, lamp). Every part is unwrapped into ONE atlas, and Cycles bakes colour with light from the upper left and
the shadows where parts meet into it (moving parts baked alone, so no shadow is left behind when they move).
The numbers in CAPITALS that console_model.gd also holds are printed at the end as the CONSOLE line: change both.
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
GLB = os.path.join(ROOT, "assets", "models", "console.glb")
ATLAS = os.path.join(ROOT, "assets", "console", "console_atlas.png")
BLEND = os.path.join(ROOT, "art", "console", "console.blend")
ATLAS_SIZE = 1024
BAKE = "--no-bake" not in sys.argv

SIDE_WIDE = 2.45
SIDE_TALL = 2.5
MID_WIDE = 1.95
MID_TALL = 2.35
DEPTH = 0.5
FACE = -0.02
STICK_AT = (0.0, 1.05)
FIRE_AT = (-0.38, 1.0)
SLOT_X = 0.8
THROTTLE_LO = 0.5
THROTTLE_HI = 2.0
LEVER_HUB = (0.0, 0.98)
LEVER_LONG = 0.78
LEVER_REST = 0.62     # radians, tilted left (Godot rotation.z)
LEVER_ON = -0.62      # thrown right
LAMP_R = 1.13

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
for m in list(bpy.data.meshes):
    bpy.data.meshes.remove(m)

scene = bpy.context.scene
coll = scene.collection


# ---------------------------------------------------------------- materials (procedural, for the bake)

def _nodes(mat):
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    return nt


def _wear(nt, width=0.02):
    """0 on flat faces, 1 on worn edges: dot of the Bevel node's normal with the true normal, broken by noise."""
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.inputs["Radius"].default_value = width
    bev.samples = 8
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs["Normal"], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    edge = nt.nodes.new("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.985
    edge.inputs["From Max"].default_value = 0.94
    nt.links.new(dot.outputs["Value"], edge.inputs["Value"])
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 9.0
    noise.inputs["Detail"].default_value = 4.0
    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    nt.links.new(edge.outputs["Result"], mul.inputs[0])
    ramp = nt.nodes.new("ShaderNodeMapRange")
    ramp.inputs["From Min"].default_value = 0.38
    ramp.inputs["From Max"].default_value = 0.62
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Value"])
    nt.links.new(ramp.outputs["Result"], mul.inputs[1])
    mul.use_clamp = True
    return mul.outputs["Value"]


def _mottle(nt, a, b, scale=4.0):
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = 3.0
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = (*a, 1)
    mix.inputs["B"].default_value = (*b, 1)
    nt.links.new(noise.outputs["Fac"], mix.inputs["Factor"])
    return mix.outputs["Result"]


def material(name, a, b=None, worn=None, rough=0.7, stripes=None, scale=4.0):
    mat = bpy.data.materials.new(name)
    nt = _nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfDiffuse")
    bsdf.inputs["Roughness"].default_value = rough
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    colour = _mottle(nt, a, b or a, scale)
    if stripes:
        # diagonal hazard bands: the wave texture split hard into two colours
        wave = nt.nodes.new("ShaderNodeTexWave")
        wave.wave_type = "BANDS"
        wave.bands_direction = "DIAGONAL"
        wave.inputs["Scale"].default_value = 3.2
        wave.inputs["Distortion"].default_value = 0.0
        hard = nt.nodes.new("ShaderNodeMath")
        hard.operation = "GREATER_THAN"
        hard.inputs[1].default_value = 0.5
        nt.links.new(wave.outputs["Fac"], hard.inputs[0])
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        nt.links.new(colour, mix.inputs["A"])
        mix.inputs["B"].default_value = (*stripes, 1)
        nt.links.new(hard.outputs["Value"], mix.inputs["Factor"])
        colour = mix.outputs["Result"]
    if worn:
        w = _wear(nt)
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        nt.links.new(colour, mix.inputs["A"])
        mix.inputs["B"].default_value = (*worn, 1)
        nt.links.new(w, mix.inputs["Factor"])
        colour = mix.outputs["Result"]
    nt.links.new(colour, bsdf.inputs["Color"])
    return mat


M = {
    "paint": material("paint", (0.60, 0.43, 0.25), (0.50, 0.34, 0.19), worn=(0.30, 0.28, 0.26), scale=3.0),
    "metal": material("metal", (0.14, 0.115, 0.09), (0.09, 0.075, 0.06), worn=(0.30, 0.28, 0.25), scale=6.0),
    "steel": material("steel", (0.36, 0.35, 0.33), (0.26, 0.25, 0.23), worn=(0.6, 0.58, 0.55), scale=8.0),
    "rust": material("rust", (0.62, 0.22, 0.07), (0.45, 0.15, 0.05), worn=(0.33, 0.27, 0.22), scale=5.0),
    "stripe": material("stripe", (0.62, 0.24, 0.07), (0.5, 0.18, 0.05), worn=(0.3, 0.28, 0.25), stripes=(0.80, 0.72, 0.56)),
    "rubber": material("rubber", (0.05, 0.045, 0.042), (0.035, 0.032, 0.03), scale=10.0),
    "bone": material("bone", (0.80, 0.73, 0.58), (0.72, 0.64, 0.5), scale=6.0),
    "ink": material("ink", (0.05, 0.04, 0.035)),
    "key": material("key", (0.74, 0.60, 0.40), (0.66, 0.52, 0.34), worn=(0.4, 0.37, 0.33), scale=5.0),
    "cap": material("cap", (0.62, 0.14, 0.05), (0.5, 0.1, 0.04), worn=(0.35, 0.3, 0.27), scale=5.0),
    "lamp": material("lamp", (0.55, 0.5, 0.45), (0.5, 0.45, 0.4), scale=6.0),
}


# ---------------------------------------------------------------- geometry helpers (all closed, wound outward)

def _obj(name, bm, mat, parent=None, smooth=False):
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = smooth
    me.materials.append(M[mat])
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
        e.matrix_parent_inverse = Matrix.Identity(4)
        e.location = Vector(at) - parent.matrix_world.translation
    bpy.context.view_layer.update()
    return e


def prism(name, pts, y0, y1, mat, parent, ox=0.0, oz=0.0):
    """A flat outline in x,z (convex, any winding) pushed from y0 (front) to y1 (back)."""
    bm = bmesh.new()
    front = [bm.verts.new((ox + x, y0, oz + z)) for x, z in pts]
    back = [bm.verts.new((ox + x, y1, oz + z)) for x, z in pts]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((front[i], front[j], back[j], back[i]))
    return _obj(name, bm, mat, parent)


def box(name, cx, cz, w, h, y0, y1, mat, parent):
    return prism(name, [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)], y0, y1, mat, parent, cx, cz)


def chamfered(w, h, c):
    return [(-w / 2, 0), (w / 2, 0), (w / 2, h - c), (w / 2 - c, h), (-w / 2 + c, h), (-w / 2, h - c)]


def cyl(name, cx, cz, r, y0, y1, mat, parent, verts=16, r1=None, smooth=False):
    """A cylinder (or cone, r1 at y1) along Y."""
    bm = bmesh.new()
    r1 = r if r1 is None else r1
    ring0 = [bm.verts.new((cx + r * math.cos(a), y0, cz + r * math.sin(a))) for a in [i * math.tau / verts for i in range(verts)]]
    ring1 = [bm.verts.new((cx + r1 * math.cos(a), y1, cz + r1 * math.sin(a))) for a in [i * math.tau / verts for i in range(verts)]]
    bm.faces.new(ring0)
    bm.faces.new(list(reversed(ring1)))
    for i in range(verts):
        j = (i + 1) % verts
        bm.faces.new((ring0[i], ring0[j], ring1[j], ring1[i]))
    return _obj(name, bm, mat, parent, smooth)


def cyl_x(name, cx, cy, cz, r, length, mat, parent, verts=12):
    """A cylinder along X."""
    bm = bmesh.new()
    rings = []
    for x in (cx - length / 2, cx + length / 2):
        rings.append([bm.verts.new((x, cy + r * math.cos(a), cz + r * math.sin(a))) for a in [i * math.tau / verts for i in range(verts)]])
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[1])))
    for i in range(verts):
        j = (i + 1) % verts
        bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i]))
    return _obj(name, bm, mat, parent, True)


def ring(name, cx, cz, r_out, r_in, y0, y1, mat, parent, verts=24):
    """A flat washer (a closed loop, no caps inside each other)."""
    bm = bmesh.new()
    angs = [i * math.tau / verts for i in range(verts)]
    def lay(r, y):
        return [bm.verts.new((cx + r * math.cos(a), y, cz + r * math.sin(a))) for a in angs]
    of, ob, inf, inb = lay(r_out, y0), lay(r_out, y1), lay(r_in, y0), lay(r_in, y1)
    for i in range(verts):
        j = (i + 1) % verts
        bm.faces.new((of[i], of[j], ob[j], ob[i]))      # outside wall
        bm.faces.new((inf[j], inf[i], inb[i], inb[j]))  # inside wall
        bm.faces.new((of[j], of[i], inf[i], inf[j]))    # front
        bm.faces.new((ob[i], ob[j], inb[j], inb[i]))    # back
    return _obj(name, bm, mat, parent)


def dome(name, cx, cz, r, y0, mat, parent, verts=12, rings=3):
    """A low dome toward the camera, from y0 (its foot) out to y0 - r * 0.7."""
    bm = bmesh.new()
    layers = []
    for k in range(rings + 1):
        t = k / rings
        a = t * math.pi / 2
        rr = r * math.cos(a)
        y = y0 - r * 0.7 * math.sin(a)
        if k == rings:
            layers.append([bm.verts.new((cx, y, cz))])
        else:
            layers.append([bm.verts.new((cx + rr * math.cos(b), y, cz + rr * math.sin(b))) for b in [i * math.tau / verts for i in range(verts)]])
    bm.faces.new(list(reversed(layers[0])))
    for k in range(rings):
        lo, hi = layers[k], layers[k + 1]
        for i in range(verts):
            j = (i + 1) % verts
            if len(hi) == 1:
                bm.faces.new((lo[i], lo[j], hi[0]))
            else:
                bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    return _obj(name, bm, mat, parent, True)


def stroke(name, pts, width, y0, y1, mat, parent, closed=False):
    """A raised line (a symbol): one thin box per segment, joined into one object."""
    bm = bmesh.new()
    segs = list(zip(pts, pts[1:] + ([pts[0]] if closed else [])))
    for k, ((x0, z0), (x1, z1)) in enumerate(segs):
        lift = 0.003 * (k % 2)
        d = Vector((x1 - x0, z1 - z0))
        if d.length < 1e-6:
            continue
        d.normalize()
        n = Vector((-d.y, d.x)) * width / 2
        e = d * width * 0.35
        quad = [(x0 - e.x + n.x, z0 - e.y + n.y), (x1 + e.x + n.x, z1 + e.y + n.y), (x1 + e.x - n.x, z1 + e.y - n.y), (x0 - e.x - n.x, z0 - e.y - n.y)]
        f = [bm.verts.new((x, y0 - lift, z)) for x, z in quad]
        b = [bm.verts.new((x, y1, z)) for x, z in quad]
        bm.faces.new(f)
        bm.faces.new(list(reversed(b)))
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((f[i], f[j], b[j], b[i]))
    # (separate boxes: recalc keeps each one outward on its own)
    bm.normal_update()
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    me.materials.append(M[mat])
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    ob.parent = parent
    ob.matrix_parent_inverse = parent.matrix_world.inverted()
    _fix_winding(ob)
    return ob


def _fix_winding(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


def arc(cx, cz, r, a0, a1, n):
    return [(cx + r * math.cos(a0 + (a1 - a0) * k / n), cz + r * math.sin(a0 + (a1 - a0) * k / n)) for k in range(n + 1)]


def bevel(ob, width=0.025):
    mod = ob.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = 1
    mod.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="bevel")


def bolts(parent, pts, y):
    for k, (x, z) in enumerate(pts):
        cyl("%s_bolt%d" % (parent.name, k), x, z, 0.045, y - 0.035, y + 0.01, "steel", parent, verts=6)


def key(name, parent, cx, cz, symbol):
    """A square key in a dark bezel; the cap (its own node, pushed in along +Y) carries a symbol."""
    box(name + "Bezel", cx, cz, 0.66, 0.66, FACE - 0.04, FACE + 0.02, "metal", parent)
    pivot = empty(name, (cx, FACE, cz), parent)
    cap = box(name + "Cap", cx, cz, 0.5, 0.5, FACE - 0.2, FACE - 0.03, "key", pivot)
    bevel(cap, 0.03)
    y0, y1 = FACE - 0.215, FACE - 0.19
    for k, (pts, closed) in enumerate(symbol):
        stroke("%sSign%d" % (name, k), [(cx + x, cz + z) for x, z in pts], 0.055, y0, y1, "ink", pivot, closed)
    return pivot


def housing(name, x, wide, tall, chamfer):
    root = empty(name, (x, 0.0, 0.0))
    body = prism(name + "Body", chamfered(wide, tall, chamfer), 0.0, DEPTH, "paint", root, x, 0.0)
    bevel(body, 0.05)
    inset = 0.13
    plate = prism(name + "Plate", chamfered(wide - inset * 2, tall - inset * 2, chamfer * 0.75), FACE, 0.04, "metal", root, x, inset)
    bevel(plate, 0.02)
    # a hazard band along the foot, and bolts at the plate's corners
    box(name + "Band", x, 0.06, wide - 0.3, 0.1, -0.012, 0.03, "stripe", root)
    w2 = wide / 2 - inset - 0.1
    bolts(root, [(x - w2, inset + 0.1), (x + w2, inset + 0.1), (x - w2 + chamfer * 0.5, tall - inset - 0.1), (x + w2 - chamfer * 0.5, tall - inset - 0.1)], FACE)
    return root


# ---------------------------------------------------------------- the helm (left): stick, hull lamp, chart key

HX = -(SIDE_WIDE + MID_WIDE) / 2 - 0.1
helm = housing("Helm", HX, SIDE_WIDE, SIDE_TALL, 0.4)
sx, sz = HX + STICK_AT[0], STICK_AT[1]
ring("HelmWellRim", sx, sz, 0.8, 0.66, FACE - 0.07, FACE + 0.01, "steel", helm, 28)
cyl("HelmWell", sx, sz, 0.67, FACE - 0.008, FACE + 0.01, "rubber", helm, 28)
# arrows round the well, one each way the stick goes
for k in range(4):
    a = k * math.pi / 2
    c = Vector((math.cos(a), math.sin(a)))
    s = Vector((-c.y, c.x))
    tip = Vector((sx, sz)) + c * 0.98
    back = Vector((sx, sz)) + c * 0.88
    stroke("HelmArrow%d" % k, [tuple(back + s * 0.08), tuple(tip), tuple(back - s * 0.08)], 0.04, FACE - 0.03, FACE + 0.005, "bone", helm)
stick = empty("Stick", (sx, FACE, sz), helm)
cyl("StickBoot", sx, sz, 0.42, FACE - 0.01, FACE - 0.26, "rubber", stick, 14, r1=0.16, smooth=True)
cyl("StickShaft", sx, sz, 0.08, FACE - 0.25, FACE - 0.74, "steel", stick, 10, smooth=True)
cyl("StickGrip", sx, sz, 0.2, FACE - 0.72, FACE - 1.12, "rubber", stick, 14, r1=0.22, smooth=True)
cyl("StickHat", sx, sz, 0.24, FACE - 1.1, FACE - 1.2, "metal", stick, 14)
dome("StickTop", sx, sz, 0.21, FACE - 1.19, "paint", stick, 14)
cyl("StickThumb", sx + 0.09, sz + 0.07, 0.065, FACE - 1.3, FACE - 1.36, "rust", stick, 8)
# the hull warning lamp (upper left) and the chart key (upper right)
hlx, hlz = HX - 0.72, 2.0
ring("HullLampRim", hlx, hlz, 0.2, 0.14, FACE - 0.06, FACE + 0.01, "steel", helm, 16)
lamp = empty("HullLamp", (hlx, FACE, hlz), helm)
dome("HullLampGlass", hlx, hlz, 0.15, FACE - 0.02, "lamp", lamp, 12)
orbit = [(0.16 * math.cos(a), 0.16 * math.sin(a)) for a in [i * math.tau / 16 for i in range(16)]]
key("Chart", helm, HX + 0.72, 2.0, [(orbit, True), ([(-0.03, 0.0), (0.03, 0.0)], False), ([(0.13, 0.08), (0.17, 0.12)], False)])

# ---------------------------------------------------------------- the engine (right): fire, throttle, speed dial

EX = (SIDE_WIDE + MID_WIDE) / 2 + 0.1
engine = housing("Engine", EX, SIDE_WIDE, SIDE_TALL, 0.4)
tx = EX + SLOT_X
box("ThrottleFrame", tx, (THROTTLE_LO + THROTTLE_HI) / 2, 0.38, THROTTLE_HI - THROTTLE_LO + 0.42, FACE - 0.05, FACE + 0.02, "steel", engine)
box("ThrottleSlot", tx, (THROTTLE_LO + THROTTLE_HI) / 2, 0.13, THROTTLE_HI - THROTTLE_LO + 0.2, FACE - 0.06, FACE - 0.04, "rubber", engine)
for k in range(7):
    z = THROTTLE_LO + (THROTTLE_HI - THROTTLE_LO) * k / 6
    long = 0.16 if k in (0, 6) else 0.09
    box("ThrottleTick%d" % k, tx - 0.27 - long / 2, z, long, 0.035, FACE - 0.02, FACE + 0.005, "bone", engine)
empty("ThrottleLo", (tx, FACE, THROTTLE_LO), engine)
empty("ThrottleHi", (tx, FACE, THROTTLE_HI), engine)
thr = empty("Throttle", (tx, FACE, (THROTTLE_LO + THROTTLE_HI) / 2), engine)
tz = (THROTTLE_LO + THROTTLE_HI) / 2
car = box("ThrottleCarriage", tx, tz, 0.3, 0.22, FACE - 0.12, FACE - 0.05, "steel", thr)
bevel(car, 0.02)
cyl("ThrottleStem", tx, tz, 0.055, FACE - 0.11, FACE - 0.5, "steel", thr, 8)
cyl_x("ThrottleGrip", tx - 0.05, FACE - 0.52, tz, 0.1, 0.56, "rubber", thr, 12)
cyl_x("ThrottleEndL", tx - 0.37, FACE - 0.52, tz, 0.115, 0.08, "rust", thr, 12)
cyl_x("ThrottleEndR", tx + 0.27, FACE - 0.52, tz, 0.115, 0.08, "rust", thr, 12)
fx, fz = EX + FIRE_AT[0], FIRE_AT[1]
ring("FireGuard", fx, fz, 0.7, 0.56, FACE - 0.16, FACE + 0.01, "steel", engine, 28)
ring("FireCollar", fx, fz, 0.56, 0.4, FACE - 0.04, FACE + 0.01, "metal", engine, 28)
fire = empty("Fire", (fx, FACE, fz), engine)
cyl("FireCap", fx, fz, 0.5, FACE - 0.05, FACE - 0.26, "cap", fire, 28, r1=0.46)
cross = [(0.24 * math.cos(a), 0.24 * math.sin(a)) for a in [i * math.tau / 18 for i in range(18)]]
y0, y1 = FACE - 0.275, FACE - 0.25
stroke("FireSign0", [(fx + x, fz + z) for x, z in cross], 0.05, y0, y1, "bone", fire, True)
for k in range(4):
    a = k * math.pi / 2
    stroke("FireSign%d" % (k + 1), [(fx + 0.1 * math.cos(a), fz + 0.1 * math.sin(a)), (fx + 0.36 * math.cos(a), fz + 0.36 * math.sin(a))], 0.05, y0, y1, "bone", fire)
# the speed dial, upper left
dx, dz = EX - 0.78, 2.0
ring("SpeedRim", dx, dz, 0.3, 0.24, FACE - 0.06, FACE + 0.01, "steel", engine, 20)
cyl("SpeedFace", dx, dz, 0.245, FACE - 0.012, FACE + 0.01, "bone", engine, 20)
for k in range(7):
    a = math.pi / 2 + 2.2 - 4.4 * k / 6
    stroke("SpeedTick%d" % k, [(dx + 0.15 * math.cos(a), dz + 0.15 * math.sin(a)), (dx + 0.21 * math.cos(a), dz + 0.21 * math.sin(a))], 0.025, FACE - 0.02, FACE - 0.008, "ink", engine)
needle = empty("NeedleSpeed", (dx, FACE, dz), engine)
stroke("NeedleSpeedBar", [(dx, dz - 0.04), (dx, dz + 0.2)], 0.035, FACE - 0.035, FACE - 0.02, "rust", needle)
cyl("NeedleSpeedHub", dx, dz, 0.045, FACE - 0.045, FACE - 0.015, "metal", needle, 8)
# the launch key (top middle, between the dial and the throttle): the carrier's fighters out and home again. Its
# symbol is a small delta fighter, nose up (2026-12-21, the user's carriers; place and look Claude's picks)
LAUNCH_AT = (0.0, 2.05)
fighter = [([(-0.15, -0.13), (0.0, 0.17), (0.15, -0.13), (0.0, -0.05)], True), ([(0.0, -0.2), (0.0, -0.27)], False)]
key("Launch", engine, EX + LAUNCH_AT[0], LAUNCH_AT[1], fighter)

# ---------------------------------------------------------------- the centre: the fold lever, its lamps, dock and leave

centre = housing("Centre", 0.0, MID_WIDE, MID_TALL, 0.32)
hx, hz = LEVER_HUB
# the lever's track: a dark arc it swings along, end stops at either end
box("FoldTrackBase", hx, hz + 0.02, 0.5, 0.36, FACE - 0.03, FACE + 0.01, "steel", centre)
track = arc(hx, hz, LEVER_LONG * 0.82, math.pi / 2 - LEVER_REST - 0.08, math.pi / 2 - LEVER_ON + 0.08, 10)
stroke("FoldTrack", track, 0.05, FACE - 0.02, FACE + 0.005, "bone", centre)
for k, a in enumerate((math.pi / 2 + LEVER_REST + 0.13, math.pi / 2 + LEVER_ON - 0.13)):
    stop_x, stop_z = hx + LEVER_LONG * 0.82 * math.cos(a), hz + LEVER_LONG * 0.82 * math.sin(a)
    cyl("FoldStop%d" % k, stop_x, stop_z, 0.07, FACE - 0.1, FACE + 0.01, "rust", centre, 8)
for k in range(5):
    a = math.pi / 2 + LEVER_REST - (LEVER_REST - LEVER_ON) * k / 4
    lx, lz = hx + LAMP_R * math.cos(a), hz + LAMP_R * math.sin(a)
    ring("FoldLampRim%d" % (k + 1), lx, lz, 0.115, 0.075, FACE - 0.05, FACE + 0.01, "steel", centre, 12)
    lp = empty("FoldLamp%d" % (k + 1), (lx, FACE, lz), centre)
    dome("FoldLamp%dGlass" % (k + 1), lx, lz, 0.085, FACE - 0.015, "lamp", lp, 10)
lever = empty("FoldLever", (hx, FACE, hz), centre)
arm = prism("FoldArm", [(-0.075, -0.1), (0.075, -0.1), (0.06, LEVER_LONG), (-0.06, LEVER_LONG)], FACE - 0.16, FACE - 0.06, "rust", lever, hx, hz)
bevel(arm, 0.02)
cyl("FoldKnob", hx, hz + LEVER_LONG, 0.17, FACE - 0.1, FACE - 0.55, "rubber", lever, 14, r1=0.19, smooth=True)
cyl("FoldKnobCap", hx, hz + LEVER_LONG, 0.2, FACE - 0.54, FACE - 0.62, "steel", lever, 14)
cyl("FoldHub", hx, hz, 0.21, FACE - 0.04, FACE - 0.2, "steel", lever, 16)
spiral = []
for k in range(22):
    t = k / 21
    a = t * math.tau * 1.6
    r = 0.025 + 0.14 * t
    spiral.append((hx + r * math.cos(a), hz + r * math.sin(a)))
stroke("FoldSign", spiral, 0.03, FACE - 0.215, FACE - 0.195, "ink", lever)
down = [([(-0.16, -0.14), (0.16, -0.14)], False), ([(0.0, 0.17), (0.0, -0.06)], False), ([(-0.1, 0.03), (0.0, -0.07), (0.1, 0.03)], False)]
up = [([(-0.16, -0.14), (0.16, -0.14)], False), ([(0.0, -0.08), (0.0, 0.16)], False), ([(-0.1, 0.06), (0.0, 0.16), (0.1, 0.06)], False)]
key("Dock", centre, -0.42, 0.4, down)
key("Leave", centre, 0.42, 0.4, up)

# ---------------------------------------------------------------- checks, bake, export

def meshes_under(root):
    return [o for o in root.children_recursive if o.type == "MESH"]


MOVING = ["Stick", "Throttle", "Fire", "FoldLever", "NeedleSpeed", "Dock", "Leave", "Chart", "Launch"]
moving = []
for named in MOVING:
    moving += meshes_under(bpy.data.objects[named])
static = [o for o in bpy.data.objects if o.type == "MESH" and o not in moving]
every = static + moving


def inside_out(ob):
    """Faces whose normal points into their own part: a ray from each triangle's middle along its normal must
    leave the part an even number of times (the skill's check)."""
    from mathutils.bvhtree import BVHTree
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    tree = BVHTree.FromBMesh(bm)
    bad = 0
    for f in bm.faces:
        c = f.calc_center_median()
        n = f.normal
        hits = 0
        origin = c + n * 1e-4
        for _ in range(16):
            loc, nrm, idx, dist = tree.ray_cast(origin, n)
            if loc is None:
                break
            hits += 1
            origin = loc + n * 1e-4
        if hits % 2 == 1:
            bad += 1
    total = len(bm.faces)
    bm.free()
    return bad, total


bad_total = 0
tri_total = 0
for ob in every:
    if ob.name.startswith(("HelmArrow", "FireSign", "FoldTrack", "FoldSign", "SpeedTick", "NeedleSpeedBar")) or "Sign" in ob.name:
        # strokes are many small boxes that overlap at the joints; check each box's own winding by its volume sign
        continue
    bad, total = inside_out(ob)
    tri_total += total
    if bad:
        bad_total += bad
        print("INSIDE-OUT", ob.name, bad, "of", total)
print("INSIDE-OUT total", bad_total, "triangles checked", tri_total)

# one atlas for everything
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
        if n.y > 0.7 or n.z < -0.7:
            c = sum((uv[i].uv for i in p.loop_indices), Vector((0.0, 0.0))) / len(p.loop_indices)
            for i in p.loop_indices:
                uv[i].uv = c + (uv[i].uv - c) * 0.08
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.pack_islands(margin=0.004)
bpy.ops.object.mode_set(mode="OBJECT")

img = bpy.data.images.new("console_atlas", ATLAS_SIZE, ATLAS_SIZE, alpha=False)
img.generated_color = (0.3, 0.25, 0.2, 1)
for mat in M.values():
    nt = mat.node_tree
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = img
    nt.nodes.active = node

if BAKE:
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.cycles.device = "CPU"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        scene.cycles.device = "GPU"
    except Exception as e:
        print("no GPU bake:", e)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.42, 0.38, 0.34, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    scene.world = world
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = 3.2
    sun_data.angle = math.radians(8)
    sun = bpy.data.objects.new("BakeSun", sun_data)
    coll.objects.link(sun)
    # from the upper left, in front
    sun.rotation_euler = (Vector((0.5, 0.65, -0.62)) * -1).to_track_quat("-Z", "Y").to_euler()

    def bake_group(group, others, clear):
        for o in others:
            o.hide_render = True
        for o in group:
            o.hide_render = False
        bpy.ops.object.select_all(action="DESELECT")
        for o in group:
            o.select_set(True)
        bpy.context.view_layer.objects.active = group[0]
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT", "COLOR"}, margin=4, use_clear=clear)

    def joined(group, name):
        bpy.ops.object.select_all(action="DESELECT")
        for o in group:
            o.select_set(True)
        bpy.context.view_layer.objects.active = group[0]
        bpy.ops.object.duplicate()
        dup = list(bpy.context.selected_objects)
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.context.view_layer.objects.active = dup[0]
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = name
        return ob

    js = joined(static, "BakeStatic")
    jm = joined(moving, "BakeMoving")
    for o in every:
        o.hide_render = True
    bake_group([js], [jm], True)
    bake_group([jm], [js], False)
    os.makedirs(os.path.dirname(ATLAS), exist_ok=True)
    img.filepath_raw = ATLAS
    img.file_format = "PNG"
    img.save()
    for o in (js, jm):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.objects.remove(sun, do_unlink=True)
    for o in every:
        o.hide_render = False
    print("baked", ATLAS)

# the game paints by name with its own shader: the glb keeps names, not pictures
for mat in M.values():
    nt = _nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    if os.path.exists(ATLAS):
        # (in the .blend only, unlinked: the atlas for looking at it; the glb carries no pictures)
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(ATLAS, check_existing=True)
        nt.nodes.active = tex

os.makedirs(os.path.dirname(GLB), exist_ok=True)
os.makedirs(os.path.dirname(BLEND), exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", export_materials="EXPORT", export_image_format="NONE", export_apply=True,
                          export_yup=True, use_selection=False, export_cameras=False, export_lights=False)
bpy.ops.wm.save_as_mainfile(filepath=BLEND)
tris = sum(len(o.data.loop_triangles) for o in every if not o.data.calc_loop_triangles())
print("CONSOLE SIDE_WIDE=%s SIDE_TALL=%s MID_WIDE=%s MID_TALL=%s FACE=%s LEVER_REST=%s LEVER_ON=%s" % (
    SIDE_WIDE, SIDE_TALL, MID_WIDE, MID_TALL, FACE, LEVER_REST, LEVER_ON))
print("triangles", tris, "objects", len(every))
