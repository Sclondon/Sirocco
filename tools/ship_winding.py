# Inside-out check for ships made of many closed bodies (surer than drifter_winding.py's rays, which stumble where two
# bodies share a corner or a bent panel folds): every loose body must be closed, wound one way throughout, and hold a
# positive volume.
#   blender -b <ship>.blend --python tools/ship_winding.py
import bpy, bmesh

bad = 0
for ob in bpy.context.scene.objects:
    if ob.type != "MESH":
        continue
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    left = set(bm.faces)
    n = 0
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
        n += 1
        edges = {e for f in piece for e in f.edges}
        open_ = sum(1 for e in edges if len(e.link_faces) != 2)
        turned = sum(1 for e in edges if len(e.link_faces) == 2 and not e.is_contiguous)
        vol = 0.0
        for f in piece:
            a = f.verts[0].co
            for i in range(1, len(f.verts) - 1):
                vol += a.dot(f.verts[i].co.cross(f.verts[i + 1].co)) / 6
        if open_ or turned or vol <= 0:
            bad += 1
            c = piece[0].calc_center_median()
            print("BODY", ob.name, "near", [round(x, 2) for x in c], "open", open_, "turned", turned, "volume", round(vol, 5))
    print("WIND", ob.name, "bodies", n)
    bm.free()
print("WIND total bad", bad)
