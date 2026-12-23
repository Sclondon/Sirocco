"""Quick block-outs of three capital station shapes, for picking a direction (not for the game).

"C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P tools/blockout_stations.py -- <out_dir>

Plain sand and dark materials, a few lit windows, the player's carrier (dune_ship at 2.5x, 15 m) beside each for
scale. Each station is about 30 m across (Lanes.STATION_R 15). Renders, per shape: a close three-quarter view
(<name>_near.png) and the size it is seen at in play from ~150 m on a 390-wide phone (<name>_far.png).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHIP = os.path.join(ROOT, "assets", "models", "ships", "dune_ship.glb")
OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.join(ROOT, "art", "stations", "blockouts")


def mat(name, col, rough=0.75, emit=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    return m


SAND = DARK = GLOW = WIN = None


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)


def box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), m=None, bevel=0.0, parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0:
        md = o.modifiers.new("b", "BEVEL")
        md.width = bevel
        md.segments = 2
    o.data.materials.append(m or SAND)
    if parent:
        o.parent = parent
    return o


def root(name):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    return e


def apply_mods(o):
    bpy.context.view_layer.objects.active = o
    for md in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)


def cut(o, cutter):
    md = o.modifiers.new("cut", "BOOLEAN")
    md.operation = "DIFFERENCE"
    md.object = cutter
    md.solver = "EXACT"
    apply_mods(o)
    bpy.data.objects.remove(cutter)


# ---------------------------------------------------------------- 1. the cleft slab
def point(r, loc, energy, col=(1.0, 0.68, 0.38), size=0.6):
    bpy.ops.object.light_add(type="POINT", location=loc)
    lt = bpy.context.object
    lt.data.energy = energy
    lt.data.color = col
    lt.data.shadow_soft_size = size
    lt.parent = r
    return lt


def cleft():
    r = root("cleft")
    # one vast disc, sheer and blank, split clean through by a deep cleft that ships fly into
    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=16, depth=4.6)
    d = bpy.context.object
    d.name = "disc"
    d.data.materials.append(SAND)
    bpy.ops.mesh.primitive_cube_add(size=1)
    c = bpy.context.object
    c.scale = (40, 2.6, 10)
    cut(d, c)
    bv = d.modifiers.new("b", "BEVEL")
    bv.width = 0.2
    bv.segments = 2
    d.parent = r
    # the cleft glows from deep inside: bands down both walls, a hot seam at the far end
    for i in range(9):
        x = -12 + i * 3
        for side in (-1, 1):
            box("band", (0.9, 0.06, 3.4), loc=(x, side * 1.27, 0), m=WIN, parent=r)
    for x in (-9, 0, 9):
        point(r, (x, 0, 0), 2500)
    # a few window slits on the sheer rim, for scale
    for i in range(6):
        a = math.radians(-70 + i * 6)
        box("slit", (0.15, 1.6, 0.16), loc=(16.02 * math.cos(a), 16.02 * math.sin(a), 1.2 - (i % 2) * 0.5),
            rot=(0, 0, a), m=WIN, parent=r)
    r.rotation_euler = Euler((math.radians(38), math.radians(-10), math.radians(30)))
    return r


# ---------------------------------------------------------------- 2. the bone shell
def shell():
    r = root("shell")
    bpy.ops.mesh.primitive_uv_sphere_add(segments=72, ring_count=36, radius=1)
    s = bpy.context.object
    s.name = "shell"
    s.scale = (17.0, 8.0, 7.0)
    bpy.ops.object.transform_apply(scale=True)
    # a seed: one end swollen, one drawn to a long blunt point, a slight curl
    for v in s.data.vertices:
        x = v.co.x / 17.0
        k = (1.0 - 0.55 * max(0.0, x) ** 1.5) * (1.0 + 0.12 * max(0.0, -x))
        v.co.y *= k
        v.co.z *= k
        v.co.z += 2.5 * x * x
    sol = s.modifiers.new("t", "SOLIDIFY")
    sol.thickness = 0.9
    sol.offset = -1
    s.data.materials.append(SAND)
    apply_mods(s)
    # eroded openings: one great mouth along the side, smaller holes worn through
    for loc, rad, sc in [((-2.0, -8.0, 0.5), 5.5, (2.0, 1.0, 0.75)), ((7.5, 4.5, 4.5), 2.4, (1.5, 1, 1)),
                         ((-9.5, 4.5, -3.0), 2.4, (1, 1, 1.5)), ((10.0, -3.0, -1.5), 1.5, (1, 1, 1)),
                         ((-14.5, 0.0, 1.0), 2.8, (1, 1, 1.2))]:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=rad, location=loc)
        c = bpy.context.object
        c.scale = sc
        cut(s, c)
    sub = s.modifiers.new("s", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 2
    for p in s.data.polygons:
        p.use_smooth = True
    s.parent = r
    # inside: dark, with a spine of lit berths along the floor
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=1)
    inner = bpy.context.object
    inner.scale = (14.5, 5.8, 4.8)
    inner.location = (-1.0, 1.2, -0.2)
    inner.data.materials.append(DARK)
    for p in inner.data.polygons:
        p.use_smooth = True
    inner.parent = r
    for i in range(5):
        box("berth", (2.0, 0.5, 0.2), loc=(-8 + i * 3.4, -4.4, -1.5 + 0.15 * i), m=WIN, parent=r)
    point(r, (-2, -4.0, 0), 1800)
    r.rotation_euler = Euler((math.radians(-10), math.radians(20), math.radians(-28)))
    return r


# ---------------------------------------------------------------- 3. the hanging monoliths
def monoliths():
    r = root("monoliths")
    # plain monoliths, all on one long axis, hanging apart round an empty lit heart: nothing joins them
    blocks = [((5.0, 3.0, 28.0), (0.0, -6.0, 2.0), SAND),
              ((4.0, 4.0, 20.0), (6.0, 1.5, -3.5), DARK),
              ((3.4, 5.0, 23.0), (-5.5, 2.5, 1.0), SAND),
              ((2.6, 2.6, 13.0), (1.0, 6.5, 6.0), DARK),
              ((2.2, 2.2, 9.0), (-1.0, -1.5, -14.0), SAND)]
    for i, (size, loc, m) in enumerate(blocks):
        box("mono%d" % i, size, loc=loc, m=m, bevel=0.1, parent=r)
        # a lit seam down the face turned to the heart
        n = -Vector((loc[0], loc[1], 0)).normalized()
        off = Vector(loc) + n * (min(size[0], size[1]) / 2 + 0.03)
        if abs(n.x) > abs(n.y):
            box("seam", (0.06, 0.25, size[2] * 0.55), loc=off, m=WIN, parent=r)
        else:
            box("seam", (0.25, 0.06, size[2] * 0.55), loc=off, m=WIN, parent=r)
    point(r, (0, 0, 0), 6000, size=1.0)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=0.6, location=(0, 0, 0))
    core = bpy.context.object
    core.data.materials.append(GLOW)
    core.parent = r
    r.rotation_euler = Euler((math.radians(55), math.radians(-15), math.radians(35)))
    return r


def add_ship(at, yaw):
    bpy.ops.import_scene.gltf(filepath=SHIP)
    objs = [o for o in bpy.context.selected_objects]
    e = root("ship")
    for o in objs:
        if o.parent is None:
            o.parent = e
    e.scale = (2.5, 2.5, 2.5)  # (the carrier scale: 15 m)
    # glb nose is -Z in Godot = +Y in Blender after import; place beside the station
    e.location = at
    e.rotation_euler = Euler((0, 0, math.radians(yaw)))
    return e


def scene_setup():
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 64
    sc.cycles.use_denoising = True
    sc.view_settings.view_transform = "AgX"
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.012, 0.01, 0.02, 1)
    bg.inputs["Strength"].default_value = 1.0
    sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.0
    sun.data.color = (1.0, 0.88, 0.7)
    sun.data.angle = 0.02
    sun.rotation_euler = Euler((math.radians(55), 0, math.radians(-70)))
    sc.collection.objects.link(sun)
    fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN"))
    fill.data.energy = 0.35
    fill.data.color = (0.45, 0.55, 1.0)
    fill.rotation_euler = Euler((math.radians(-120), 0, math.radians(110)))
    sc.collection.objects.link(fill)


def shoot(path, dist, res, fov_deg, target=(0, 0, 0)):
    sc = bpy.context.scene
    cam = sc.camera
    d = Vector((1.0, -1.25, 0.55)).normalized() * dist
    cam.location = Vector(target) + d
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.angle = math.radians(fov_deg)
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    global SAND, DARK, GLOW, WIN
    os.makedirs(OUT, exist_ok=True)
    for name, build in [("cleft", cleft), ("shell", shell), ("monoliths", monoliths)]:
        clear()
        for m in list(bpy.data.materials):
            bpy.data.materials.remove(m)
        SAND = mat("sand", (0.62, 0.5, 0.36), 0.8)
        DARK = mat("dark", (0.035, 0.03, 0.03), 0.55)
        GLOW = mat("glow", (1, 0.7, 0.4), emit=(1.0, 0.62, 0.3), strength=12)
        WIN = mat("win", (1, 0.8, 0.5), emit=(1.0, 0.78, 0.5), strength=6)
        scene_setup()
        build()
        add_ship((25, 20, 2), 150)
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        bpy.context.scene.collection.objects.link(cam)
        bpy.context.scene.camera = cam
        shoot(os.path.join(OUT, name + "_near.png"), 95, (900, 675), 40, target=(11, 9, 0))
        shoot(os.path.join(OUT, name + "_far.png"), 150, (390, 260), 62, target=(11, 9, 0))
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, name + ".blend"))
        print("BLOCKOUT", name)


main()
