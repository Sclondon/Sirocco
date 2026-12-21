# One carrier fighter from its single three-quarter concept view: the generator's shape, the drawing projected back
# on as the colour (and mirrored onto the side the drawing can't see; fighters are left-right symmetric).
#   blender -b --factory-startup --python tools/build_fighter.py -- <name>        (names in tools/fighters.py)
# In:  art/ship/fighters/<name>/<name>_gen_raw.glb (local Hunyuan3D 2.1, tools/gen_fighters.sh; gitignored),
#      art/ship/fighters/<name>/<name>_view.png (tools/cut_fighters.py)
# Out: art/ship/fighters/<name>/<name>.blend, <name>_{color,normal}.png,
#      assets/models/fighters/<name>.glb (nose -Z in Godot, largest dimension = size m, one material, JPEG textures).
# The fleet pipeline (build_ship_from_sheet.py) has five drawn views at known angles; here there is one, at an
# unknown angle, so the view is FOUND: the shape's silhouette is matched to the drawing's over a grid of view
# directions (orthographic, best overlap), then each texel takes the drawing's colour if that view sees it, else
# its mirror twin's, else a darkened hull colour (undersides).
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
from fighters import FIGHTERS
from house_ships import HOUSE_SHIPS

ROOT = os.path.dirname(TOOLS)
ARGS = sys.argv[sys.argv.index("--") + 1:]
NAME = ARGS[0]
SET = ARGS[1] if len(ARGS) > 1 else "fighters"  # "houses": the great houses' ships (tools/house_ships.py)
CFG = (HOUSE_SHIPS if SET == "houses" else FIGHTERS)[NAME]
DIR = os.path.join(ROOT, "art", "ship", SET, NAME)
RAW = os.path.join(DIR, NAME + "_gen_raw.glb")
OUT_GLB = os.path.join(ROOT, "assets", "models", SET, NAME + ".glb")
os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
SIZE, TRIS, TEX = CFG["size"], CFG["tris"], CFG.get("tex", 1024)
SHARP_DEG = 30.0
NRM_HIGHPASS = 6.0
SEAM = 0.5
K = SIZE / 6.0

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
# to the game frame first (nose +Y, up +Z, symmetric about X = 0), centred, largest dimension = SIZE
tx, ty, tz = (math.radians(v) for v in CFG["turn"])
hi.data.transform(Matrix.Rotation(tz, 4, "Z") @ Matrix.Rotation(ty, 4, "Y") @ Matrix.Rotation(tx, 4, "X"))
me = hi.data
co = np.zeros(len(me.vertices) * 3)
me.vertices.foreach_get("co", co)
co = co.reshape(-1, 3)
lo_b, hi_b = co.min(0), co.max(0)
co -= (lo_b + hi_b) / 2
co *= SIZE / (hi_b - lo_b).max()
if CFG.get("lay_flat"):
    # a curved shape (Ossuren's crescent) laid in the plane, horns first: the flattest axis up, the horn-to-horn axis
    # across, and the open side of the curve forward (the bulk of a crescent sits toward its belly, behind)
    w, v = np.linalg.eigh(np.cov(co.T))
    Z, X = v[:, 0], v[:, 2]
    Y = np.cross(Z, X)
    co = co @ np.stack([X, Y, Z], 1)
    mid = (co.min(0) + co.max(0)) / 2
    if co[:, 1].mean() > mid[1]:
        co[:, 1] *= -1
        co[:, 0] *= -1
    lo_b, hi_b = co.min(0), co.max(0)
    co -= (lo_b + hi_b) / 2
    co *= SIZE / (hi_b - lo_b).max()


def sharpen(V, F, normal_iters=20, sigma_r=0.35, vert_iters=20):
    # bilateral normal filtering (Zheng et al. 2011) then vertex fit (Sun et al. 2007), as in build_ship_from_sheet.py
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
if not CFG.get("scripted"):  # (scripted shapes, tools/build_house_scripted.py, are already clean)
    co = sharpen(co, FF.reshape(-1, 3))
me.vertices.foreach_set("co", co.ravel())
me.update()
if CFG.get("mirror"):
    # a symmetric ship whose far side the painting hides (Aurelline's far wing): the drawn half ("+x" or "-x") kept
    # and mirrored across the body's middle (the median x of the top tenth: the spine), seam welded
    top = co[co[:, 2] > np.percentile(co[:, 2], 90)]
    mx = float(np.median(top[:, 0]))
    sgn = 1.0 if CFG["mirror"] == "+x" else -1.0
    bm = bmesh.new()
    bm.from_mesh(me)
    for v in bm.verts:
        v.co.x -= mx
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, 0), plane_no=(-sgn, 0, 0), clear_outer=True)
    bmesh.ops.mirror(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], axis="X", merge_dist=2e-3)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    co = np.zeros(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    co -= (co.min(0) + co.max(0)) / 2
    co *= SIZE / (co.max(0) - co.min(0)).max()
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    print("MIRRORED about x = %.3f, kept %s" % (mx, CFG["mirror"]))
hi.name = "ShipRaw"
d = co.max(0) - co.min(0)
print("RAW tris %d  extent x %.2f y %.2f z %.2f" % (len(me.polygons), *d))

# ---- the drawing and the view that matches it ----
vim = bpy.data.images.load(os.path.join(DIR, NAME + "_view.png"))
VW, VH = vim.size
VIEW = np.array(vim.pixels[:]).reshape(VH, VW, 4)[::-1].copy()  # row 0 = top
A = VIEW[..., 3] > 0.5
ys_, xs_ = np.where(A)
BOX = (xs_.min(), ys_.min(), xs_.max() + 1, ys_.max() + 1)
G = 192
gy, gx = np.mgrid[0:G, 0:G]


def basis(az, el):
    # direction from the ship toward the viewer; az 0 = from the nose (+Y), 90 = from the right (+X)
    a, e = math.radians(az), math.radians(el)
    dvec = np.array([math.cos(e) * math.sin(a), math.cos(e) * math.cos(a), math.sin(e)])
    fwd = -dvec
    right = np.cross(fwd, [0, 0, 1.0])
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    return dvec, right, up


def to_image(pts, right, up, ext):
    u, v = pts @ right, pts @ up
    umin, umax, vmin, vmax = ext
    x0, y0, x1, y1 = BOX
    return x0 + (u - umin) / (umax - umin) * (x1 - x0), y0 + (vmax - v) / (vmax - vmin) * (y1 - y0)


sub = co[np.random.default_rng(1).choice(len(co), min(len(co), 80000), replace=False)]
if CFG.get("scripted"):
    # a scripted shape has few, large faces: splat points spread over its surface, not its corners
    _F = FF.reshape(-1, 3)
    _A = np.linalg.norm(np.cross(co[_F[:, 1]] - co[_F[:, 0]], co[_F[:, 2]] - co[_F[:, 0]]), axis=1)
    _rng = np.random.default_rng(1)
    _t = _rng.choice(len(_F), 80000, p=_A / _A.sum())
    _u, _v = _rng.random(80000), _rng.random(80000)
    _flip = _u + _v > 1
    _u[_flip], _v[_flip] = 1 - _u[_flip], 1 - _v[_flip]
    sub = co[_F[_t, 0]] + (co[_F[_t, 1]] - co[_F[_t, 0]]) * _u[:, None] + (co[_F[_t, 2]] - co[_F[_t, 0]]) * _v[:, None]
A_small = np.zeros((G, G), bool)
A_small[(ys_ * G // VH), (xs_ * G // VW)] = True


def score(az, el):
    dvec, right, up = basis(az, el)
    u, v = co @ right, co @ up
    ext = (u.min(), u.max(), v.min(), v.max())
    x, y = to_image(sub, right, up, ext)
    m = np.zeros((G, G), bool)
    m[np.clip((y * G / VH).astype(int), 0, G - 1), np.clip((x * G / VW).astype(int), 0, G - 1)] = True
    m = m | np.roll(m, 1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 0) | np.roll(m, -1, 1)
    return (m & A_small).sum() / max((m | A_small).sum(), 1), ext


best = (-1, 0, 0)
for az in range(0, 360, 6):
    for el in range(0, 76, 6):
        s, _ = score(az, el)
        if s > best[0]:
            best = (s, az, el)
for step in (2, 1, 0.5):
    s0, a0, e0 = best
    for az in np.arange(a0 - 3 * step, a0 + 3.01 * step, step):
        for el in np.arange(max(0, e0 - 3 * step), e0 + 3.01 * step, step):
            s, _ = score(az, el)
            if s > best[0]:
                best = (s, az, el)
IOU, AZ, EL = best
DV, RIGHT, UP = basis(AZ, EL)
_, EXT = score(AZ, EL)
print("VIEW found: azimuth %.1f elevation %.1f, silhouette overlap %.3f" % (AZ, EL, IOU))

# ---- game mesh ----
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


def fix_inside_out(bm):
    # Generator shapes are several overlapping shells; recalc can leave a few faces facing in where they show. A face
    # is flipped when rays out of its front leave the solid an odd number of times (most of four tilted rays) AND
    # open space lies only behind it (seen from the back). Faces buried inside another shell are left alone.
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    dirs = []
    for i in range(48):
        z = 1 - (i + 0.5) / 48 * 2
        r = math.sqrt(1 - z * z)
        dirs.append(Vector((r * math.cos(i * 2.39996), r * math.sin(i * 2.39996), z)))

    def odd(at, d):
        k = 0
        while k < 60:
            h = tree.ray_cast(at, d)
            if h[0] is None:
                return k % 2
            k += 1
            at = h[0] + d * 1e-4
        return k % 2
    flip = []
    for f in bm.faces:
        c, n = f.calc_center_median(), f.normal
        if sum(odd(c + n * 1e-4, (n + Vector(t)).normalized())
               for t in ((0, 0, 0), (0.13, 0.07, 0), (-0.05, 0.11, 0.09), (0.2, -0.1, 0.05))) < 3:
            continue
        front = any(d.dot(n) > 0.05 and tree.ray_cast(c + n * 1e-4, d)[0] is None for d in dirs)
        back = any(d.dot(n) < -0.05 and tree.ray_cast(c - n * 1e-4, d)[0] is None for d in dirs)
        if back and not front:
            flip.append(f)
    bmesh.ops.reverse_faces(bm, faces=flip)
    return len(flip)


print("FLIPPED %d inside-out faces, then %d" % (fix_inside_out(bm), fix_inside_out(bm)))
bm.to_mesh(lo.data)
bm.free()
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(SHARP_DEG), keep_sharp_edges=False)
print("LOW tris", len(lo.data.polygons))
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.004)
bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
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
valid = np.linalg.norm(N, axis=2) < 1.5  # unbaked texels read (-1,-1,-1), length 1.73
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

# ---- colour: the drawing from its view, then from the mirror twin ----
bm = bmesh.new()
bm.from_mesh(lo.data)
tree = BVHTree.FromBMesh(bm)
bm.free()
iy, ix = np.where(valid)
HULL = np.median(VIEW[A][:, :3], axis=0)
DARK = HULL * 0.5
dv = Vector(DV)
# House ships (painted scenes, bigger unseen sides) take three extras; fighters keep the defaults, so rebuild the same:
#   min_facing: texels the drawing sees more edge-on than this are left to the fills (grazing smears came out patchy)
#   rot: n-fold symmetry about the up axis (a tower, a crown of petals): unseen texels take a turned twin's colour
#   fill "near": still-unseen texels take the colour of the nearest seen texel, a little darker facing down
#   glow: [(hue lo, hue hi, min saturation, min value)]: those colours of the drawing also glow (an emission map)
MIN_FACING = CFG.get("min_facing", 0.03)


def look(Pts, Nrm):
    # colour and weight of texels Pts (n,3) with normals Nrm as the drawing sees them
    facing = np.clip(Nrm @ DV, 0, 1)
    x, y = to_image(Pts, RIGHT, UP, EXT)
    xi = np.clip(np.round(x).astype(int), 0, VW - 1)
    yi = np.clip(np.round(y).astype(int), 0, VH - 1)
    s = VIEW[yi, xi]
    w = np.zeros(len(Pts))
    for k in np.where((facing > MIN_FACING) & (s[:, 3] > 0.5))[0]:
        if tree.ray_cast(Vector(Pts[k] + Nrm[k] * 0.004 * K), dv)[0] is None:
            w[k] = facing[k] ** 1.5
    return s[:, :3], w


Pv, Nv = P[iy, ix], N[iy, ix]
c1, w1 = look(Pv, Nv)
mir = np.array([-1.0, 1, 1])
c2, w2 = look(Pv * mir, Nv * mir)
ws = w1 + w2
acc = c1 * w1[:, None] + c2 * w2[:, None]
ROT = CFG.get("rot", 0)
for k in range(1, ROT):
    a = 2 * math.pi * k / ROT
    Rz = np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1.0]])
    for M in (Rz, Rz * mir):
        todo = np.where(ws <= 1e-4)[0]
        if len(todo):
            cc, ww = look(Pv[todo] @ M.T, Nv[todo] @ M.T)
            acc[todo] += cc * ww[:, None]
            ws[todo] += ww
cols = np.where(ws[:, None] > 1e-4, acc / np.maximum(ws, 1e-4)[:, None], DARK)
if CFG.get("fill") == "near" and (ws > 1e-4).any():
    from mathutils.kdtree import KDTree
    seen = np.where(ws > 1e-4)[0]
    pick = seen[::max(1, len(seen) // 60000)]
    kd = KDTree(len(pick))
    for j, q in enumerate(Pv[pick]):
        kd.insert(q, j)
    kd.balance()
    for q in np.where(ws <= 1e-4)[0]:
        cols[q] = cols[pick[kd.find(Pv[q])[1]]] * (1 - 0.35 * max(0.0, -Nv[q][2]))
print("COLOUR texels %d: seen %d, from the mirror only %d, unseen %d" % (
    len(ws), int((w1 > 0).sum()), int(((w1 == 0) & (w2 > 0)).sum()), int((ws == 0).sum())))
col = np.zeros(P.shape)
col[:] = DARK
col[iy, ix] = cols

DOME = CFG.get("dome")
if DOME:
    # a pilotless drone: the hump where a canopy would be is a dark sensor dome with a glowing eye on its front
    fx, fy, cr = DOME
    half = bb_size / 2
    mid = (bb_lo + bb_hi) / 2
    r = cr * bb_size[1]
    cx, cy = mid[0] + fx * half[0], mid[1] + fy * half[1]
    near = valid & (np.hypot(P[..., 0] - cx, P[..., 1] - cy) < r * 0.4)
    cen = np.array([cx, cy, P[..., 2][near].max()])
    dd = np.linalg.norm(P - cen, axis=2) / r
    dome = np.clip((1.0 - dd) / 0.15, 0, 1) * np.clip((N[..., 2] + 0.2) / 0.3, 0, 1) * valid
    rel = (P - cen) / r
    eye = np.clip((0.3 - np.hypot(rel[..., 0], rel[..., 1] - 0.6)) / 0.1, 0, 1) * dome
    ring = np.clip(1 - np.abs(dd - 0.82) / 0.05, 0, 1) * dome
    shade = 0.06 + 0.1 * np.clip(N[..., 2], 0, 1) + 0.12 * np.clip(rel[..., 0] * -0.5 + rel[..., 1] * 0.5, 0, 1) ** 3
    col = col * (1 - dome[..., None]) + np.stack([shade, shade * 1.02, shade * 1.15], -1) * dome[..., None]
    col = col * (1 - ring[..., None]) + np.array([0.35, 0.33, 0.3]) * ring[..., None]
    col = col * (1 - eye[..., None]) + np.array([1.0, 0.55, 0.15]) * eye[..., None]
    print("DOME texels %d, eye texels %d" % (int((dome > 0.5).sum()), int((eye > 0.5).sum())))

CORE = CFG.get("core")
if CORE:
    # a scripted core the painting can't be lined up on (Astrel's sphere, behind rings that cross differently): the
    # drawing's own colour for it (the median of its pixels in the hue range), shaded by the projected light and dark
    vc = VIEW[A][:, :3]
    vmx, vmn = vc.max(1), vc.min(1)
    vdl = np.maximum(vmx - vmn, 1e-6)
    vh = np.where(vmx == vc[:, 0], ((vc[:, 1] - vc[:, 2]) / vdl) % 6,
                  np.where(vmx == vc[:, 1], (vc[:, 2] - vc[:, 0]) / vdl + 2, (vc[:, 0] - vc[:, 1]) / vdl + 4)) / 6
    pick = (vh >= CORE["hue"][0]) & (vh <= CORE["hue"][1]) & ((vmx - vmn) / np.maximum(vmx, 1e-6) > 0.25)
    lit = vc[pick][vc[pick].mean(1) >= np.median(vc[pick].mean(1))]  # (the lit half: the shading comes from the model)
    cc = np.median(lit, axis=0)
    inner = valid & (np.linalg.norm(P - (bb_lo + bb_hi) / 2, axis=2) < CORE["radius"])
    lum = col.mean(2)
    shade = np.clip(lum / max(float(lum[inner].mean()), 1e-3), 0.6, 1.4)
    col[inner] = cc * shade[inner][:, None]
    print("CORE colour %s on %d texels" % (np.round(cc, 2), int(inner.sum())))
EMIT = None
if CFG.get("glow"):
    mx, mn = col.max(2), col.min(2)
    dl = np.maximum(mx - mn, 1e-6)
    r_, g_, b_ = col[..., 0], col[..., 1], col[..., 2]
    hue = np.where(mx == r_, ((g_ - b_) / dl) % 6, np.where(mx == g_, (b_ - r_) / dl + 2, (r_ - g_) / dl + 4)) / 6
    sat = (mx - mn) / np.maximum(mx, 1e-6)
    gm = np.zeros(mx.shape)
    for h0, h1, s0, v0 in CFG["glow"]:
        inh = ((hue >= h0) & (hue <= h1)) if h0 < h1 else ((hue >= h0) | (hue <= h1))
        gm = np.maximum(gm, inh * np.clip((sat - s0) / 0.1 + 0.5, 0, 1) * np.clip((mx - v0) / 0.1 + 0.5, 0, 1))
    gm *= valid
    EMIT = np.clip(col * gm[..., None] * 2.4, 0, 1)
    print("GLOW texels %d" % int((gm > 0.5).sum()))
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
    emit_img = bpy.data.images.new(NAME + "_emit", TEX, TEX, alpha=False)
    pe = np.ones((TEX, TEX, 4))
    pe[..., :3] = EMIT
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

# Inside-out check: a ray out of each face leaves the solid an even number of times; and winding vs shading normals
bm = bmesh.new()
bm.from_mesh(lo.data)
bm.normal_update()
tree = BVHTree.FromBMesh(bm)
wrong = counted = 0
for f in bm.faces:
    if f.calc_area() > 1e-9:
        counted += 1
        at = f.calc_center_median() + f.normal * 1e-4
        hits = 0
        while hits < 40:
            hit = tree.ray_cast(at, f.normal)
            if hit[0] is None:
                break
            hits += 1
            at = hit[0] + f.normal * 1e-4
        if hits % 2:
            wrong += 1
open_edges = sum(1 for e in bm.edges if not e.is_manifold)
bm.free()
lme = lo.data
against = sum(1 for p in lme.polygons
              if sum((lme.corner_normals[l].vector for l in p.loop_indices), p.normal * 0).dot(p.normal) < 0)
print("INSIDE_OUT %d of %d faces (ray parity), winding against shading normals %d, non-manifold edges %d" % (
    wrong, counted, against, open_edges))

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
d = d.max(0) - d.min(0)
print("RESULT %s tris %d  width %.2f length %.2f height %.2f  glb bytes %d" % (
    NAME, len(lo.data.polygons), d[0], d[1], d[2], os.path.getsize(OUT_GLB)))
print("DONE")
