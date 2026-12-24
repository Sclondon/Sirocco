# The Drifter as one mesh (traffic, wrecks: 1 draw), from its painted .blend, as tools/ship_bake.py does for later ships.
#   blender -b --factory-startup art/ship/fleet/dune_ship/v5/dune_ship_v5_painted.blend --python tools/drifter_far.py
import bpy, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_bake as sb

sc = bpy.context.scene
for o in list(sc.objects):
    if o.name.startswith(("Leg", "VentGlow")):
        bpy.data.objects.remove(o)
ms = [o for o in sc.objects if o.type == "MESH"]
bpy.context.view_layer.update()
for o in ms:
    w = o.matrix_world.copy()
    o.parent = None
    o.matrix_world = w
bpy.ops.object.select_all(action="DESELECT")
for o in ms:
    o.select_set(True)
bpy.context.view_layer.objects.active = next(o for o in ms if o.name == "Hull")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
print("TRIS far", sum(len(p.vertices) - 2 for p in ob.data.polygons))
out = os.path.join(sb.SHIPS, "drifter_far.glb")
bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_materials="NONE", export_format="GLB", export_apply=False,
                          export_normals=True, export_yup=True, export_animations=False)
print("EXPORT", out, os.path.getsize(out))
