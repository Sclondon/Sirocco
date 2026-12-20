# Build the player's ship from the shape the local Hunyuan3D-2mv generator made of the user's design sheet
# (art/concept/ship_sheet_user.png, 2026-12-20).
#   blender -b --factory-startup --python tools/build_player_ship.py
# In:  art/ship/ship_gen_raw.glb (generator output, ~440k triangles, shape only)
#      art/ship/views/*.png       (the sheet's views cut out by tools/crop_ship_sheet.py)
# Out: art/ship/player_ship.blend (editable, low mesh only), art/ship/player_ship_{color,normal}.png,
#      assets/models/player_ship.glb (nose to -Z in Godot, LENGTH metres long, one material).
# Colour: each texel of the low mesh takes the sheet's views projected along the axes (top, bottom, sides, front,
# back), weighted by how squarely the surface faces each view. Detail: a normal map baked from the raw shape.
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art", "ship")
RAW = os.path.join(ART, "ship_gen_raw.glb")
OUT_GLB = os.path.join(ROOT, "assets", "models", "player_ship.glb")
LENGTH = 6.0        # metres, nose to tail (the old placeholder was about 5.7)
TRIS = 12000        # low mesh target
TEX = 1024
TAN = np.array([0.80, 0.66, 0.47])  # sheet palette, used where no view sees the surface

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=RAW)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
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
hi.parent = None
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
# The generator's front faces Blender -Y; Godot forward (-Z) is Blender +Y: turn half round.
me = hi.data
co = np.zeros(len(me.vertices) * 3)
me.vertices.foreach_get("co", co)
co = co.reshape(-1, 3)
co[:, 0] *= -1
co[:, 1] *= -1
lo_b, hi_b = co.min(0), co.max(0)
co -= (lo_b + hi_b) / 2
co *= LENGTH / (hi_b[1] - lo_b[1])
me.vertices.foreach_set("co", co.ravel())
me.update()
hi.name = "ShipRaw"
print("RAW tris", sum(len(p.vertices) - 2 for p in me.polygons))

# Low mesh
lo = hi.copy()
lo.data = hi.data.copy()
lo.name = "PlayerShip"
lo.data.name = "PlayerShip"
bpy.context.scene.collection.objects.link(lo)
n_tris = sum(len(p.vertices) - 2 for p in lo.data.polygons)
dec = lo.modifiers.new("dec", "DECIMATE")
dec.ratio = TRIS / n_tris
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
for p in lo.data.polygons:
    p.use_smooth = True
print("LOW tris", len(lo.data.polygons))

# UVs
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
bpy.ops.object.mode_set(mode="OBJECT")

# Bake setup
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 1
sc.cycles.device = "CPU"
bk = sc.render.bake
bk.margin = 8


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
nt.links.new(emit.outputs[0], out.inputs[0])
tex = nt.nodes.new("ShaderNodeTexImage")
nt.nodes.active = tex
lo.data.materials.clear()
lo.data.materials.append(mat)
bb_lo = np.array([min(v.co[i] for v in lo.data.vertices) for i in range(3)])
bb_hi = np.array([max(v.co[i] for v in lo.data.vertices) for i in range(3)])
bb_size = bb_hi - bb_lo


def bake_emit(img, src_socket, encode):
    """Bake a vector socket, mapped to 0..1, into img; return (TEX, TEX, 3) array, rows top-down."""
    for l in list(nt.links):
        if l.to_node == emit or l.to_node == vm:
            nt.links.remove(l)
    if encode == "pos":
        # (p - lo) / size
        vm.operation = "MULTIPLY_ADD"
        vm.inputs[1].default_value = tuple(1.0 / bb_size)
        vm.inputs[2].default_value = tuple(-bb_lo / bb_size)
    else:
        vm.operation = "MULTIPLY_ADD"
        vm.inputs[1].default_value = (0.5, 0.5, 0.5)
        vm.inputs[2].default_value = (0.5, 0.5, 0.5)
    nt.links.new(src_socket, vm.inputs[0])
    nt.links.new(vm.outputs[0], emit.inputs[0])
    tex.image = img
    bpy.ops.object.select_all(action="DESELECT")
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    bpy.ops.object.bake(type="EMIT", margin=8)
    a = np.array(img.pixels[:]).reshape(TEX, TEX, 4)[::-1, :, :3]
    return a


pos_img = new_img("pos", True, True)
nrm_img = new_img("nrm", True, True)
P = bake_emit(pos_img, tco.outputs["Object"], "pos") * bb_size + bb_lo
N = bake_emit(nrm_img, geo.outputs["Normal"], "nrm") * 2 - 1
N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-6)


def load_view(name):
    im = bpy.data.images.load(os.path.join(ART, "views", name + ".png"))
    w, h = im.size
    a = np.array(im.pixels[:]).reshape(h, w, 4)[::-1]
    ys, xs = np.where(a[..., 3] > 0.5)
    return a, (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)


# view: (image, axis for image-right as (index, sign), axis for image-down, look direction toward the camera)
# Blender frame here: +X starboard, +Y nose, +Z up.
VIEWS = {
    "top":    ((0, 1), (1, -1), (0, 0, 1)),
    "bottom": ((0, -1), (1, -1), (0, 0, -1)),
    "left":   ((1, -1), (2, -1), (-1, 0, 0)),   # nose to the left of the picture: the port side
    "right":  ((1, 1), (2, -1), (1, 0, 0)),
    "front":  ((0, -1), (2, -1), (0, 1, 0)),
    "back":   ((0, 1), (2, -1), (0, -1, 0)),
}


def sample(img_box, ur, vd):
    a, (x0, y0, x1, y1) = img_box
    # mesh coordinate -> 0..1 across the silhouette's box
    def frac(axis_sign):
        i, s = axis_sign
        t = (P[..., i] - bb_lo[i]) / bb_size[i]
        return t if s > 0 else 1 - t
    u = x0 + frac(ur) * (x1 - x0 - 1)
    v = y0 + frac(vd) * (y1 - y0 - 1)
    xi = np.clip(np.round(u).astype(int), 0, a.shape[1] - 1)
    yi = np.clip(np.round(v).astype(int), 0, a.shape[0] - 1)
    return a[yi, xi]


# Which way up is the sheet's top view? Pick the turn whose silhouette fits the mesh's best.
def fit_np(view, flip):
    a, (x0, y0, x1, y1) = load_view(view)
    m = a[y0:y1, x0:x1, 3] > 0.5
    if flip:
        m = m[::-1, ::-1]
    h, w = m.shape
    v = np.array([vv.co[:] for vv in lo.data.vertices])
    s = np.zeros((h, w), bool)
    # fill silhouette by rasterising triangles' centres densely (low mesh is fine at this scale)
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
    # sheet top/bottom views have the nose at the bottom of the picture: flip their axes
    for k in ("top", "bottom"):
        (ri, rs), (di, ds), d = VIEWS[k]
        VIEWS[k] = ((ri, -rs), (di, -ds), d)

col = np.zeros(P.shape)
wsum = np.zeros(P.shape[:2])
for name, (ur, vd, d) in VIEWS.items():
    s = sample(load_view(name), ur, vd)
    facing = np.clip((N * np.array(d)).sum(axis=2), 0, 1)
    w = facing ** 3 * s[..., 3]
    if name in ("front", "back"):
        w *= 0.6  # those views are drawn from a little above, so they fit less well
    col += s[..., :3] * w[..., None]
    wsum += w
col = np.where(wsum[..., None] > 1e-4, col / np.maximum(wsum, 1e-4)[..., None], TAN)
color_img = bpy.data.images.new("player_ship_color", TEX, TEX, alpha=False)
px = np.ones((TEX, TEX, 4))
px[..., :3] = np.clip(col, 0, 1)
color_img.pixels[:] = px[::-1].ravel()
color_img.filepath_raw = os.path.join(ART, "player_ship_color.png")
color_img.file_format = "PNG"
color_img.save()

# Normal map from the raw shape
nrm_out = new_img("player_ship_normal", False, True)
tex.image = nrm_out
bpy.ops.object.select_all(action="DESELECT")
hi.select_set(True)
lo.select_set(True)
bpy.context.view_layer.objects.active = lo
bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=0.04, max_ray_distance=0.12,
                    normal_space="TANGENT", margin=8)
nrm_out.filepath_raw = os.path.join(ART, "player_ship_normal.png")
nrm_out.file_format = "PNG"
nrm_out.save()

# Final material: one plain material, colour and detail in textures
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
bm.free()
print("INSIDE_OUT %d of %d faces" % (wrong, counted))

# Save: drop the raw shape, keep the low mesh
bpy.data.objects.remove(hi)
for im in (pos_img, nrm_img):
    bpy.data.images.remove(im)
bpy.data.materials.remove(mat)
bpy.ops.object.select_all(action="DESELECT")
lo.select_set(True)
bpy.context.view_layer.objects.active = lo
os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format="GLB", use_selection=True, export_yup=True,
                          export_apply=True, export_image_format="AUTO")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "player_ship.blend"))
print("BOUNDS", bb_lo, bb_hi)
print("DONE")
