# The shipyard's part kit, v3: parts CUT OUT OF THE APPROVED FLEET SHIPS (the coordinator, 2026-12-22, after the
# side-by-side with the fleet: "the approved ships are thick, single sculpted masses with detail sunk into them, while
# the built ones are thin sticks with parts bolted on ... Cut the parts out of the approved ships"). The user's ask
# behind it: "a separate system where we can build modular space ships (still in this style), with real components
# like weapons, bodys, engines etc".
#
# Each source ship (assets/models/ships/<model>.glb, never changed) is copied, welded, cleaned, scaled so its hull
# section is about the kit's standard, and sliced across its length into nose, body and engine block. Near each cut
# the hull is eased over MORPH metres into ONE standard section (a rounded-square superellipse, SEC_W x SEC_H, centred
# on the joint axis), so any nose flows into any body and any body into any engine. The cut face is closed by a plain
# cap of exactly that section (a low plate in the cap colour), which is all you see of an empty joint.
# Colour: the three ships' own colour and normal maps are packed into one 2048 px atlas (one 1024 tile each, the
# fourth tile the cap colour), each ship's colour evened toward the Drifter's sand so mixed ships read as one; the UVs
# keep their layout, moved into their tile. One shared material (albedo + normal map) in shipyard/scripts/parts.gd.
# Joints: the standard of build_parts.py (plug <id>__plug_<type>_<size>, sockets <id>__sock_<type>_<size>_<n>; local
# +Z out, -Y ref), glow points on the engines' nozzles from the hulls' engine rows in scripts/data.gd. A voxel grid per
# part (<id>.vox.json) for the builder's room check, made with a nearest-surface inside test (the cut meshes are not
# watertight, so ray parity would not do).
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P shipyard/tools/build_cut_parts.py
import bpy, bmesh, math, os, struct, zlib, json, base64
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
YARD = os.path.dirname(HERE)
GAME = os.path.dirname(YARD)
SRC = os.path.join(GAME, "assets", "models", "ships")
OUT = os.path.join(YARD, "parts")
ART = os.path.join(YARD, "art")
VOX = 0.2

SEC_W, SEC_H, SEC_K = 3.3, 1.9, 0.55  # the standard joint section: width, height, superellipse power (<1 squarer)
MORPH = 0.8                            # metres over which a hull eases into the standard section at a cut
CAP_T = 0.03
SEC_N = 64

# per ship: model, scale (so its section near the cuts is about the standard), the two cuts (Blender y of the source,
# nose +Y): nose | body | engine, the atlas tile, the nozzles (Godot model space, from Data.HULLS) and decimation
SHIPS = {
    "dune": dict(model="dune_ship", scale=1.0, cuts=(0.9, -1.6), tile=(0, 0), tris=2600,
                 nozzles=[(-0.77, 0.3, 2.8), (0.77, 0.3, 2.8), (-0.77, -0.33, 2.8), (0.77, -0.33, 2.8)]),
    "twin": dict(model="twin_hull_gunship", scale=0.78, cuts=(0.3, -2.0), tile=(1, 0), tris=2600,
                 nozzles=[(-1.05, 0.38, 3.35), (1.05, 0.38, 3.35), (-1.05, -0.43, 3.35), (1.05, -0.43, 3.35)]),
    "imp": dict(model="imperial", scale=0.66, cuts=(1.5, -3.1), tile=(0, 1), tris=2600,
                nozzles=[(-0.92, 0.46, 4.4), (0.92, 0.46, 4.4), (-0.92, -0.92, 4.4), (0.92, -0.92, 4.4)]),
}
CAP_TILE = (1, 1)
COLOUR_TO = "dune"


def write_png(arr, path):
    a = (np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w = a.shape[0], a.shape[1]
    a2 = a.reshape(h, -1)
    raw = b"".join(b"\x00" + a2[r].tobytes() for r in range(h))

    def chunk(t, data):
        c = struct.pack(">I", len(data)) + t + data
        return c + struct.pack(">I", zlib.crc32(t + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def load_px(path):
    im = bpy.data.images.load(path)
    w, h = im.size
    a = np.array(im.pixels[:], np.float32).reshape(h, w, 4)[..., :3]
    bpy.data.images.remove(im)
    return a  # rows bottom to top, as Blender stores them


# ---------------------------------------------------------------- atlas
def build_atlas():
    alb = np.zeros((2048, 2048, 3), np.float32)
    nrm = np.zeros((2048, 2048, 3), np.float32)
    means = {}
    cols = {}
    for key, s in SHIPS.items():
        c = load_px(os.path.join(SRC, "%s_%s_color.jpg" % (s["model"], s["model"])))
        lum = c.mean(axis=2)
        m = (lum > 0.04)  # skip the black outside the islands
        means[key] = c[m].mean(axis=0)
        cols[key] = c
    target = means[COLOUR_TO]
    for key, s in SHIPS.items():
        c = cols[key]
        mean = means[key]
        # even the ship's colour toward the Drifter's: channel gains that bring its mean to the Drifter's mean
        # (a white hull turns sand but keeps its own light and dark and its panel lines)
        gain = target / np.maximum(mean, 1e-3)
        c = np.clip(c * gain, 0, 1)
        tx, ty = s["tile"]
        alb[ty * 1024:(ty + 1) * 1024, tx * 1024:(tx + 1) * 1024] = c
        n = load_px(os.path.join(SRC, "%s_%s_normal.jpg" % (s["model"], s["model"])))
        nrm[ty * 1024:(ty + 1) * 1024, tx * 1024:(tx + 1) * 1024] = n
        print("ATLAS", key, "mean", tuple(round(float(v), 3) for v in mean), "gain", tuple(round(float(v), 2) for v in gain))
    # the cap tile: the target sand a step darker, with fine grain and a few plate lines
    tx, ty = CAP_TILE
    yy, xx = np.mgrid[0:1024, 0:1024].astype(np.float32)
    rng = np.random.default_rng(3)
    grain = rng.random((1024, 1024)).astype(np.float32)
    lines = ((xx % 256 < 3) | (yy % 256 < 3)).astype(np.float32)
    capc = target * 1.15
    tilec = capc[None, None, :] * (0.94 + 0.08 * grain[..., None]) * (1.0 - 0.2 * lines[..., None])
    alb[ty * 1024:(ty + 1) * 1024, tx * 1024:(tx + 1) * 1024] = tilec
    nrm[ty * 1024:(ty + 1) * 1024, tx * 1024:(tx + 1) * 1024] = (0.5, 0.5, 1.0)
    write_png(alb[::-1], os.path.join(OUT, "parts_albedo.png"))
    write_png(nrm[::-1], os.path.join(OUT, "parts_normal.png"))


# ---------------------------------------------------------------- the standard section
def sec_scale(x, z):
    """How far to scale (x, z) (relative to the joint centre) to land on the standard section."""
    a, b = SEC_W / 2, SEC_H / 2
    p = 2.0 / SEC_K
    f = (abs(x) / a) ** p + (abs(z) / b) ** p
    if f < 1e-12:
        return 1.0
    return f ** (-1.0 / p)


def sec_points(n=SEC_N):
    out = []
    for i in range(n):
        t = 2 * math.pi * (i + 0.5) / n
        c, s = math.cos(t), math.sin(t)
        k = sec_scale(c, s)
        out.append((c * k, s * k))
    return out


# ---------------------------------------------------------------- mesh work
def load_ship(key):
    s = SHIPS[key]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, s["model"] + ".glb"))
    ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.transform(ob.matrix_world)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-4)
    # drop stray pieces: islands with few faces
    seen = set()
    islands = []
    for f in bm.faces:
        if f.index in seen:
            continue
        isl = [f]
        seen.add(f.index)
        k = 0
        while k < len(isl):
            for e in isl[k].edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        isl.append(g)
            k += 1
        islands.append(isl)
    islands.sort(key=len, reverse=True)
    stray = [f for isl in islands[1:] if len(isl) < 40 for f in isl]
    bmesh.ops.delete(bm, geom=stray, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.transform(Matrix.Scale(s["scale"], 4))
    # UVs into the ship's atlas tile
    uv = bm.loops.layers.uv.active
    tx, ty = s["tile"]
    for f in bm.faces:
        for l in f.loops:
            u, v = l[uv].uv
            l[uv].uv = ((min(max(u, 0.0), 1.0) + tx) * 0.5, (min(max(v, 0.0), 1.0) + ty) * 0.5)
    print("SHIP", key, "faces", len(bm.faces), "islands", len(islands), "stray faces dropped", len(stray))
    bpy.data.objects.remove(ob)
    return bm


def section_centre(bm, y):
    """Middle of the hull's section at y (from the edges the cut made)."""
    pts = []
    for e in bm.edges:
        a, b = e.verts[0].co, e.verts[1].co
        if (a.y - y) * (b.y - y) <= 0 and abs(a.y - b.y) > 1e-9:
            t = (y - a.y) / (b.y - a.y)
            pts.append(a.lerp(b, t))
    if not pts:
        return Vector((0, y, 0)), (0, 0)
    xs = [p.x for p in pts]
    zs = [p.z for p in pts]
    return Vector((0.0, y, (min(zs) + max(zs)) * 0.5)), (max(xs) - min(xs), max(zs) - min(zs))


def cut(bm_src, y_hi, y_lo):
    """The piece of the hull between two y planes (None = open that side)."""
    bm = bm_src.copy()
    for y, keep_below in ((y_hi, True), (y_lo, False)):
        if y is None:
            continue
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=(0, y, 0), plane_no=(0, 1, 0),
                               clear_outer=keep_below, clear_inner=not keep_below)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    return bm


def morph(bm, joints, reach=MORPH):
    """Ease the hull into the standard section at each joint: joints = [(y, centre_z, sign)] where sign is the side
    the part lies on (-1 below y, +1 above). Also shifts the part so each joint's centre is on the axis (z 0)."""
    ys = [j[0] for j in joints]
    for v in bm.verts:
        y = v.co.y
        # the z shift: linear between joints (one joint: constant)
        if len(joints) == 1:
            dz = -joints[0][1]
        else:
            (y0, z0, _), (y1, z1, _) = joints[0], joints[1]
            t = min(max((y - y0) / (y1 - y0), 0.0), 1.0)
            dz = -(z0 + (z1 - z0) * t)
        x, z = v.co.x, v.co.z + dz
        w = 0.0
        for jy, _cz, sign in joints:
            d = (y - jy) * sign  # distance into the part from that joint
            if d < reach:
                u = 1.0 - max(d, 0.0) / reach
                w = max(w, u * u * (3 - 2 * u))
        if w > 0:
            k = sec_scale(x, z)
            x, z = x + (x * k - x) * w, z + (z * k - z) * w
        v.co.x, v.co.z = x, z
    for jy, _cz, _s in joints:
        for v in bm.verts:
            if abs(v.co.y - jy) < 1e-4:
                v.co.y = jy


def add_cap(bm, y, sign):
    """A plain plate of the standard section closing the cut at y, facing out of the part (-sign along y)."""
    uv = bm.loops.layers.uv.active
    ring = sec_points()
    tx, ty = CAP_TILE
    out_y = -sign
    rings = []
    for d in (0.0, CAP_T):
        yy = y + out_y * d
        rings.append([bm.verts.new((x, yy, z)) for x, z in ring])
    faces = []
    n = len(ring)
    for j in range(n):
        k = (j + 1) % n
        faces.append(bm.faces.new((rings[0][j], rings[0][k], rings[1][k], rings[1][j])))
    faces.append(bm.faces.new(list(reversed(rings[0]))))
    faces.append(bm.faces.new(rings[1]))
    for f in faces:
        for l in f.loops:
            co = l.vert.co
            l[uv].uv = ((tx + 0.5 + co.x / 8.0) * 0.5, (ty + 0.5 + co.z / 8.0) * 0.5)
    # face the plate outward (the solid's normals point away from its middle)
    mid = Vector((0, y + out_y * CAP_T * 0.5, 0))
    for f in faces:
        if (f.calc_center_median() - mid).dot(f.normal) < 0:
            f.normal_flip()


def inside_test(tree, p):
    loc, nrm, idx, dist = tree.find_nearest(p)
    if loc is None:
        return False
    return (p - loc).dot(nrm) < 0


def voxelise(name, ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    cs = [v.co for v in bm.verts]
    lo = Vector((min(c.x for c in cs), min(c.y for c in cs), min(c.z for c in cs)))
    hi = Vector((max(c.x for c in cs), max(c.y for c in cs), max(c.z for c in cs)))
    glo = Vector((lo.x, lo.z, -hi.y))
    ghi = Vector((hi.x, hi.z, -lo.y))
    dims = [max(1, int(math.ceil((ghi[i] - glo[i]) / VOX))) for i in range(3)]
    bits = bytearray((dims[0] * dims[1] * dims[2] + 7) // 8)
    count = 0
    for iz in range(dims[2]):
        for iy in range(dims[1]):
            for ix in range(dims[0]):
                g = (glo.x + (ix + 0.5) * VOX, glo.y + (iy + 0.5) * VOX, glo.z + (iz + 0.5) * VOX)
                if inside_test(tree, Vector((g[0], -g[2], g[1]))):
                    k = ix + dims[0] * (iy + dims[1] * iz)
                    bits[k >> 3] |= 1 << (k & 7)
                    count += 1
    bm.free()
    with open(os.path.join(OUT, name + ".vox.json"), "w") as f:
        json.dump({"cell": VOX, "origin": [glo.x, glo.y, glo.z], "dims": dims,
                   "bits": base64.b64encode(bytes(bits)).decode()}, f)
    return count


def axes_matrix(pos, out, ref):
    out = Vector(out).normalized()
    ref = (Vector(ref) - out * out.dot(ref)).normalized()
    y = -ref
    x = y.cross(out)
    m = Matrix((x, y, out)).transposed().to_4x4()
    m.translation = Vector(pos)
    return m


def finish(name, bm, joints, tris):
    """Decimate, smooth, export with its joint empties, voxelise."""
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    now = sum(len(p.vertices) - 2 for p in me.polygons)
    if now > tris:
        mod = ob.modifiers.new("dec", "DECIMATE")
        mod.ratio = tris / now
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(40))
    bm2 = bmesh.new()
    bm2.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm2, faces=bm2.faces)
    bm2.to_mesh(me)
    bm2.free()
    tri = sum(len(p.vertices) - 2 for p in me.polygons)
    d = ob.dimensions
    vox = voxelise(name, ob)
    empties = []
    for jn, m in joints:
        e = bpy.data.objects.new(jn, None)
        e.empty_display_type = "ARROWS"
        e.empty_display_size = 0.4
        bpy.context.scene.collection.objects.link(e)
        e.matrix_world = m
        e.parent = ob
        empties.append(e)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    for e in empties:
        e.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_apply=True,
                              export_yup=True, export_materials="NONE", export_extras=False, export_tangents=False)
    print("PART %-12s tris %5d  %.1f x %.1f x %.1f m  joints %d  vox %d" % (name, tri, d.x, d.y, d.z, len(joints), vox))
    return ob


def build_ship(key):
    s = SHIPS[key]
    src = load_ship(key)
    k = s["scale"]
    y_n, y_e = s["cuts"][0] * k, s["cuts"][1] * k
    cn, sn = section_centre(src, y_n)
    ce, se = section_centre(src, y_e)
    print("SECTIONS", key, "nose cut %.2f m wide %.2f high (centre z %.2f)" % (sn[0], sn[1], cn.z),
          "engine cut %.2f wide %.2f high (centre z %.2f)" % (se[0], se[1], ce.z))
    parts = []
    # nose: above y_n; its joint at its rear, moved to the origin
    bm = cut(src, None, y_n)
    morph(bm, [(y_n, cn.z, +1)], min(MORPH, 0.4 * (max(v.co.y for v in bm.verts) - y_n)))
    add_cap(bm, y_n, +1)
    bm.transform(Matrix.Translation((0, -y_n, 0)))
    name = key + "_nose"
    parts.append((name, bm, [("%s__plug_cockpit_M" % name, axes_matrix((0, 0, 0), (0, -1, 0), (0, 0, 1)))]))
    # body: between the cuts; front joint at the origin, rear at -length
    L = y_n - y_e
    bm = cut(src, y_n, y_e)
    morph(bm, [(y_n, cn.z, -1), (y_e, ce.z, +1)])
    add_cap(bm, y_n, -1)
    add_cap(bm, y_e, +1)
    bm.transform(Matrix.Translation((0, -y_n, 0)))
    name = key + "_body"
    parts.append((name, bm, [
        ("%s__plug_body_M" % name, axes_matrix((0, 0, 0), (0, 1, 0), (0, 0, 1))),
        ("%s__sock_cockpit_M_0" % name, axes_matrix((0, 0, 0), (0, 1, 0), (0, 0, 1))),
        ("%s__sock_body_M_0" % name, axes_matrix((0, -L, 0), (0, -1, 0), (0, 0, 1))),
        ("%s__sock_engine_M_0" % name, axes_matrix((0, -L, 0), (0, -1, 0), (0, 0, 1))),
    ]))
    # engine: below y_e; joint at its front, at the origin; glow points on the nozzles
    bm = cut(src, y_e, None)
    morph(bm, [(y_e, ce.z, -1)], min(MORPH, 0.4 * (y_e - min(v.co.y for v in bm.verts))))
    add_cap(bm, y_e, -1)
    bm.transform(Matrix.Translation((0, -y_e, 0)))
    name = key + "_engine"
    js = [("%s__plug_engine_M" % name, axes_matrix((0, 0, 0), (0, 1, 0), (0, 0, 1)))]
    for i, (gx, gy, gz) in enumerate(s["nozzles"]):
        # Godot (x, y, z) -> Blender (x, -z, y); scaled, shifted like the part (z by the joint centre)
        p = Vector((gx * k, -gz * k - y_e, gy * k - ce.z))
        js.append(("%s__glow_%d" % (name, i), axes_matrix(p, (0, -1, 0), (0, 0, 1))))
    parts.append((name, bm, js))
    src.free()
    for name, bm, js in parts:
        finish(name, bm, js, s["tris"])


def main():
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_atlas()
    for key in SHIPS:
        build_ship(key)
    print("CUT PARTS DONE")


main()
