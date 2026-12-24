# Inside-out check for every closed body of the Drifter's .blend (parts are several bodies set into each other, so
# each loose piece is checked alone): a ray from each triangle's middle along its normal must leave that piece's own
# skin an even number of times (blender-models skill). Prints BAD counts per part.
#   blender -b art/ship/fleet/dune_ship/v5/dune_ship_v5.blend --python tools/drifter_winding.py
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

bad_all = 0
for ob in bpy.context.scene.objects:
    if ob.type != "MESH":
        continue
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    left = set(bm.faces)
    pieces = bad = open_edges = 0
    while left:
        st = [left.pop()]
        piece = list(st)
        while st:
            for e in st.pop().edges:
                for g in e.link_faces:
                    if g in left:
                        left.discard(g)
                        st.append(g)
                        piece.append(g)
        pieces += 1
        ids = {}
        co = []
        for f in piece:
            for v in f.verts:
                if v not in ids:
                    ids[v] = len(co)
                    co.append(v.co.copy())
        open_edges += sum(1 for e in {e for f in piece for e in f.edges} if len(e.link_faces) != 2)
        tree = BVHTree.FromPolygons(co, [[ids[v] for v in f.verts] for f in piece])
        for f in piece:
            if f.calc_area() < 1e-6:
                continue
            odd = 0
            for jit in ((0, 0, 0), (0.013, -0.021, 0.017), (-0.019, 0.011, -0.023)):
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
    print("WIND", ob.name, "pieces", pieces, "tris", len(bm.faces), "open", open_edges, "bad", bad)
    bad_all += bad
    bm.free()
print("WIND total bad", bad_all)
