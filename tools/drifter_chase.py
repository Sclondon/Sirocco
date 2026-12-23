# The Drifter v4 beside the model in the game now, seen as the chase camera sees it (behind and above, 33 degrees
# down, the in-game pitch), plus a three-quarter view. Run on the v4 .blend:
#   blender -b art/ship/fleet/dune_ship/v4/dune_ship_v4.blend --python tools/drifter_chase.py -- <out dir>
import bpy, math, os, sys
from mathutils import Vector

out = sys.argv[sys.argv.index("--") + 1]
os.makedirs(out, exist_ok=True)
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sc = bpy.context.scene
v4 = [o for o in sc.objects if o.type == "MESH"]
before = set(sc.objects)
bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "models", "ships", "dune_ship.glb"))
old = [o for o in sc.objects if o not in before]
roots = [o for o in old if o.parent is None]
for o in roots:
    o.location.x += 4.6          # the present model to the right, the same size (6 m)
for o in v4:
    if o.parent is None:
        o.location.x -= 4.6 if o.name not in ("Pod_L", "Pod_R") else 0
for o in v4:                     # the side hulls carry their own pivots: move them with the rest
    if o.parent is None and o.name in ("Pod_L", "Pod_R"):
        o.location.x -= 4.6
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "SINGLE"
sc.display.shading.single_color = (0.72, 0.70, 0.66)
sc.display.shading.show_cavity = True
sc.display.shading.cavity_type = "BOTH"
sc.render.film_transparent = False
sc.world = sc.world or bpy.data.worlds.new("w")
sc.render.resolution_x = 1400
sc.render.resolution_y = 700
cam = bpy.data.objects.new("chase", bpy.data.cameras.new("chase"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.lens = 40
for name, az, el, dist in (("chase", 180, 33, 17), ("threeq", 140, 24, 17), ("high", 160, 55, 17)):
    a, e = math.radians(az), math.radians(el)
    d = Vector((math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e)))
    cam.location = d * dist
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(out, "side_by_side_%s.png" % name)
    bpy.ops.render.render(write_still=True)
print("CHASE", out)
