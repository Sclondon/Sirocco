# The two great-house ships whose shapes are rings round open middles, built in Blender instead of by the image
# generator (which fills or melts the gaps): Astrel, a sphere inside three crossed rings, and Corith, a walled ring
# with ten towers round an open centre. Written as art/ship/houses/<name>/<name>_gen_raw.glb in the game frame (nose
# +Y, up +Z, any scale), then coloured from the painting like the others: tools/build_fighter.py <name> houses.
#   blender -b --factory-startup --python tools/build_house_scripted.py -- astrel corith
# Every part is a closed solid wound outward (bmesh.ops.recalc_face_normals per part). Proportions read off the
# paintings; Claude's picks.
import bpy, bmesh, math, os, sys
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def ring(bm, radius, w, h, seg, mat=Matrix.Identity(4)):
    # a ring of rectangular section (w across, h tall) round the Z axis, then moved by mat
    loops = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        c, s = math.cos(a), math.sin(a)
        q = []
        for dr, dz in ((-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)):
            q.append(bm.verts.new(mat @ Vector(((radius + dr) * c, (radius + dr) * s, dz))))
        loops.append(q)
    faces = []
    for i in range(seg):
        a, b = loops[i], loops[(i + 1) % seg]
        for k in range(4):
            faces.append(bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k])))
    bmesh.ops.recalc_face_normals(bm, faces=faces)


def box(bm, centre, size, mat=Matrix.Identity(4), taper=1.0):
    # a box (taper < 1 narrows its top), moved by mat
    r = bmesh.ops.create_cube(bm, size=1.0)
    vs = r["verts"]
    for v in vs:
        k = taper if v.co.z > 0 else 1.0
        v.co = mat @ (Vector((v.co.x * size[0] * k, v.co.y * size[1] * k, v.co.z * size[2])) + Vector(centre))
    faces = list({f for v in vs for f in v.link_faces})
    bmesh.ops.recalc_face_normals(bm, faces=faces)


def build_astrel(bm):
    r = bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=20, radius=0.5)
    bmesh.ops.recalc_face_normals(bm, faces=list({f for v in r["verts"] for f in v.link_faces}))
    tilts = (Matrix.Rotation(math.radians(70), 4, "X") @ Matrix.Rotation(math.radians(25), 4, "Y"),
             Matrix.Rotation(math.radians(80), 4, "Y") @ Matrix.Rotation(math.radians(-30), 4, "X"),
             Matrix.Rotation(math.radians(15), 4, "X"))
    for m, rad in zip(tilts, (0.98, 0.9, 0.82)):
        ring(bm, rad, 0.13, 0.16, 72, m)
        for i in range(8):  # the clamp bands round each ring: short blocks standing proud of it
            a = 2 * math.pi * (i + 0.5) / 8
            rot = m @ Matrix.Rotation(a, 4, "Z")
            box(bm, (rad, 0, 0), (0.17, 0.07, 0.2), rot)


def build_corith(bm):
    # the wall: an outer ring, a lower stepped base, a walkway ring inside; ten towers on the rim; battlements
    ring(bm, 0.85, 0.3, 0.2, 80)
    ring(bm, 0.8, 0.36, 0.08, 80, Matrix.Translation((0, 0, -0.13)))
    ring(bm, 0.66, 0.06, 0.12, 80, Matrix.Translation((0, 0, 0.04)))
    for i in range(10):
        a = 2 * math.pi * i / 10
        rot = Matrix.Rotation(a, 4, "Z")
        box(bm, (1.0, 0, 0.06), (0.16, 0.14, 0.46), rot, taper=0.75)
        box(bm, (1.0, 0, -0.2), (0.2, 0.18, 0.1), rot)
    for i in range(50):
        a = 2 * math.pi * (i + 0.5) / 50
        box(bm, (0.97, 0, 0.13), (0.03, 0.045, 0.05), Matrix.Rotation(a, 4, "Z"))


for name in sys.argv[sys.argv.index("--") + 1:]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    {"astrel": build_astrel, "corith": build_corith}[name](bm)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    d = os.path.join(ROOT, "art", "ship", "houses", name)
    os.makedirs(d, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(d, name + "_gen_raw.glb"), export_format="GLB",
                              use_selection=True, export_yup=True)
    print("SCRIPTED", name, "tris", len(me.polygons))
