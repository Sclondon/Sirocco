# A house ship's one-mesh version again, lighter: as tools/ship_bake.py joins it, then without the faces its joined parts
# hide from every side, and with --keep=0.6 only that share of its triangles (the smallest cut edges go first). From its painted .blend, after its bake, before tools/ship_import.sh:
#   blender -b --factory-startup art/ship/houses/<name>/v2/<name>_painted.blend --python tools/house_far.py -- <name> [part prefixes to leave out ...]
import bpy, os, sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_bake as sb

args = sys.argv[sys.argv.index("--") + 1:]
keep = next((float(a[7:]) for a in args if a.startswith("--keep=")), 1.0)
name, *drop = [a for a in args if not a.startswith("--")]
sc = bpy.context.scene
for o in list(sc.objects):
    if o.name.startswith(("Leg", "VentGlow", "Works", *drop)):
        bpy.data.objects.remove(o)
ms = [o for o in sc.objects if o.type == "MESH"]
bpy.context.view_layer.update()
for o in ms:
    if o.data.users > 1:
        o.data = o.data.copy()
    w = o.matrix_world.copy()
    o.parent = None
    o.matrix_world = w
bpy.ops.object.select_all(action="DESELECT")
for o in ms:
    o.select_set(True)
ob = next(o for o in ms if o.name == "Hull")
bpy.context.view_layer.objects.active = ob
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.join()
me = ob.data
key = lambda v: tuple(round(x, 4) for x in v)
# (a face keeps its corners' normals: taking faces out would bend the stored ones)
kept = {}
for p in me.polygons:
    for li, v in zip(p.loop_indices, p.vertices):
        kept[(key(p.center), key(me.vertices[v].co))] = me.corner_normals[li].vector.copy()
print("CULL far", sb.cull(ob), "of", sum(len(p.vertices) - 2 for p in me.polygons) )
out = []
for p in me.polygons:
    for li, v in zip(p.loop_indices, p.vertices):
        out.append(tuple(kept.get((key(p.center), key(me.vertices[v].co)), p.normal)))
me.normals_split_custom_set(out)
if keep < 1.0:
    m = ob.modifiers.new("d", "DECIMATE")
    m.ratio = keep
    m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=m.name)
    # (the stored normals went with the edges: round again across folds under 38 degrees)
    me.normals_split_custom_set([(0.0, 0.0, 0.0)] * len(me.loops))
    bpy.ops.object.shade_smooth_by_angle(angle=0.66)
    print("KEPT", len(me.polygons))
f = os.path.join(sb.SHIPS, name + "_far.glb")
bpy.ops.export_scene.gltf(filepath=f, use_selection=True, export_materials="NONE", export_format="GLB", export_apply=False, export_normals=True, export_yup=True, export_animations=False)
print("EXPORT", f, os.path.getsize(f))
