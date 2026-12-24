# Inside-out check for every part of the v4 .blend: a ray from each triangle's middle along its normal must leave
# that part's own skin an even number of times (blender-models skill). Prints BAD counts per part.
#   blender -b art/ship/fleet/dune_ship/v4/dune_ship_v4.blend --python tools/drifter_winding.py
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

bad_all = 0
for ob in bpy.context.scene.objects:
    if ob.type != "MESH":
        continue
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.transform(ob.matrix_world)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    bad = 0
    for f in bm.faces:
        if f.calc_area() < 1e-7:
            continue
        odd = 0
        for jit in ((0, 0, 0), (0.013, -0.021, 0.017), (-0.019, 0.011, -0.023)):   # a ray through an edge counts twice: try three
            d = (f.normal + Vector(jit)).normalized()
            p = f.calc_center_median() + f.normal * 1e-4
            hits = 0
            for _ in range(50):
                loc, nrm, idx, dist = tree.ray_cast(p, d)
                if loc is None:
                    break
                hits += 1
                p = loc + d * 1e-4
            odd += hits % 2
        if odd >= 2:
            bad += 1
    print("WIND", ob.name, len(bm.faces), "bad", bad)
    bad_all += bad
    bm.free()
print("WIND total bad", bad_all)
