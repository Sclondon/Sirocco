# Look at fleet ships: four sides each (nose-on, left side, rear, top, plus a 3/4 view), or the 3x3 turntable.
#   blender -b --factory-startup --python tools/look_fleet.py -- look <out_dir> <glb>...
#   blender -b --factory-startup --python tools/look_fleet.py -- spin <out_dir> <glb>...   (72 frames per ship)
# Writes PNGs per ship; stacking them into sheets and GIFs is done with ffmpeg afterwards.
import bpy, math, os, sys
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
MODE, OUT, GLBS = args[0], args[1], args[2:]
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
try:
    sc.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    sc.render.engine = "BLENDER_EEVEE"
sc.render.film_transparent = False
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("W")
sc.world = w
w.use_nodes = True
bgn = w.node_tree.nodes["Background"]
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3.5
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-40))
sc.collection.objects.link(sun)
fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "SUN"))
fill.data.energy = 1.0
fill.rotation_euler = (math.radians(-120), 0, math.radians(140))
sc.collection.objects.link(fill)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
sc.collection.objects.link(cam)
sc.camera = cam


def load(path):
    before = set(sc.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in sc.objects if o not in before]
    root = bpy.data.objects.new("Root", None)
    sc.collection.objects.link(root)
    for o in new:
        if o.parent is None:
            o.parent = root
    meshes = [o for o in new if o.type == "MESH"]
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    return root, new, (lo + hi) / 2, (hi - lo)


def aim(direction, center, radius, ortho, size=None):
    d = Vector(direction).normalized()
    cam.location = center + d * radius * 4
    fwd = -d
    up = Vector((0, 0, 1)) if abs(d.z) < 0.99 else Vector((0, 1, 0))
    right = fwd.cross(up).normalized()
    up = right.cross(fwd)
    from mathutils import Matrix
    cam.rotation_euler = Matrix((right, up, -fwd)).transposed().to_euler()
    if ortho:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = max(size) * 1.15
    else:
        cam.data.type = "PERSP"
        cam.data.lens = 50
        cam.location = center + d * radius * 3.4
    cam.data.clip_end = radius * 20


for path in GLBS:
    name = os.path.splitext(os.path.basename(path))[0]
    root, objs, center, size = load(path)
    radius = size.length / 2
    if MODE == "look":
        bgn.inputs[0].default_value = (0.35, 0.35, 0.37, 1)
        sc.render.resolution_x = sc.render.resolution_y = 320
        # nose is Blender +Y
        for tag, dvec, ortho in (("a_front", (0, 1, 0), True), ("b_left", (-1, 0, 0), True),
                                 ("c_back", (0, -1, 0), True), ("d_top", (0, 0, 1), True),
                                 ("e_34", (-0.8, 0.9, 0.55), False), ("f_under", (0.6, -0.5, -0.6), False)):
            aim(dvec, center, radius, ortho, size)
            sc.render.filepath = os.path.join(OUT, f"{name}_{tag}.png")
            bpy.ops.render.render(write_still=True)
    else:
        bgn.inputs[0].default_value = (0.055, 0.035, 0.025, 1)
        sc.render.resolution_x, sc.render.resolution_y = 320, 200
        aim((-0.75, 0.75, 0.5), center, radius * 1.05, False)
        for f in range(72):
            root.rotation_euler = (0, 0, math.radians(f * 5))
            sc.render.filepath = os.path.join(OUT, name, f"f{f:02d}.png")
            bpy.ops.render.render(write_still=True)
    for o in objs + [root]:
        bpy.data.objects.remove(o, do_unlink=True)
print("DONE")
