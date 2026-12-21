"""Builds the flight console (v2, the futuristic one): a low-poly 3D cockpit console along the bottom of the screen,
one baked texture, a screen, and module sockets.

    blender -b --factory-startup --python tools/build_console.py [-- --no-bake]

Writes assets/models/console.glb, assets/console/console_atlas.png and art/console/console.blend. (v1, the brown
wood-and-brass box, is retired in art/console/retired_v1/.)

The user (2026-12-20): "The controls need to be an interactive spaceship controls kinda like the gulp mobile
controls"; then (2026-12-21) "The control ui needs to look more futuristic and needs a screen so characters can hail
you and other info and things can be shown there like a scanner maybe", and it "needs to be modular for the
components you have installed on your ship". Look (Claude's picks): dark glossy shells and near-black face plates,
clean bevels catching a gunmetal rim, lit edge strips (amber along the tops, teal along the feet), glowing teal
symbols on dark keys, glass lamp domes; sand inlays keep the desert-tech warmth.

Three housings, each with its origin at the middle of its foot, its face toward -Y (Godot's +Z, the camera), Z up.
The front of every face plate is at y = FACE. scripts/ui/console_model.gd places and moves the parts by these names:
  Helm    > Stick (pivot in its socket: leans), HullLamp, Chart and View (keys: pushed in along +Y)
  Centre  > Screen (a quad with its own 0..1 UV, material "screen": the game draws a SubViewport on it), Dock, Leave
  Rack    > the module sockets (scripts/ship_modules.gd: SOCKETS), each with a blank cover Blank<socket> shown when
            nothing is fitted there, and the modules built in place:
            ModFire   (socket FireSocket):  the guard and collar, Fire (the cap: pushed in along +Y)
            ModFold   (socket LeverSocket): the channel, FoldLamp1..5, FoldLever (slides along Z between the FoldHi
                      (at rest) and FoldLo (pulled: engaged) markers)
            ModLaunch (socket KeySocket1):  Launch (a key)
Material names stay on the model: the game paints each by name (shell, plate, trim, chrome, rubber, sand, amber,
teal, glass, key, cap). Every part but the screen is unwrapped into ONE atlas, and Cycles bakes colour with light
from the upper left and the shadows where parts meet into it: the housings, the modules (with their moving parts)
and the blank covers are baked as three groups, so nothing leaves a shadow where it may not be.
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

SIDE_WIDE = 2.05
SIDE_TALL = 2.4
MID_WIDE = 2.9
MID_TALL = 3.2
DEPTH = 0.5
FACE = -0.02
SCREEN_W = 2.5
SCREEN_LO = 0.95
SCREEN_HI = 2.85
STICK_AT = (0.0, 0.9)
FIRE_AT = (-0.3, 0.9)
LAUNCH_AT = (-0.3, 1.9)
CHANNEL_X = 0.66
LEVER_HI = 1.95       # flipped up: the fold drive engaged (the game sets the pose; the glb holds it here)
LEVER_LO = 0.5        # at rest, down
LAMP_X = 0.36
KEY = 0.44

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
    """0 on flat faces, 1 on the bevelled edges: dot of the Bevel node's normal with the true normal."""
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
    edge.inputs["From Max"].default_value = 0.93
    edge.clamp = True
    nt.links.new(dot.outputs["Value"], edge.inputs["Value"])
    return edge.outputs["Result"]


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


def material(name, a, b=None, rim=None, scale=4.0):
    """A colour, faintly mottled toward b; rim: the colour the bevelled edges catch (a clean highlight)."""
    mat = bpy.data.materials.new(name)
    nt = _nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfDiffuse")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    colour = _mottle(nt, a, b or a, scale)
    if rim:
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        nt.links.new(colour, mix.inputs["A"])
        mix.inputs["B"].default_value = (*rim, 1)
        nt.links.new(_wear(nt), mix.inputs["Factor"])
        colour = mix.outputs["Result"]
    nt.links.new(colour, bsdf.inputs["Color"])
    return mat


M = {
    "shell": material("shell", (0.07, 0.075, 0.085), (0.06, 0.064, 0.074), rim=(0.42, 0.44, 0.48), scale=3.0),
    "plate": material("plate", (0.03, 0.033, 0.04), (0.024, 0.027, 0.033), rim=(0.2, 0.22, 0.25), scale=8.0),
    "trim": material("trim", (0.17, 0.18, 0.2), (0.14, 0.15, 0.17), rim=(0.55, 0.57, 0.6), scale=6.0),
    "chrome": material("chrome", (0.5, 0.52, 0.55), (0.42, 0.44, 0.47), rim=(0.85, 0.86, 0.88), scale=8.0),
    "rubber": material("rubber", (0.03, 0.03, 0.035), (0.022, 0.022, 0.026), scale=10.0),
    "sand": material("sand", (0.62, 0.47, 0.3), (0.55, 0.41, 0.25), rim=(0.8, 0.68, 0.5), scale=4.0),
    "amber": material("amber", (1.0, 0.6, 0.2)),
    "teal": material("teal", (0.3, 0.95, 0.9)),
    "glass": material("glass", (0.06, 0.08, 0.1), (0.05, 0.07, 0.09), scale=6.0),
    "key": material("key", (0.1, 0.11, 0.13), (0.085, 0.095, 0.11), rim=(0.4, 0.42, 0.46), scale=5.0),
    "cap": material("cap", (0.55, 0.1, 0.05), (0.46, 0.08, 0.04), rim=(0.95, 0.45, 0.3), scale=5.0),
    "screen": material("screen", (0.0, 0.0, 0.0)),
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
    """A flat washer."""
    bm = bmesh.new()
    angs = [i * math.tau / verts for i in range(verts)]
    def lay(r, y):
        return [bm.verts.new((cx + r * math.cos(a), y, cz + r * math.sin(a))) for a in angs]
    of, ob, inf, inb = lay(r_out, y0), lay(r_out, y1), lay(r_in, y0), lay(r_in, y1)
    for i in range(verts):
        j = (i + 1) % verts
        bm.faces.new((of[i], of[j], ob[j], ob[i]))
        bm.faces.new((inf[j], inf[i], inb[i], inb[j]))
        bm.faces.new((of[j], of[i], inf[i], inf[j]))
        bm.faces.new((ob[i], ob[j], inb[j], inb[i]))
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
    """A raised line (a symbol, a lit strip): one thin box per segment, joined into one object."""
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


def bevel(ob, width=0.025, segments=1):
    mod = ob.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="bevel")


def key(name, parent, cx, cz, symbol, size=KEY):
    """A square key in a trim bezel; the dark cap (its own node, pushed in along +Y) carries a glowing teal symbol.
    The symbol is drawn for a 0.5 cap and scaled to the size."""
    k = size / 0.5
    bz = box(name + "Bezel", cx, cz, size * 1.3, size * 1.3, FACE - 0.04, FACE + 0.02, "trim", parent)
    bevel(bz, 0.02)
    pivot = empty(name, (cx, FACE, cz), parent)
    cap = box(name + "Cap", cx, cz, size, size, FACE - 0.18, FACE - 0.03, "key", pivot)
    bevel(cap, 0.03, 2)
    y0, y1 = FACE - 0.195, FACE - 0.17
    for n, (pts, closed) in enumerate(symbol):
        stroke("%sSign%d" % (name, n), [(cx + x * k, cz + z * k) for x, z in pts], 0.05 * k, y0, y1, "teal", pivot, closed)
    return pivot


def housing(name, x, wide, tall, chamfer):
    """A dark glossy shell, a near-black face plate set into it, a lit amber strip along the top and a teal one along
    the foot, and a sand inlay down each cheek."""
    root = empty(name, (x, 0.0, 0.0))
    body = prism(name + "Body", chamfered(wide, tall, chamfer), 0.0, DEPTH, "shell", root, x, 0.0)
    bevel(body, 0.06, 2)
    inset = 0.13
    plate = prism(name + "Plate", chamfered(wide - inset * 2, tall - inset * 2, chamfer * 0.75), FACE, 0.04, "plate", root, x, inset)
    bevel(plate, 0.02)
    top = tall - inset * 0.5
    run = wide / 2 - chamfer - 0.04
    stroke(name + "TopStrip", [(x - run, top), (x + run, top)], 0.035, -0.012, 0.03, "amber", root)
    stroke(name + "FootStrip", [(x - wide / 2 + 0.25, inset * 0.5), (x + wide / 2 - 0.25, inset * 0.5)], 0.03, -0.012, 0.03, "teal", root)
    for s in (-1, 1):
        box(name + "Cheek%d" % (s + 1), x + s * (wide / 2 - inset * 0.5), (tall - chamfer) * 0.5, 0.05, (tall - chamfer) * 0.55, -0.01, 0.03, "sand", root)
    return root


def circle(r, n=16, cx=0.0, cz=0.0):
    return [(cx + r * math.cos(a), cz + r * math.sin(a)) for a in [i * math.tau / n for i in range(n)]]


# ---------------------------------------------------------------- the helm (left): stick, hull lamp, chart and view keys

HX = -(SIDE_WIDE + MID_WIDE) / 2 - 0.1
helm = housing("Helm", HX, SIDE_WIDE, SIDE_TALL, 0.24)
sx, sz = HX + STICK_AT[0], STICK_AT[1]
ring("HelmWellRim", sx, sz, 0.7, 0.58, FACE - 0.06, FACE + 0.01, "trim", helm, 32)
ring("HelmWellGlow", sx, sz, 0.6, 0.565, FACE - 0.07, FACE - 0.05, "teal", helm, 32)
cyl("HelmWell", sx, sz, 0.59, FACE - 0.008, FACE + 0.01, "plate", helm, 32)
for k in range(4):
    a = k * math.pi / 2
    c = Vector((math.cos(a), math.sin(a)))
    s = Vector((-c.y, c.x))
    tip = Vector((sx, sz)) + c * 0.5
    back = Vector((sx, sz)) + c * 0.42
    stroke("HelmArrow%d" % k, [tuple(back + s * 0.06), tuple(tip), tuple(back - s * 0.06)], 0.03, FACE - 0.03, FACE + 0.005, "teal", helm)
stick = empty("Stick", (sx, FACE, sz), helm)
cyl("StickBoot", sx, sz, 0.36, FACE - 0.01, FACE - 0.22, "rubber", stick, 16, r1=0.14, smooth=True)
cyl("StickShaft", sx, sz, 0.07, FACE - 0.21, FACE - 0.66, "chrome", stick, 10, smooth=True)
cyl("StickGrip", sx, sz, 0.19, FACE - 0.64, FACE - 1.02, "shell", stick, 16, r1=0.21, smooth=True)
cyl("StickBand", sx, sz, 0.215, FACE - 0.8, FACE - 0.86, "amber", stick, 16)
cyl("StickHat", sx, sz, 0.23, FACE - 1.0, FACE - 1.08, "trim", stick, 16)
dome("StickTop", sx, sz, 0.2, FACE - 1.07, "shell", stick, 16)
cyl("StickThumb", sx + 0.08, sz + 0.07, 0.06, FACE - 1.17, FACE - 1.23, "teal", stick, 10)
hlx, hlz = HX, 2.05
ring("HullLampRim", hlx, hlz, 0.15, 0.1, FACE - 0.05, FACE + 0.01, "trim", helm, 16)
lamp = empty("HullLamp", (hlx, FACE, hlz), helm)
dome("HullLampGlass", hlx, hlz, 0.11, FACE - 0.015, "glass", lamp, 12)
orbit = circle(0.16, 16)
key("Chart", helm, HX - 0.48, 1.9, [(orbit, True), ([(-0.03, 0.0), (0.03, 0.0)], False), ([(0.13, 0.08), (0.17, 0.12)], False)])
# the ship viewer: a small ship in a bracket
shipsym = [([(0.0, 0.17), (0.11, -0.1), (0.0, -0.04), (-0.11, -0.1)], True), ([(-0.19, 0.12), (-0.19, 0.19), (-0.12, 0.19)], False),
           ([(0.19, -0.12), (0.19, -0.19), (0.12, -0.19)], False)]
key("View", helm, HX + 0.48, 1.9, shipsym)

# ---------------------------------------------------------------- the centre: the screen, dock and leave keys

centre = housing("Centre", 0.0, MID_WIDE, MID_TALL, 0.3)
smid = (SCREEN_LO + SCREEN_HI) / 2
sh = SCREEN_HI - SCREEN_LO
frame = box("ScreenFrame", 0.0, smid, SCREEN_W + 0.18, sh + 0.18, FACE - 0.06, FACE + 0.02, "trim", centre)
bevel(frame, 0.03, 2)
box("ScreenWell", 0.0, smid, SCREEN_W + 0.04, sh + 0.04, FACE - 0.07, FACE - 0.055, "plate", centre)
# the screen: a quad facing the camera, its own UV (not in the atlas)
bm = bmesh.new()
sw2 = SCREEN_W / 2
quad = [bm.verts.new((x, FACE - 0.075, z)) for x, z in [(-sw2, SCREEN_LO), (sw2, SCREEN_LO), (sw2, SCREEN_HI), (-sw2, SCREEN_HI)]]
face = bm.faces.new(quad)
uvl = bm.loops.layers.uv.new("UVMap")
for loop in face.loops:
    v = loop.vert.co
    loop[uvl].uv = ((v.x + sw2) / SCREEN_W, (v.z - SCREEN_LO) / sh)
me = bpy.data.meshes.new("Screen")
bm.to_mesh(me)
bm.free()
me.materials.append(M["screen"])
screen = bpy.data.objects.new("Screen", me)
coll.objects.link(screen)
screen.parent = centre
screen.matrix_parent_inverse = centre.matrix_world.inverted()
# a lit corner tick at each corner of the frame
for sxn in (-1, 1):
    for szn in (-1, 1):
        cx, cz = sxn * (sw2 + 0.09), smid + szn * (sh / 2 + 0.09)
        stroke("ScreenTick%d%d" % (sxn + 1, szn + 1), [(cx - sxn * 0.22, cz), (cx, cz), (cx, cz - szn * 0.22)], 0.03, FACE - 0.075, FACE - 0.05, "amber", centre)
down = [([(-0.16, -0.14), (0.16, -0.14)], False), ([(0.0, 0.17), (0.0, -0.06)], False), ([(-0.1, 0.03), (0.0, -0.07), (0.1, 0.03)], False)]
up = [([(-0.16, -0.14), (0.16, -0.14)], False), ([(0.0, -0.08), (0.0, 0.16)], False), ([(-0.1, 0.06), (0.0, 0.16), (0.1, 0.06)], False)]
key("Dock", centre, -0.55, 0.5, down)
key("Leave", centre, 0.55, 0.5, up)

# ---------------------------------------------------------------- the rack (right): the module sockets

RX = (SIDE_WIDE + MID_WIDE) / 2 + 0.1
rack = housing("Rack", RX, SIDE_WIDE, SIDE_TALL, 0.24)
fx, fz = RX + FIRE_AT[0], FIRE_AT[1]
cxl = RX + CHANNEL_X
kx, kz = RX + LAUNCH_AT[0], LAUNCH_AT[1]
lmid = (LEVER_LO + LEVER_HI) / 2
llen = LEVER_HI - LEVER_LO

# the blank covers (shown where nothing is fitted)
blank = empty("BlankFireSocket", (fx, FACE, fz), rack)
cyl("BlankFireCover", fx, fz, 0.5, FACE - 0.03, FACE + 0.01, "trim", blank, 28)
ring("BlankFireRing", fx, fz, 0.42, 0.38, FACE - 0.045, FACE - 0.025, "plate", blank, 28)
blank = empty("BlankLeverSocket", (cxl, FACE, lmid), rack)
bc = box("BlankLeverCover", cxl - 0.14, lmid, 0.66, llen + 0.36, FACE - 0.03, FACE + 0.01, "trim", blank)
bevel(bc, 0.02)
for k in range(5):
    box("BlankLeverSlit%d" % k, cxl - 0.14, lmid - 0.5 + k * 0.25, 0.4, 0.05, FACE - 0.045, FACE - 0.025, "plate", blank)
blank = empty("BlankKeySocket1", (kx, FACE, kz), rack)
bk = box("BlankKeyCover", kx, kz, KEY * 1.3, KEY * 1.3, FACE - 0.03, FACE + 0.01, "trim", blank)
bevel(bk, 0.02)
box("BlankKeyMark", kx, kz, KEY * 0.6, 0.04, FACE - 0.045, FACE - 0.025, "plate", blank)

# guns: the big fire button
mod = empty("ModFire", (fx, FACE, fz), rack)
ring("FireGuard", fx, fz, 0.54, 0.43, FACE - 0.14, FACE + 0.01, "trim", mod, 32)
ring("FireGuardGlow", fx, fz, 0.555, 0.535, FACE - 0.1, FACE - 0.05, "amber", mod, 32)
ring("FireCollar", fx, fz, 0.44, 0.33, FACE - 0.04, FACE + 0.01, "plate", mod, 32)
fire = empty("Fire", (fx, FACE, fz), mod)
cyl("FireCap", fx, fz, 0.4, FACE - 0.05, FACE - 0.24, "cap", fire, 32, r1=0.37)
cross = circle(0.2, 18)
y0, y1 = FACE - 0.255, FACE - 0.23
stroke("FireSign0", [(fx + x, fz + z) for x, z in cross], 0.045, y0, y1, "amber", fire, True)
for k in range(4):
    a = k * math.pi / 2
    stroke("FireSign%d" % (k + 1), [(fx + 0.08 * math.cos(a), fz + 0.08 * math.sin(a)), (fx + 0.3 * math.cos(a), fz + 0.3 * math.sin(a))], 0.045, y0, y1, "amber", fire)

# the fold drive: a lever pulled down its channel, five lamps beside it
mod = empty("ModFold", (cxl, FACE, lmid), rack)
fr = box("FoldFrame", cxl, lmid, 0.34, llen + 0.36, FACE - 0.05, FACE + 0.02, "trim", mod)
bevel(fr, 0.02)
box("FoldSlot", cxl, lmid, 0.1, llen + 0.16, FACE - 0.06, FACE - 0.04, "rubber", mod)
for k in range(6):
    z = LEVER_LO + llen * k / 5
    box("FoldTick%d" % k, cxl + 0.22, z, 0.07 if k not in (0, 5) else 0.12, 0.03, FACE - 0.02, FACE + 0.005, "amber", mod)
empty("FoldHi", (cxl, FACE, LEVER_HI), mod)
empty("FoldLo", (cxl, FACE, LEVER_LO), mod)
for k in range(5):
    lz = LEVER_LO + 0.08 + (llen - 0.16) * k / 4
    lx = RX + LAMP_X
    ring("FoldLampRim%d" % (k + 1), lx, lz, 0.1, 0.065, FACE - 0.045, FACE + 0.01, "trim", mod, 12)
    lp = empty("FoldLamp%d" % (k + 1), (lx, FACE, lz), mod)
    dome("FoldLamp%dGlass" % (k + 1), lx, lz, 0.075, FACE - 0.012, "glass", lp, 10)
lever = empty("FoldLever", (cxl, FACE, LEVER_HI), mod)
car = box("FoldCarriage", cxl, LEVER_HI, 0.28, 0.2, FACE - 0.11, FACE - 0.05, "trim", lever)
bevel(car, 0.02)
cyl("FoldStem", cxl, LEVER_HI, 0.05, FACE - 0.1, FACE - 0.42, "chrome", lever, 10)
cyl_x("FoldGrip", cxl, FACE - 0.45, LEVER_HI, 0.1, 0.36, "shell", lever, 14)
cyl_x("FoldGripBand", cxl, FACE - 0.45, LEVER_HI, 0.106, 0.06, "teal", lever, 14)
cyl_x("FoldEndL", cxl - 0.2, FACE - 0.45, LEVER_HI, 0.11, 0.05, "trim", lever, 14)
cyl_x("FoldEndR", cxl + 0.2, FACE - 0.45, LEVER_HI, 0.11, 0.05, "trim", lever, 14)

# the fighter bay: the launch key (a small delta fighter, nose up)
mod = empty("ModLaunch", (kx, FACE, kz), rack)
fighter = [([(-0.15, -0.13), (0.0, 0.17), (0.15, -0.13), (0.0, -0.05)], True), ([(0.0, -0.2), (0.0, -0.27)], False)]
key("Launch", mod, kx, kz, fighter)

# ---------------------------------------------------------------- checks, bake, export

def meshes_under(root):
    return [o for o in root.children_recursive if o.type == "MESH"]


MODULES = ["ModFire", "ModFold", "ModLaunch", "Stick", "Dock", "Leave", "Chart", "View"]
BLANKS = ["BlankFireSocket", "BlankLeverSocket", "BlankKeySocket1"]
parts = []
for named in MODULES:
    parts += meshes_under(bpy.data.objects[named])
blanks = []
for named in BLANKS:
    blanks += meshes_under(bpy.data.objects[named])
static = [o for o in bpy.data.objects if o.type == "MESH" and o not in parts and o not in blanks and o.name != "Screen"]
every = static + parts + blanks


def inside_out(ob):
    """Faces whose normal points into their own part: a ray from each triangle's middle along its normal must
    leave the part an even number of times."""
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
for ob in every + [screen]:
    if "Sign" in ob.name or "Strip" in ob.name or "Arrow" in ob.name or "ScreenTick" in ob.name:
        continue # (strokes: many small boxes overlapping at the joints, each wound outward on its own)
    bad, total = inside_out(ob)
    tri_total += total
    if bad:
        bad_total += bad
        print("INSIDE-OUT", ob.name, bad, "of", total)
# the screen must face the camera (-Y)
sn = (screen.matrix_world.to_3x3() @ screen.data.polygons[0].normal)
if sn.y > -0.9:
    bad_total += 1
    print("INSIDE-OUT Screen faces", sn)
print("INSIDE-OUT total", bad_total, "triangles checked", tri_total)

# one atlas for everything but the screen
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
img.generated_color = (0.05, 0.05, 0.06, 1)
for name, mat in M.items():
    if name == "screen":
        continue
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
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.4, 0.42, 0.46, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    scene.world = world
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = 3.0
    sun_data.angle = math.radians(8)
    sun = bpy.data.objects.new("BakeSun", sun_data)
    coll.objects.link(sun)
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
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = name
        return ob

    screen.hide_render = True
    js = joined(static, "BakeStatic")
    jp = joined(parts, "BakeParts")
    jb = joined(blanks, "BakeBlanks")
    for o in every:
        o.hide_render = True
    bake_group([js], [jp, jb], True)
    bake_group([jp], [js, jb], False)
    bake_group([jb], [js, jp], False)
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

# the game paints by name with its own shader: the glb keeps names, not pictures
for name, mat in M.items():
    nt = _nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    if name != "screen" and os.path.exists(ATLAS):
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
for o in every:
    o.data.calc_loop_triangles()
tris = sum(len(o.data.loop_triangles) for o in every)
print("CONSOLE SIDE_WIDE=%s SIDE_TALL=%s MID_WIDE=%s MID_TALL=%s FACE=%s SCREEN_W=%s SCREEN_LO=%s SCREEN_HI=%s" % (
    SIDE_WIDE, SIDE_TALL, MID_WIDE, MID_TALL, FACE, SCREEN_W, SCREEN_LO, SCREEN_HI))
print("triangles", tris, "objects", len(every))
