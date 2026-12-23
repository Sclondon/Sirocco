"""Block-outs of the capital station as ONE wheel everyone knows, dressed by whoever holds the system (not for the game).

"C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P tools/blockout_station_wheel.py -- <out_dir> [name,name]

The body: a thick wheel round a spindle, the docking head on the spindle's front end, blinking beacons. Two
versions: A (one heavy wheel, four massive spokes) and B (twin wheels on a longer spindle, three docking arms between).
The dress (about a quarter of the look) sits on the same mounts for every side: a crown on the spindle's back end,
plates on the ring between the spokes, the emblem ring on the hub's face, light banners along the spokes. Dresses:
Ossuren (rib arches, bone, gold light), Vael (teardrop tanks, tinted glass, blue), Karst (anvil blocks, stacks,
black steel, deep red), Nacre (ridged shells, pearl, purple), neutral (Sol, unclaimed), Corith (white-gold).
About 30 m across (Lanes.STATION_R 15); the player's carrier (dune_ship at 2.5x, 15 m) beside each for scale.
Renders: <name>_near.png (close three-quarter) and <name>_far.png (as seen in play from ~150 m on a 390-wide phone).
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHIP = os.path.join(ROOT, "assets", "models", "ships", "dune_ship.glb")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = ARGS[0] if ARGS else os.path.join(ROOT, "art", "stations", "blockouts")
ONLY = ARGS[1].split(",") if len(ARGS) > 1 else None

R_RING = 12.2      # the ring's centre line
RING_W = 3.0       # across the ring (along the spindle)
RING_T = 2.6       # the ring's depth (radial)
HUB_R = 4.6
SEG = 16

M = {}


def mat(name, col, rough=0.75, emit=None, strength=0.0, metal=0.0, glass=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    if glass:
        b.inputs["Transmission Weight"].default_value = 0.6
    return m


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)


def root(name, parent=None):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.parent = parent
    return e


def finish(o, m, parent, bevel, smooth=False):
    if bevel > 0:
        md = o.modifiers.new("b", "BEVEL")
        md.width = bevel
        md.segments = 1
        md.limit_method = "ANGLE"
    o.data.materials.append(m)
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = True
    o.parent = parent
    return o


def box(size, loc=(0, 0, 0), rot=(0, 0, 0), m=None, bevel=0.08, parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, m or M["sand"], parent, bevel)


def cyl(r, depth, loc=(0, 0, 0), rot=(0, 0, 0), m=None, n=12, bevel=0.08, parent=None, r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=n, radius=r, depth=depth, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=n, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot)
    return finish(bpy.context.object, m or M["sand"], parent, bevel)


def ball(r, loc, scale=(1, 1, 1), m=None, parent=None, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=r, location=loc, rotation=rot)
    o = bpy.context.object
    o.scale = scale
    return finish(o, m or M["sand"], parent, 0.0, smooth=True)


def light(loc, energy, col, parent, size=0.6):
    bpy.ops.object.light_add(type="POINT", location=loc)
    lt = bpy.context.object
    lt.data.energy = energy
    lt.data.color = col
    lt.data.shadow_soft_size = size
    lt.parent = parent
    return lt


def on_ring(a, r, y=0.0):
    """A place in the wheel's plane (XZ; the spindle runs along Y, the docking head toward -Y)."""
    return Vector((r * math.cos(a), y, r * math.sin(a)))


# ---------------------------------------------------------------- the body

def wheel(r, y, spokes, p, slot_rows=2):
    # the ring: heavy segments with collars at the joints, rows of lit windows round the outside
    chord = 2 * R_RING * math.sin(math.pi / SEG) + 0.05
    for i in range(SEG):
        a = 2 * math.pi * (i + 0.5) / SEG
        box((RING_T, RING_W, chord), loc=on_ring(a, R_RING, y), rot=(0, -a, 0), parent=r)
        for row in range(slot_rows):
            off = (row - (slot_rows - 1) / 2) * 0.9
            for w in (-1, 0, 1):
                aw = a + w * (chord * 0.28) / R_RING
                box((0.06, 0.24, chord * 0.18), loc=on_ring(aw, R_RING + RING_T / 2 + 0.01, y + off), rot=(0, -aw, 0),
                    m=M["win"], bevel=0, parent=r)
        box((0.06, RING_W * 0.5, chord * 0.85), loc=on_ring(a, R_RING - RING_T / 2 - 0.01, y), rot=(0, -a, 0),
            m=M["dark"], bevel=0, parent=r)
    for i in range(SEG):
        a = 2 * math.pi * i / SEG
        big = i % (SEG // spokes) == 0 if SEG % spokes == 0 else False
        k = 1.25 if big else 1.1
        box((RING_T * k, RING_W * k, 0.9 if big else 0.5), loc=on_ring(a, R_RING, y), rot=(0, -a, 0), parent=r)
    # few massive spokes
    for s in range(spokes):
        a = 2 * math.pi * s / spokes
        mid = (HUB_R + R_RING - RING_T / 2) / 2
        ln = R_RING - RING_T / 2 - HUB_R + 0.4
        box((ln, 1.7, 1.9), loc=on_ring(a, mid, y), rot=(0, -a, 0), parent=r)
        box((RING_T * 1.3, RING_W * 1.25, 2.3), loc=on_ring(a, R_RING, y), rot=(0, -a, 0), parent=r)
        p["banners"].append((a, mid, ln, y))
    for a in (math.pi / 2, -math.pi / 2):
        ball(0.28, on_ring(a, R_RING + RING_T / 2 + 0.3, y), m=M["beacon"], parent=r)


def hub(r, y0, y1, p):
    d = y1 - y0
    cyl(HUB_R, d, loc=(0, (y0 + y1) / 2, 0), rot=(math.pi / 2, 0, 0), n=12, bevel=0.15, parent=r)
    for yy in (y0 + 0.6, y1 - 0.6):
        cyl(HUB_R + 0.35, 0.5, loc=(0, yy, 0), rot=(math.pi / 2, 0, 0), n=12, parent=r)
    for i in range(12):
        a = 2 * math.pi * (i + 0.5) / 12
        box((0.06, d * 0.4, 0.5), loc=on_ring(a, HUB_R + 0.01, (y0 + y1) / 2), rot=(0, -a, 0), m=M["win"],
            bevel=0, parent=r)
    p["emblem"] = (0, y0 - 0.05, 0)


def spindle(r, front, back, p):
    cyl(1.9, back - front, loc=(0, (front + back) / 2, 0), rot=(math.pi / 2, 0, 0), n=8, bevel=0.1, parent=r)
    # the docking head: a heavy block with a lit mouth facing forward (-Y), a landing deck under it
    head = front - 2.4
    box((6.0, 4.8, 4.6), loc=(0, head, 0), bevel=0.2, parent=r)
    box((7.0, 1.2, 0.5), loc=(0, head - 2.6, -1.6), parent=r)
    box((4.0, 0.5, 2.2), loc=(0, head - 2.2, 0.2), m=M["dark"], bevel=0, parent=r)
    box((4.4, 0.3, 0.14), loc=(0, head - 2.35, 1.38), m=M["glow"], bevel=0, parent=r)
    box((4.4, 0.3, 0.14), loc=(0, head - 2.35, -0.98), m=M["glow"], bevel=0, parent=r)
    for x in (-1.4, 0, 1.4):
        box((0.5, 0.06, 0.1), loc=(x, head - 2.75, -1.35), m=M["glow"], bevel=0, parent=r)
    light((0, head - 3.0, 0.2), 900, (1.0, 0.72, 0.42), r, 1.0)
    for x in (-3.3, 3.3):
        ball(0.25, (x, head - 2.4, 2.4), m=M["beacon"], parent=r)
    cyl(2.4, 1.0, loc=(0, back + 0.5, 0), rot=(math.pi / 2, 0, 0), n=8, parent=r)
    p["crown"] = (0, back + 1.0, 0)
    p["head"] = head - 2.4


def body_a(r):
    p = {"banners": [], "plates": [], "ring_ys": [0.0]}
    wheel(r, 0.0, 4, p)
    hub(r, -2.6, 2.6, p)
    spindle(r, -6.5, 7.5, p)
    for k in range(4):
        p["plates"].append((2 * math.pi * (k + 0.5) / 4, 0.0))
    return p


def body_b(r):
    p = {"banners": [], "plates": [], "ring_ys": [-3.4, 3.4]}
    for y in (-3.4, 3.4):
        wheel(r, y, 3, p, slot_rows=1)
    hub(r, -4.6, 4.6, p)
    spindle(r, -8.0, 9.0, p)
    for s in range(3):
        a = 2 * math.pi * (s + 0.5) / 3
        box((R_RING - 1.0, 2.6, 2.6), loc=on_ring(a, (HUB_R + R_RING) / 2 + 0.6, 0), rot=(0, -a, 0), parent=r)
        box((0.1, 1.6, 1.6), loc=on_ring(a, R_RING + 1.15, 0), rot=(0, -a, 0), m=M["glow"], bevel=0, parent=r)
    for k in range(3):
        p["plates"].append((2 * math.pi * (k + 0.5) / 3, -3.4))
    return p


# ---------------------------------------------------------------- the dress (same mounts for every side)

def sweep(pts, size, m, parent):
    """A heavy bar along points (each piece a box from one point to the next)."""
    for a, b in zip(pts, pts[1:]):
        a, b = Vector(a), Vector(b)
        c = (a + b) / 2
        d = b - a
        box((size, size, d.length + size * 0.6), loc=c, rot=Vector((0, 0, 1)).rotation_difference(d).to_euler(), m=m,
            parent=parent, bevel=0.06)


def dress(r, p, side):
    d = root("dress_" + side, r)
    m, acc, lit = M[side + "_m"], M[side + "_a"], M[side + "_l"]
    cx, cy, cz = p["crown"]
    hy = p["head"]  # the dock head's front face (y)
    surf = R_RING + RING_T / 2
    mounts = [(2 * math.pi * (k + 0.5) / 8, y) for k in range(8) for y in p["ring_ys"]]
    # the same on every side: the emblem ring on the hub's face, light banners down the spokes, the mouth's light
    cyl(3.4, 0.25, loc=p["emblem"], rot=(math.pi / 2, 0, 0), m=acc, n=24, parent=d)
    cyl(2.7, 0.3, loc=p["emblem"], rot=(math.pi / 2, 0, 0), m=lit, n=24, bevel=0, parent=d)
    for a, mid, ln, y in p["banners"]:
        box((ln * 0.75, 0.1, 0.4), loc=on_ring(a, mid, y - 0.98), rot=(0, -a, 0), m=lit, bevel=0, parent=d)
    box((4.6, 0.2, 0.25), loc=(0, hy - 0.15, 1.55), m=lit, bevel=0, parent=d)
    if side == "ossuren":
        # bone rib arches: over the ring at every mount, a cage flaring out behind the hub, an arch over the mouth
        for a, y in mounts:
            for k in (-0.05, 0.05):
                pts = [on_ring(a + k, surf - 0.3 + 1.9 * math.sin(math.pi * t / 8), y + 2.1 * math.cos(math.pi * t / 8))
                       for t in range(9)]
                sweep(pts, 0.62, m, d)
        for i in range(8):
            a = 2 * math.pi * i / 8
            pts = [Vector((math.cos(a) * (2.0 + 4.4 * math.sin(math.pi * t / 6 * 0.75)), cy - 1.5 + 4.2 * t / 6,
                           math.sin(a) * (2.0 + 4.4 * math.sin(math.pi * t / 6 * 0.75)))) for t in range(7)]
            sweep(pts, 0.75, m, d)
        ball(1.3, (cx, cy + 2.6, cz), m=lit, parent=d)
        sweep([(-3.4, hy + 0.6, -2.2), (-3.6, hy - 0.2, 1.2), (-2.0, hy - 0.6, 3.4), (0, hy - 0.7, 4.0),
               (2.0, hy - 0.6, 3.4), (3.6, hy - 0.2, 1.2), (3.4, hy + 0.6, -2.2)], 0.55, m, d)
    elif side == "vael":
        # tinted glass teardrops in silver collars
        for a, y in mounts:
            ball(1.15, on_ring(a, surf + 1.5, y), scale=(1.9, 1, 1), m=acc, rot=(0, -a, 0), parent=d)
            box((1.0, RING_W * 0.95, 1.4), loc=on_ring(a, surf + 0.3, y), rot=(0, -a, 0), m=m, parent=d)
        ball(3.0, (cx, cy + 3.4, cz), scale=(1, 1.7, 1), m=acc, parent=d)
        cyl(2.0, 1.4, loc=(cx, cy + 0.6, cz), rot=(math.pi / 2, 0, 0), m=m, n=16, parent=d)
        for i in range(4):
            a = 2 * math.pi * (i + 0.5) / 4
            ball(1.2, (cx + 4.2 * math.cos(a), cy + 1.6, cz + 4.2 * math.sin(a)), scale=(1, 1.8, 1), m=acc, parent=d)
        ball(2.4, (0, hy + 0.6, 2.4), scale=(1.5, 1.2, 0.7), m=acc, parent=d)
    elif side == "karst":
        # anvil blocks of black steel, stacks with red fire at their mouths
        for a, y in mounts:
            box((1.6, RING_W * 1.25, 2.4), loc=on_ring(a, surf + 0.6, y), rot=(0, -a, 0), m=m, parent=d)
            box((1.0, RING_W * 1.4, 3.6), loc=on_ring(a, surf + 1.7, y), rot=(0, -a, 0), m=m, parent=d)
            box((0.08, RING_W * 0.9, 0.35), loc=on_ring(a, surf + 2.22, y), rot=(0, -a, 0), m=lit, bevel=0, parent=d)
        box((7.0, 2.2, 7.0), loc=(cx, cy + 1.1, cz), m=m, parent=d)
        for i in range(4):
            a = 2 * math.pi * (i + 0.5) / 4
            x, z = 2.4 * math.cos(a), 2.4 * math.sin(a)
            cyl(0.8, 6.0, loc=(cx + x, cy + 4.6, cz + z), rot=(math.pi / 2, 0, 0), m=m, n=8, parent=d)
            cyl(0.6, 0.2, loc=(cx + x, cy + 7.65, cz + z), rot=(math.pi / 2, 0, 0), m=lit, n=8, bevel=0, parent=d)
        box((7.6, 2.0, 1.6), loc=(0, hy + 0.9, 3.1), m=m, parent=d)
        box((5.4, 1.6, 1.2), loc=(0, hy + 0.9, 4.3), m=m, parent=d)
    elif side == "nacre":
        # ridged shell fans: across the ring at every mount, a great scallop behind the hub, a hood over the mouth
        def fan(c, out, side_v, reach, n, mm):
            for i in range(n):
                t = i / (n - 1) - 0.5
                v = (out * math.cos(t * 2.4) + side_v * math.sin(t * 2.4)).normalized()
                ln = reach * (1.0 - abs(t) * 0.4)
                sweep([c, c + v * ln], 0.7 if i % 2 else 0.5, mm if i % 2 else acc, d)
        for a, y in mounts:
            c = on_ring(a, surf - 0.3, y)
            fan(c, Vector((math.cos(a), 0, math.sin(a))), Vector((0, 1, 0)), 3.4, 7, m)
        for i in range(4):
            a = 2 * math.pi * i / 4 + math.pi / 4
            fan(Vector((cx, cy + 0.6, cz)), Vector((math.cos(a), 0.35, math.sin(a))).normalized(),
                Vector((-math.sin(a), 0, math.cos(a))), 6.0, 7, m)
        ball(1.2, (cx, cy + 1.2, cz), m=lit, parent=d)
        fan(Vector((0, hy + 1.0, 2.2)), Vector((0, -0.3, 1)).normalized(), Vector((1, 0, 0)), 3.6, 9, m)
    elif side == "corith":
        # white-gold: gold bands round the ring, a tall crown of points
        for a, y in mounts:
            box((0.6, RING_W * 1.2, 2.0), loc=on_ring(a, surf + 0.3, y), rot=(0, -a, 0), m=acc, parent=d)
            cyl(0.4, 2.6, loc=on_ring(a, surf + 1.8, y), rot=(0, -a, math.pi / 2), m=acc, n=6, r2=0.04, parent=d)
        cyl(3.0, 1.0, loc=(cx, cy + 0.5, cz), rot=(math.pi / 2, 0, 0), m=m, n=12, parent=d)
        for i in range(8):
            a = 2 * math.pi * i / 8
            h = 6.0 if i % 2 == 0 else 4.0
            sweep([(cx + 2.6 * math.cos(a), cy + 1.0, cz + 2.6 * math.sin(a)),
                   (cx + (2.6 + h * 0.6) * math.cos(a), cy + 1.0 + h * 0.5, cz + (2.6 + h * 0.6) * math.sin(a))], 0.5, acc, d)
        box((7.0, 0.6, 0.8), loc=(0, hy - 0.1, 2.6), m=acc, parent=d)
    else:
        # neutral: plain grey plates, a cap and a mast
        for a, y in mounts[::2]:
            box((0.5, RING_W * 1.05, 2.0), loc=on_ring(a, surf + 0.25, y), rot=(0, -a, 0), m=m, parent=d)
        cyl(2.0, 0.8, loc=(cx, cy + 0.4, cz), rot=(math.pi / 2, 0, 0), m=m, n=8, parent=d)
        cyl(0.15, 4.0, loc=(cx, cy + 1.0, cz + 2.0), m=m, n=6, parent=d)
    return d


SIDES = {
    #          main                accent              light
    "ossuren": ((0.86, 0.8, 0.66), (0.78, 0.6, 0.28), (1.0, 0.74, 0.3)),
    "vael": ((0.62, 0.66, 0.72), (0.2, 0.35, 0.7), (0.3, 0.55, 1.0)),
    "karst": ((0.07, 0.065, 0.07), (0.25, 0.04, 0.05), (0.9, 0.08, 0.06)),
    "nacre": ((0.86, 0.82, 0.86), (0.48, 0.3, 0.6), (0.7, 0.4, 1.0)),
    "neutral": ((0.5, 0.46, 0.4), (0.4, 0.38, 0.35), (1.0, 0.75, 0.45)),
    "corith": ((0.93, 0.9, 0.84), (0.85, 0.68, 0.32), (1.0, 0.92, 0.7)),
}


def materials():
    M["sand"] = mat("sand", (0.6, 0.49, 0.36), 0.82)
    M["dark"] = mat("dark", (0.03, 0.028, 0.03), 0.6)
    M["win"] = mat("win", (1, 0.8, 0.5), emit=(1.0, 0.76, 0.48), strength=5)
    M["glow"] = mat("glow", (1, 0.7, 0.4), emit=(1.0, 0.66, 0.34), strength=14)
    M["beacon"] = mat("beacon", (1, 0.2, 0.15), emit=(1.0, 0.18, 0.12), strength=30)
    for s, (main, acc, lit) in SIDES.items():
        M[s + "_m"] = mat(s + "_m", main, 0.35 if s == "karst" else 0.55, metal=0.6 if s in ("karst", "corith") else 0)
        if s == "vael":
            M[s + "_a"] = mat(s + "_a", acc, 0.08, emit=lit, strength=0.6, glass=True)
        else:
            M[s + "_a"] = mat(s + "_a", acc, 0.4, metal=0.7 if s in ("ossuren", "corith") else 0.0)
        M[s + "_l"] = mat(s + "_l", lit, emit=lit, strength=10)


def add_ship(at, yaw):
    bpy.ops.import_scene.gltf(filepath=SHIP)
    objs = list(bpy.context.selected_objects)
    e = root("ship")
    for o in objs:
        if o.parent is None:
            o.parent = e
    e.scale = (2.5, 2.5, 2.5)
    e.location = at
    e.rotation_euler = Euler((0, 0, math.radians(yaw)))
    return e


def scene_setup():
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    sc.cycles.use_denoising = True
    sc.view_settings.view_transform = "AgX"
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.012, 0.01, 0.02, 1)
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.0
    sun.data.color = (1.0, 0.88, 0.7)
    sun.data.angle = 0.02
    sun.rotation_euler = Euler((math.radians(55), 0, math.radians(-70)))
    sc.collection.objects.link(sun)
    fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN"))
    fill.data.energy = 0.4
    fill.data.color = (0.45, 0.55, 1.0)
    fill.rotation_euler = Euler((math.radians(-120), 0, math.radians(110)))
    sc.collection.objects.link(fill)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam


def shoot(path, dist, res, fov_deg, target):
    sc = bpy.context.scene
    cam = sc.camera
    d = Vector((0.75, -1.3, 0.6)).normalized() * dist  # from the front (the docking side), a little above
    cam.location = Vector(target) + d
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.angle = math.radians(fov_deg)
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def build(name, body, side):
    clear()
    materials()
    scene_setup()
    r = root("station")
    p = body(r)
    if side:
        dress(r, p, side)
    r.rotation_euler = Euler((math.radians(10), 0, math.radians(-8)))
    add_ship((-17, -16, -6), 200)
    shoot(os.path.join(OUT, name + "_near.png"), 78, (900, 675), 40, target=(-2, -4, -1))
    shoot(os.path.join(OUT, name + "_far.png"), 150, (390, 260), 62, target=(-2, -4, -1))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, name + ".blend"))
    print("BLOCKOUT", name)


JOBS = [("wheel_a", body_a, None), ("wheel_b", body_b, None)] + \
       [("wheel_a_" + s, body_a, s) for s in ("ossuren", "vael", "karst", "nacre", "neutral", "corith")]

os.makedirs(OUT, exist_ok=True)
for n, b, s in JOBS:
    if ONLY is None or n in ONLY:
        build(n, b, s)
