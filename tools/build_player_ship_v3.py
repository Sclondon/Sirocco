# Player ship v3: v1's method (the generator's own shape, the user's sheet projected on as the colour) on the slim
# shared-scale generator run (seed 7, beam/length about 0.41 like the sheet), made to read harder-edged.
#   blender -b --factory-startup --python tools/build_player_ship_v3.py [-- out.glb]
# In:  art/ship/v3/ship_gen_raw_s7.glb (Hunyuan3D-2mv, recenter false, views from tools/prep_ship_views.py;
#      gitignored, a copy is in C:\Users\stewa\ai3d\outputs_mv\20261220_123642_s7.glb)
#      art/ship/views/*.png (the sheet's six views, cut by tools/crop_ship_sheet.py)
# Out: art/ship/v3/player_ship_v3.blend, art/ship/v3/player_ship_v3_{color,normal}.png,
#      art/ship/v3/player_ship_v3.glb (nose -Z in Godot, LENGTH m, one material, JPEG textures).
# Harder edges without losing detail:
#   - a mild bilateral normal filter on the raw shape (sharpen() below) flattens panels and tightens creases;
#   - collapse-decimate to TRIS, then shade smooth by angle (SHARP_DEG): real panel steps become split normals,
#     gentle curvature stays smooth;
#   - the normal map baked from the raw shape is high-passed (raw minus a blurred copy) so it keeps the small
#     detail (panel steps, vents) but does not put back the generator's rounded fillets on the sharp edges;
#   - dark seams baked into the colour on every crease (Cycles Bevel normal against the true normal).
# Colour: each texel takes the sheet's views projected along the axes, weighted by facing^3 and by whether the view
# can actually see it (a ray toward the viewer); hidden texels fall back to the sheet's dark brown.
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art", "ship")
V3 = os.path.join(ART, "v3")
RAW = os.path.join(V3, "ship_gen_raw_s7.glb")
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_GLB = argv[0] if argv else os.path.join(V3, "player_ship_v3.glb")
LENGTH = 6.0
TRIS = 14000
SHARP_DEG = 30.0    # edges sharper than this get split normals
TEX = 1024
NRM_HIGHPASS = 6.0   # blur radius (texels) removed from the baked normal map; 0 = keep it all
SEAM = 0.55          # how dark the baked crease seams go (0 = none)
TAN = np.array([0.80, 0.66, 0.47])
DARK = np.array([0.30, 0.23, 0.17])  # hidden recesses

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
co[:, 0] *= -1  # generator front faces Blender -Y; nose to +Y (Godot -Z)
co[:, 1] *= -1
lo_b, hi_b = co.min(0), co.max(0)
co -= (lo_b + hi_b) / 2
co *= LENGTH / (hi_b[1] - lo_b[1])
# Nose check: the nose end is the smaller cross-section (the sheet's tail is the tall engine block).
L = LENGTH / 2
nose_n = (co[:, 1] > L * 0.85).sum()
tail_n = (co[:, 1] < -L * 0.85).sum()
area = lambda m: np.ptp(co[m, 0]) * np.ptp(co[m, 2]) if m.sum() > 3 else 0
if area(co[:, 1] > L * 0.85) > area(co[:, 1] < -L * 0.85):
    co[:, 0] *= -1
    co[:, 1] *= -1
    print("NOSE flipped")

# Light crease sharpening of the raw shape: bilateral normal filtering (Zheng et al. 2011) over edge-adjacent
# faces, then the vertices moved to fit the filtered normals (Sun et al. 2007). Mild settings only: 60+ passes or
# a tighter range smear the panel detail into lumps (tried 2026-12-20).
def sharpen(V, F, normal_iters=20, sigma_r=0.35, vert_iters=20):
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
d = co.max(0) - co.min(0)
print("RAW tris %d  beam/len %.3f  h/len %.3f" % (sum(len(p.vertices) - 2 for p in me.polygons), d[0] / d[1], d[2] / d[1]))

# Low mesh
lo = hi.copy()
lo.data = hi.data.copy()
lo.name = "PlayerShip"
lo.data.name = "PlayerShip"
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
n_sharp = sum(1 for e in lo.data.edges if e.use_edge_sharp)
print("LOW tris", len(lo.data.polygons), "sharp edges", n_sharp)

# UVs: islands split on the sharp edges first, so no seam crosses a flat run without need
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
bev.inputs["Radius"].default_value = 0.025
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
# Crease seams: Bevel normal vs true normal, 1 on flat runs, lower across a crease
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

# Which texels the bake filled (margins included, they are harmless)
valid = np.linalg.norm(N, axis=2) > 0.5


def load_view(name):
    im = bpy.data.images.load(os.path.join(ART, "views", name + ".png"))
    w, h = im.size
    a = np.array(im.pixels[:]).reshape(h, w, 4)[::-1]
    ys, xs = np.where(a[..., 3] > 0.5)
    return a, (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)


VIEWS = {  # image-right axis, image-down axis, direction toward the viewer (Blender: +X starboard, +Y nose, +Z up)
    "top":    ((0, 1), (1, -1), (0, 0, 1)),
    "bottom": ((0, -1), (1, -1), (0, 0, -1)),
    "left":   ((1, -1), (2, -1), (-1, 0, 0)),
    "right":  ((1, 1), (2, -1), (1, 0, 0)),
    "front":  ((0, -1), (2, -1), (0, 1, 0)),
    "back":   ((0, 1), (2, -1), (0, -1, 0)),
}


def sample(img_box, ur, vd):
    a, (x0, y0, x1, y1) = img_box

    def frac(axis_sign):
        i, s = axis_sign
        t = (P[..., i] - bb_lo[i]) / bb_size[i]
        return t if s > 0 else 1 - t
    u = x0 + frac(ur) * (x1 - x0 - 1)
    v = y0 + frac(vd) * (y1 - y0 - 1)
    xi = np.clip(np.round(u).astype(int), 0, a.shape[1] - 1)
    yi = np.clip(np.round(v).astype(int), 0, a.shape[0] - 1)
    return a[yi, xi]


def fit_np(view, flip):
    a, (x0, y0, x1, y1) = load_view(view)
    m = a[y0:y1, x0:x1, 3] > 0.5
    if flip:
        m = m[::-1, ::-1]
    h, w = m.shape
    s = np.zeros((h, w), bool)
    tri = np.array([[lo.data.vertices[i].co[:] for i in p.vertices] for p in lo.data.polygons])
    for b in np.linspace(0, 1, 6):
        for c in np.linspace(0, 1 - b, 6):
            pt = tri[:, 0] * (1 - b - c) + tri[:, 1] * b + tri[:, 2] * c
            gx = ((pt[:, 0] - bb_lo[0]) / bb_size[0] * (w - 1)).astype(int).clip(0, w - 1)
            gy = ((1 - (pt[:, 1] - bb_lo[1]) / bb_size[1]) * (h - 1)).astype(int).clip(0, h - 1)
            s[gy, gx] = True
    return (s & m).sum() / max((s | m).sum(), 1)


keep = fit_np("top", False), fit_np("top", True)
print("TOP fit nose-up %.3f nose-down %.3f" % keep)
if keep[1] > keep[0]:
    for k in ("top", "bottom"):
        (ri, rs), (di, ds), dd = VIEWS[k]
        VIEWS[k] = ((ri, -rs), (di, -ds), dd)

# Visibility: can each view see the texel? (ray from the surface toward the viewer)
bm = bmesh.new()
bm.from_mesh(lo.data)
tree = BVHTree.FromBMesh(bm)
bm.free()
iy, ix = np.where(valid)
pts = P[iy, ix] + N[iy, ix] * 0.004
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
    if name in ("front", "back"):
        w *= 0.6
    col += s[..., :3] * w[..., None]
    wsum += w
    print("VIEW", name, "seen texels", int(vis.sum()))
col = np.where(wsum[..., None] > 1e-3, col / np.maximum(wsum, 1e-3)[..., None], DARK)
seam = np.clip((SEAMV - 0.75) / 0.2, 0, 1)  # 1 flat, 0 deep in a crease
col *= (1 - SEAM) + SEAM * seam[..., None]
color_img = bpy.data.images.new("player_ship_v3_color", TEX, TEX, alpha=False)
px = np.ones((TEX, TEX, 4))
px[..., :3] = np.clip(col, 0, 1)
color_img.pixels[:] = px[::-1].ravel()
color_img.filepath_raw = os.path.join(V3, "player_ship_v3_color.png")
color_img.file_format = "PNG"
color_img.save()

# Normal map from the raw shape, high-passed
nrm_raw = new_img("nrm_raw", True, True)
tex.image = nrm_raw
bpy.ops.object.select_all(action="DESELECT")
hi.select_set(True)
lo.select_set(True)
bpy.context.view_layer.objects.active = lo
bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=0.04, max_ray_distance=0.12,
                    normal_space="TANGENT", margin=8)
NM = np.array(nrm_raw.pixels[:]).reshape(TEX, TEX, 4)[..., :3] * 2 - 1
if NRM_HIGHPASS > 0:
    # subtract the broad tilt (box blur of the xy part) inside the baked area; keeps small steps and vents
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
nrm_out = new_img("player_ship_v3_normal", False, True)
q = np.ones((TEX, TEX, 4))
q[..., :3] = np.clip(NM * 0.5 + 0.5, 0, 1)
nrm_out.pixels[:] = q.ravel()
nrm_out.filepath_raw = os.path.join(V3, "player_ship_v3_normal.png")
nrm_out.file_format = "PNG"
nrm_out.save()

lo.data.materials.clear()
fm = bpy.data.materials.new("PlayerShip")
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
bsdf.inputs["Roughness"].default_value = 0.85
bsdf.inputs["Metallic"].default_value = 0.1
lo.data.materials.append(fm)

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
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(V3, "player_ship_v3.blend"))
print("GLB bytes", os.path.getsize(OUT_GLB))
print("DONE")
