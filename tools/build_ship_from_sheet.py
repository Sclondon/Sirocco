# One fleet ship from the user's turnaround sheet: the generator's shape, the sheet projected on as the colour.
# The player ship v3 method (tools/build_player_ship_v3.py), generalised over the table in tools/fleet_ships.py.
#   blender -b --factory-startup --python tools/build_ship_from_sheet.py -- <name>
# In:  art/ship/fleet/<name>/<name>_gen_raw.glb (local Hunyuan3D-2mv, recenter false, views from
#      tools/cut_fleet_sheet.py; gitignored), art/ship/fleet/<name>/views/*.png (the sheet's five views)
# Out: art/ship/fleet/<name>/<name>.blend, <name>_{color,normal}.png,
#      assets/models/ships/<name>.glb (nose -Z in Godot, largest dimension = size m, one material, JPEG textures),
#      plus <name>_emit.png for a ship with a "lining", and longer by its "stretch" (fleet_ships.py).
# Steps: mild bilateral normal filter on the raw shape (crease sharpening), the ship's optional "cuts" (fleet_ships.py:
# top-view prisms the generator filled in, removed by exact boolean), collapse-decimate to the budget,
# 30 deg angle-based sharp shading, normal map baked from the raw shape and high-passed, colour = the sheet's views
# projected along the axes weighted by facing^3 and by a ray test (can the view see this texel?), dark crease seams.
# Everything is worked in the generator's frame (its front view faces Blender -Y, up +Z; an upright ship stands
# nose-up), then turned to the game's frame at the end.
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
from fleet_ships import SHIPS

ROOT = os.path.dirname(TOOLS)
NAME = sys.argv[sys.argv.index("--") + 1]
CFG = SHIPS[NAME]
DIR = os.path.join(ROOT, "art", "ship", "fleet", NAME)
RAW = os.path.join(DIR, NAME + "_gen_raw.glb")
OUT_GLB = os.path.join(ROOT, "assets", "models", "ships", NAME + ".glb")
os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
SIZE = CFG["size"]
TRIS = CFG["tris"]
UPRIGHT = CFG["upright"]
SHARP_DEG = 30.0
TEX = CFG.get("tex", 1024)
NRM_HIGHPASS = 6.0
SEAM = 0.5
K = SIZE / 6.0  # bake distances were tuned on the 6 m player ship

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=RAW)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in meshes:
    mw = o.matrix_world.copy()
    o.parent = None
    o.matrix_world = mw
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
hi = bpy.context.view_layer.objects.active
for o in list(bpy.context.scene.objects):
    if o != hi:
        bpy.data.objects.remove(o)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = hi.data
co = np.zeros(len(me.vertices) * 3)
me.vertices.foreach_get("co", co)
co = co.reshape(-1, 3)
lo_b, hi_b = co.min(0), co.max(0)
co -= (lo_b + hi_b) / 2
co *= SIZE / (hi_b - lo_b).max()


def sharpen(V, F, normal_iters=20, sigma_r=0.35, vert_iters=20):
    # bilateral normal filtering (Zheng et al. 2011) over edge-adjacent faces, then vertex fit (Sun et al. 2007)
    nf = len(F)
    e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
    fid = np.tile(np.arange(nf), 3)
    e.sort(1)
    key = e[:, 0] * (len(V) + 1) + e[:, 1]
    o = np.argsort(key, kind="stable")
    ks, fs = key[o], fid[o]
    same = ks[1:] == ks[:-1]
    I = np.concatenate([fs[:-1][same], fs[1:][same]])
    J = np.concatenate([fs[1:][same], fs[:-1][same]])

    def geo(V):
        p0, p1, p2 = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
        n = np.cross(p1 - p0, p2 - p0)
        ar = np.linalg.norm(n, axis=1)
        return n / np.maximum(ar, 1e-12)[:, None], (p0 + p1 + p2) / 3, ar / 2
    n, c, ar = geo(V)
    ss = np.linalg.norm(c[I] - c[J], axis=1).mean()
    for _ in range(normal_iters):
        w = ar[J] * np.exp(-np.linalg.norm(c[I] - c[J], axis=1) ** 2 / (2 * ss ** 2)) \
            * np.exp(-np.linalg.norm(n[I] - n[J], axis=1) ** 2 / (2 * sigma_r ** 2))
        acc = n * ar[:, None]
        for k in range(3):
            acc[:, k] += np.bincount(I, weights=w * n[J, k], minlength=nf)
        n = acc / np.maximum(np.linalg.norm(acc, axis=1), 1e-12)[:, None]
    cnt = np.maximum(np.bincount(F.ravel(), minlength=len(V)), 1).astype(float)
    for _ in range(vert_iters):
        _, c, _ = geo(V)
        d = np.zeros_like(V)
        for k in range(3):
            vi = F[:, k]
            proj = ((c - V[vi]) * n).sum(1)
            for ax in range(3):
                d[:, ax] += np.bincount(vi, weights=n[:, ax] * proj, minlength=len(V))
        V = V + d / cnt[:, None]
    return V


FF = np.zeros(len(me.polygons) * 3, np.int64)
me.polygons.foreach_get("vertices", FF)
co = sharpen(co, FF.reshape(-1, 3))
me.vertices.foreach_set("co", co.ravel())
me.update()
hi.name = "ShipRaw"


def apply_cuts(obj, cuts, co):
    # Post-generator fix (fleet_ships.py "cuts"): remove top-view prisms the generator filled in, exact boolean.
    lo_c, hi_c = co.min(0), co.max(0)
    for i, cut in enumerate(cuts):
        zl, zh = cut.get("z", (lo_c[2] - 1, hi_c[2] + 1))
        pts = [(x, lo_c[1] + f * (hi_c[1] - lo_c[1])) for x, f in cut["poly"]]  # nose at -Y
        cm = bpy.data.meshes.new("cut%d" % i)
        n = len(pts)
        verts = [(x, y, zl) for x, y in pts] + [(x, y, zh) for x, y in pts]
        faces = [list(range(n))[::-1], list(range(n, 2 * n))] + \
                [[k, (k + 1) % n, n + (k + 1) % n, n + k] for k in range(n)]
        cm.from_pydata(verts, [], faces)
        cbm = bmesh.new()
        cbm.from_mesh(cm)
        bmesh.ops.recalc_face_normals(cbm, faces=cbm.faces)
        cbm.to_mesh(cm)
        cbm.free()
        cobj = bpy.data.objects.new("cut%d" % i, cm)
        bpy.context.scene.collection.objects.link(cobj)
        b = obj.modifiers.new("cut", "BOOLEAN")
        b.operation = "DIFFERENCE"
        b.solver = "EXACT"
        b.object = cobj
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier="cut")
        bpy.data.objects.remove(cobj)
        bpy.data.meshes.remove(cm)
    tb = bmesh.new()
    tb.from_mesh(obj.data)
    bmesh.ops.triangulate(tb, faces=tb.faces)
    tb.to_mesh(obj.data)
    tb.free()
    obj.data.update()
    c2 = np.zeros(len(obj.data.vertices) * 3)
    obj.data.vertices.foreach_get("co", c2)
    return c2.reshape(-1, 3)


if CFG.get("cuts"):
    co = apply_cuts(hi, CFG["cuts"], co)
    print("CUT %d prisms, raw tris now %d" % (len(CFG["cuts"]), len(hi.data.polygons)))

# Optional lengthening (fleet_ships.py "stretch"): stretch a plain slab [a, b] so the ship grows by n colour modules,
# then recentre. src_y() maps a lengthened y back to the sheet's y for the colour, repeating the module band.
ST = CFG.get("stretch")
L0 = co[:, 1].max() - co[:, 1].min()
Y0 = co[:, 1].min()
DL = 0.0
if ST:
    G1 = Y0 + ST["mod"][0] * L0
    G2 = Y0 + ST["mod"][1] * L0
    MOD = G2 - G1
    DL = ST["n"] * MOD
    a_, b_ = ST["a"], ST["b"]
    assert G1 < a_ < b_ < G2
    y = co[:, 1]
    k = (b_ - a_ + DL) / (b_ - a_)
    co[:, 1] = np.where(y < a_, y, np.where(y > b_, y + DL, a_ + (y - a_) * k)) - DL / 2
    hi.data.vertices.foreach_set("co", co.ravel())
    hi.data.update()
    print("STRETCH module %.2f m x %d: length %.2f -> %.2f" % (MOD, ST["n"], L0, L0 + DL))


def src_y(y):
    if not ST:
        return y
    y = y + DL / 2
    return np.where(y < G1, y, np.where(y < G2 + DL, G1 + np.mod(y - G1, MOD), y - DL))


d = co.max(0) - co.min(0)
print("RAW tris %d  extent x %.2f y %.2f z %.2f" % (len(me.polygons), *d))

lo = hi.copy()
lo.data = hi.data.copy()
lo.name = NAME
lo.data.name = NAME
bpy.context.scene.collection.objects.link(lo)
n_tris = sum(len(p.vertices) - 2 for p in lo.data.polygons)
dec = lo.modifiers.new("dec", "DECIMATE")
dec.ratio = TRIS / n_tris
dec.use_collapse_triangulate = True
bpy.context.view_layer.objects.active = lo
bpy.ops.object.select_all(action="DESELECT")
lo.select_set(True)
bpy.ops.object.modifier_apply(modifier="dec")
bm = bmesh.new()
bm.from_mesh(lo.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
bmesh.ops.triangulate(bm, faces=bm.faces)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(lo.data)
bm.free()
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(SHARP_DEG), keep_sharp_edges=False)
print("LOW tris", len(lo.data.polygons))

bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.003)
bpy.ops.uv.pack_islands(rotate=True, margin=0.003)
bpy.ops.object.mode_set(mode="OBJECT")

sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 1
sc.cycles.device = "CPU"


def new_img(name, float_buf=False, non_color=False):
    im = bpy.data.images.new(name, TEX, TEX, alpha=False, float_buffer=float_buf)
    if non_color:
        im.colorspace_settings.name = "Non-Color"
    return im


mat = bpy.data.materials.new("ShipBake")
mat.use_nodes = True
nt = mat.node_tree
for n in list(nt.nodes):
    nt.nodes.remove(n)
out = nt.nodes.new("ShaderNodeOutputMaterial")
emit = nt.nodes.new("ShaderNodeEmission")
geo = nt.nodes.new("ShaderNodeNewGeometry")
tco = nt.nodes.new("ShaderNodeTexCoord")
vm = nt.nodes.new("ShaderNodeVectorMath")
bev = nt.nodes.new("ShaderNodeBevel")
bev.samples = 16
bev.inputs["Radius"].default_value = 0.025 * K
dotn = nt.nodes.new("ShaderNodeVectorMath")
dotn.operation = "DOT_PRODUCT"
nt.links.new(emit.outputs[0], out.inputs[0])
tex = nt.nodes.new("ShaderNodeTexImage")
nt.nodes.active = tex
lo.data.materials.clear()
lo.data.materials.append(mat)
cv = np.array([v.co[:] for v in lo.data.vertices])
bb_lo, bb_hi = cv.min(0), cv.max(0)
bb_size = bb_hi - bb_lo


def bake_emit(img, src_socket, encode):
    for l in list(nt.links):
        if l.to_node in (emit, vm):
            nt.links.remove(l)
    vm.operation = "MULTIPLY_ADD"
    if encode == "pos":
        vm.inputs[1].default_value = tuple(1.0 / bb_size)
        vm.inputs[2].default_value = tuple(-bb_lo / bb_size)
    else:
        vm.inputs[1].default_value = (0.5, 0.5, 0.5)
        vm.inputs[2].default_value = (0.5, 0.5, 0.5)
    nt.links.new(src_socket, vm.inputs[0])
    nt.links.new(vm.outputs[0], emit.inputs[0])
    tex.image = img
    bpy.ops.object.select_all(action="DESELECT")
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    bpy.ops.object.bake(type="EMIT", margin=8)
    return np.array(img.pixels[:]).reshape(TEX, TEX, 4)[::-1, :, :3].copy()


pos_img = new_img("pos", True, True)
nrm_img = new_img("nrm", True, True)
P = bake_emit(pos_img, tco.outputs["Object"], "pos") * bb_size + bb_lo
N = bake_emit(nrm_img, geo.outputs["Normal"], "nrm") * 2 - 1
N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-6)
nt.links.new(bev.outputs[0], dotn.inputs[0])
nt.links.new(geo.outputs["True Normal"], dotn.inputs[1])
seam_img = new_img("seam", True, True)
for l in list(nt.links):
    if l.to_node in (emit, vm):
        nt.links.remove(l)
nt.links.new(dotn.outputs["Value"], emit.inputs[0])
tex.image = seam_img
bpy.ops.object.bake(type="EMIT", margin=8)
SEAMV = np.array(seam_img.pixels[:]).reshape(TEX, TEX, 4)[::-1, :, 0].copy()
valid = np.linalg.norm(N, axis=2) > 0.5
# where each texel sits on the sheet's views (a lengthened ship reads its repeated band)
PV = P.copy()
PV[..., 1] = src_y(P[..., 1])
VB_lo = bb_lo.copy()
VB_size = bb_size.copy()
if ST:
    VB_lo[1] += DL / 2
    VB_size[1] -= DL


def load_view(name):
    im = bpy.data.images.load(os.path.join(DIR, "views", name + ".png"))
    w, h = im.size
    a = np.array(im.pixels[:]).reshape(h, w, 4)[::-1]
    ys, xs = np.where(a[..., 3] > 0.5)
    return a, (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)


# Generator frame: image-right axis, image-down axis (index, sign), direction toward the viewer.
VIEWS = {
    "front": ((0, 1), (2, -1), (0, -1, 0)),
    "back":  ((0, -1), (2, -1), (0, 1, 0)),
    "left":  ((1, 1), (2, -1), (1, 0, 0)),   # nose (-Y) at the picture's left edge: seen from +X
    "right": ((1, -1), (2, -1), (-1, 0, 0)),
}
if not UPRIGHT:
    VIEWS["top"] = ((1, 1), (0, 1), (0, 0, 1))  # nose left, seen from above


def sample(img_box, ur, vd):
    a, (x0, y0, x1, y1) = img_box

    def frac(axis_sign):
        i, s = axis_sign
        t = (PV[..., i] - VB_lo[i]) / VB_size[i]
        return t if s > 0 else 1 - t
    u = x0 + frac(ur) * (x1 - x0 - 1)
    v = y0 + frac(vd) * (y1 - y0 - 1)
    xi = np.clip(np.round(u).astype(int), 0, a.shape[1] - 1)
    yi = np.clip(np.round(v).astype(int), 0, a.shape[0] - 1)
    return a[yi, xi]


fa, _ = load_view("front")
DARK = np.median(fa[fa[..., 3] > 0.5][:, :3], axis=0) * 0.45  # hidden recesses: the hull colour, darkened
bm = bmesh.new()
bm.from_mesh(lo.data)
tree = BVHTree.FromBMesh(bm)
bm.free()
iy, ix = np.where(valid)
pts = P[iy, ix] + N[iy, ix] * 0.004 * K
col = np.zeros(P.shape)
wsum = np.zeros(P.shape[:2])
for name, (ur, vd, dvec) in VIEWS.items():
    s = sample(load_view(name), ur, vd)
    facing = np.clip((N * np.array(dvec)).sum(axis=2), 0, 1)
    vis = np.zeros(P.shape[:2])
    dv = Vector(dvec)
    sel = np.where(facing[iy, ix] > 0.02)[0]
    for k in sel:
        if tree.ray_cast(Vector(pts[k]), dv)[0] is None:
            vis[iy[k], ix[k]] = 1.0
    w = facing ** 3 * s[..., 3] * (0.03 + 0.97 * vis)
    col += s[..., :3] * w[..., None]
    wsum += w
    print("VIEW", name, "seen texels", int(vis.sum()))
col = np.where(wsum[..., None] > 1e-3, col / np.maximum(wsum, 1e-3)[..., None], DARK)
LIN = CFG.get("lining")
EMIT = None
if LIN:
    # The bore: texels whose normal looks in at the ship's axis (Y) rather than along it. Dark steel plates with a
    # glowing ring under each of the hull's repeated grooves (and the two real ones), soft-edged.
    rr = np.maximum(np.hypot(P[..., 0], P[..., 2]), 1e-6)
    inward = -(N[..., 0] * P[..., 0] + N[..., 2] * P[..., 2]) / rr
    bore = np.clip((inward - 0.45) / 0.25, 0, 1) * valid
    yy = P[..., 1] + DL / 2  # un-recentred, as the module grooves were measured
    rings = [G1 + i * MOD for i in range(ST["n"] + 2)] if ST else []
    dist = np.full(P.shape[:2], 1e9)
    for g in rings:
        dist = np.minimum(dist, np.abs(yy - g))
    ring = np.clip(1 - (dist - LIN["ring_w"] / 2) / 0.12, 0, 1) * bore
    ang = np.arctan2(P[..., 2], P[..., 0])
    seams = (np.abs(np.mod(ang / (2 * np.pi) * 24, 1) - 0.5) > 0.47) | (np.abs(np.mod((yy - G1) / (MOD / 2), 1) - 0.5) > 0.485)
    plate = np.where(seams, 0.09, 0.2)[..., None] * np.array([1.0, 1.0, 1.08])
    lc = np.array(LIN["col"])
    col = col * (1 - bore[..., None]) + plate * bore[..., None]
    col = col * (1 - ring[..., None]) + (0.35 + 0.65 * lc) * ring[..., None]
    EMIT = ring[..., None] * lc
    print("LINING bore texels %d, ring texels %d" % (int((bore > 0.5).sum()), int((ring > 0.5).sum())))
seam = np.clip((SEAMV - 0.75) / 0.2, 0, 1)
col *= (1 - SEAM) + SEAM * seam[..., None]
color_img = bpy.data.images.new(NAME + "_color", TEX, TEX, alpha=False)
px = np.ones((TEX, TEX, 4))
px[..., :3] = np.clip(col, 0, 1)
color_img.pixels[:] = px[::-1].ravel()
color_img.filepath_raw = os.path.join(DIR, NAME + "_color.png")
color_img.file_format = "PNG"
color_img.save()

nrm_raw = new_img("nrm_raw", True, True)
tex.image = nrm_raw
bpy.ops.object.select_all(action="DESELECT")
hi.select_set(True)
lo.select_set(True)
bpy.context.view_layer.objects.active = lo
bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=0.04 * K, max_ray_distance=0.12 * K,
                    normal_space="TANGENT", margin=8)
NM = np.array(nrm_raw.pixels[:]).reshape(TEX, TEX, 4)[..., :3] * 2 - 1


def blur(a, r):
    r = int(r)
    k = 2 * r + 1
    p = np.pad(a, ((r, r), (r, r)), mode="edge")
    c = p.cumsum(0).cumsum(1)
    c = np.pad(c, ((1, 0), (1, 0)))
    return (c[k:, k:] - c[:-k, k:] - c[k:, :-k] + c[:-k, :-k]) / (k * k)


m = (np.linalg.norm(NM, axis=2) > 0.5).astype(float)
mb = np.maximum(blur(m, NRM_HIGHPASS), 1e-3)
for ch in (0, 1):
    NM[..., ch] = NM[..., ch] - blur(NM[..., ch] * m, NRM_HIGHPASS) / mb
NM[..., 0:2] *= 1.3
NM[..., 2] = np.sqrt(np.clip(1 - NM[..., 0] ** 2 - NM[..., 1] ** 2, 0.05, 1))
nrm_out = new_img(NAME + "_normal", False, True)
q = np.ones((TEX, TEX, 4))
q[..., :3] = np.clip(NM * 0.5 + 0.5, 0, 1)
nrm_out.pixels[:] = q.ravel()
nrm_out.filepath_raw = os.path.join(DIR, NAME + "_normal.png")
nrm_out.file_format = "PNG"
nrm_out.save()

lo.data.materials.clear()
fm = bpy.data.materials.new(NAME)
fm.use_nodes = True
ft = fm.node_tree
bsdf = next(n for n in ft.nodes if n.type == "BSDF_PRINCIPLED")
ct = ft.nodes.new("ShaderNodeTexImage")
ct.image = color_img
nt_ = ft.nodes.new("ShaderNodeTexImage")
nt_.image = nrm_out
nmap = ft.nodes.new("ShaderNodeNormalMap")
ft.links.new(ct.outputs[0], bsdf.inputs["Base Color"])
ft.links.new(nt_.outputs[0], nmap.inputs["Color"])
ft.links.new(nmap.outputs[0], bsdf.inputs["Normal"])
if EMIT is not None:
    # the bore's glowing rings (fleet_ships.py "lining"): glTF emissive texture, no shader of our own
    emit_img = bpy.data.images.new(NAME + "_emit", TEX, TEX, alpha=False)
    pe = np.ones((TEX, TEX, 4))
    pe[..., :3] = np.clip(EMIT, 0, 1)
    emit_img.pixels[:] = pe[::-1].ravel()
    emit_img.filepath_raw = os.path.join(DIR, NAME + "_emit.png")
    emit_img.file_format = "PNG"
    emit_img.save()
    et = ft.nodes.new("ShaderNodeTexImage")
    et.image = emit_img
    ft.links.new(et.outputs[0], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0
bsdf.inputs["Roughness"].default_value = 0.85
bsdf.inputs["Metallic"].default_value = 0.1
lo.data.materials.append(fm)

# Turn to the game's frame: nose to Blender +Y (Godot -Z), up +Z.
if UPRIGHT and CFG.get("stand", False):
    rot = Matrix.Rotation(math.pi, 4, "Z")  # standing as drawn: the front view (-Y) -> forward (+Y), up stays up
elif UPRIGHT:
    rot = Matrix.Rotation(-math.pi / 2, 4, "X")  # nose +Z -> +Y, the sheet's front view (-Y) -> up
    if not CFG.get("front_up", True):
        rot = Matrix.Rotation(math.pi, 4, "Y") @ rot
else:
    rot = Matrix.Rotation(math.pi, 4, "Z")  # nose -Y -> +Y
lo.data.transform(rot)
lo.data.update()

# Inside-out check: a ray out of each face leaves the solid an even number of times
bm = bmesh.new()
bm.from_mesh(lo.data)
bm.normal_update()
tree = BVHTree.FromBMesh(bm)
wrong = counted = 0
for f in bm.faces:
    if f.calc_area() > 1e-9:
        counted += 1
        at = f.calc_center_median() + f.normal * 1e-5
        hits = 0
        while hits < 40:
            hit = tree.ray_cast(at, f.normal)
            if hit[0] is None:
                break
            hits += 1
            at = hit[0] + f.normal * 1e-5
        if hits % 2:
            wrong += 1
open_edges = sum(1 for e in bm.edges if not e.is_manifold)
bm.free()
print("INSIDE_OUT %d of %d faces, non-manifold edges %d" % (wrong, counted, open_edges))

bpy.data.objects.remove(hi)
for im in (pos_img, nrm_img, seam_img, nrm_raw):
    bpy.data.images.remove(im)
bpy.data.materials.remove(mat)
bpy.ops.object.select_all(action="DESELECT")
lo.select_set(True)
bpy.context.view_layer.objects.active = lo
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format="GLB", use_selection=True, export_yup=True,
                          export_apply=True, export_image_format="JPEG", export_jpeg_quality=88)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(DIR, NAME + ".blend"))
d = np.array([v.co[:] for v in lo.data.vertices])
if ST:
    rb = np.hypot(d[:, 0], d[:, 2])
    print("BORE narrowest radius %.2f m (diameter %.2f), mid-length radius %.2f m" % (
        rb.min(), 2 * rb.min(), rb[np.abs(d[:, 1]) < 2].min()))
d = d.max(0) - d.min(0)
print("RESULT %s tris %d  width %.2f length %.2f height %.2f  glb bytes %d" % (
    NAME, len(lo.data.polygons), d[0], d[1], d[2], os.path.getsize(OUT_GLB)))
print("DONE")
