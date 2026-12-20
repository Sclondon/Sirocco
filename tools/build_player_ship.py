# Build the player's ship (v2, hard-cut) for Sirocco.
#   blender -b --factory-startup --python tools/build_player_ship.py
# Design: the user's sheet (art/concept/ship_sheet_user.png, 2026-12-20): a long, low armoured hauler, faceted
# cockpit at the nose, two big hexagonal intakes at the back, scoops on the deck.
# Sizes: the hull's stations (width, deck and belly heights along the length) were measured off the local
# Hunyuan3D-2mv generator's shape of the sheet (art/ship/ship_gen_raw.glb, made at one shared scale with
# tools/prep_ship_views.py, seed 7; tools/measure_ship_profile.py prints them), which got the sheet's proportions right but
# came out soft and lumpy. So the ship is rebuilt here from flat plates: lofted octagon sections, hex-prism engine
# pods, deck scoops, a spine, a keel and a faceted canopy, unioned into one closed mesh. Flat shading, no bevels.
# Out: art/ship/player_ship.blend (editable), art/ship/player_ship_color.png,
#      assets/models/player_ship.glb (nose to -Z in Godot, 6 m long, one material, JPEG texture).
# Colour (in the texture, one plain material): each flat plate gets one shade from the sheet's palette, dark seams
# are baked along every hard edge (Cycles bevel-normal trick) plus panel lines, dark glass, dark slatted intakes.
import bpy, bmesh, math, os
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art", "ship")
OUT_GLB = os.path.join(ROOT, "assets", "models", "player_ship.glb")
TEX = 1024
# Blender frame: +Y nose (Godot -Z), +X starboard, +Z up. Metres.
KINDS = ["hull", "glass", "intake", "vent", "trim"]
HULL, GLASS, INTAKE, VENT, TRIM = range(5)

bpy.ops.wm.read_factory_settings(use_empty=True)
mats = []
for k in KINDS:
    m = bpy.data.materials.new(k)
    mats.append(m)


def new_obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def loft(bm, rings, cap_kinds=(HULL, HULL), kind=HULL):
    """rings: list of (y, [(x, z), ...]) all with the same point count, nose-most last or first. Returns
    (side faces per segment, first cap, last cap)."""
    vr = [[bm.verts.new((x, y, z)) for (x, z) in pts] for (y, pts) in rings]
    n = len(vr[0])
    segs = []
    for a, b in zip(vr, vr[1:]):
        fs = []
        for i in range(n):
            f = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            f.material_index = kind
            fs.append(f)
        segs.append(fs)
    c0 = bm.faces.new(vr[0][::-1])
    c0.material_index = cap_kinds[0]
    c1 = bm.faces.new(vr[-1])
    c1.material_index = cap_kinds[1]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    return segs, c0, c1


def octa(w, zt, zb, deck=0.5, belly=0.6, cx=0.0):
    lo_s = zb + 0.38 * (zt - zb)
    hi_s = zb + 0.66 * (zt - zb)
    return [(cx + deck * w, zt), (cx + w, hi_s), (cx + w, lo_s), (cx + belly * w, zb),
            (cx - belly * w, zb), (cx - w, lo_s), (cx - w, hi_s), (cx - deck * w, zt)]


def hexa(r, rz, cx, cz):
    return [(cx + r * math.cos(a), cz + rz * math.sin(a)) for a in np.radians([0, 60, 120, 180, 240, 300])]


def finish(bm):
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


parts = []

# Main hull: stations from the generator's profile (y, half-width, deck z, belly z)
HULL_ST = [(-2.92, 0.60, 0.30, -0.26), (-2.25, 0.80, 0.36, -0.34), (-0.85, 0.96, 0.36, -0.38),
           (0.45, 1.00, 0.36, -0.40), (1.55, 0.74, 0.31, -0.36), (2.45, 0.44, 0.23, -0.24),
           (3.00, 0.12, 0.04, -0.10)]
bm = bmesh.new()
loft(bm, [(y, octa(w, zt, zb)) for (y, w, zt, zb) in HULL_ST])
finish(bm)
parts.append(new_obj("Hull", bm))

# Mid flares: flat armour wedges on both sides (the sheet's top view widens a third of the way back)
for s in (1, -1):
    bm = bmesh.new()
    pts = [(y, [(s * x, z) for (x, z) in sec]) for (y, sec) in [
        (-1.10, [(0.80, 0.06), (0.86, 0.00), (0.80, -0.12)]),
        (0.35, [(0.80, 0.08), (1.20, -0.02), (0.80, -0.14)]),
        (1.45, [(0.62, 0.06), (0.68, 0.00), (0.62, -0.10)])]]
    loft(bm, pts)
    finish(bm)
    parts.append(new_obj("Flare", bm))

# Side strakes: a long armour band down each flank (the layered sides of the sheet's side views)
def hull_w(y):
    ys = [s[0] for s in HULL_ST]
    return float(np.interp(y, ys, [s[1] for s in HULL_ST]))


for s in (1, -1):
    bm = bmesh.new()
    rings = []
    for y, out_ in [(-2.25, 0.0), (-1.9, 0.07), (0.45, 0.08), (1.6, 0.06), (2.1, 0.0)]:
        w = hull_w(y)
        rings.append((y, [(s * (w - 0.06), 0.06), (s * (w + out_), 0.04), (s * (w + out_), -0.08),
                          (s * (w - 0.06), -0.10)]))
    loft(bm, rings)
    finish(bm)
    parts.append(new_obj("Strake", bm))

# Engine pods: hex prisms at the back, big hex intakes in their rear faces
for s in (1, -1):
    bm = bmesh.new()
    cx, cz = s * 0.78, 0.0
    segs, c_back, c_front = loft(bm, [(-3.02, hexa(0.34, 0.30, cx, cz)), (-1.20, hexa(0.34, 0.30, cx, cz)),
                                      (-0.55, hexa(0.20, 0.17, cx * 0.92, cz))])
    r = bmesh.ops.inset_region(bm, faces=[c_back], thickness=0.055, depth=0.0)
    r2 = bmesh.ops.inset_region(bm, faces=[c_back], thickness=0.0, depth=-0.14)
    c_back.material_index = INTAKE
    for f in r2["faces"]:
        f.material_index = TRIM
    finish(bm)
    parts.append(new_obj("Pod", bm))

# Deck scoops: two raised blocks aft with dark slatted vents in their sloped fronts
for s in (1, -1):
    bm = bmesh.new()
    cx = s * 0.42
    w = 0.17
    def sec(zt):
        return [(cx + w, zt), (cx + w + 0.04, 0.24), (cx - w - 0.04, 0.24), (cx - w, zt)]
    segs, c_back, c_front = loft(bm, [(-2.55, sec(0.44)), (-1.25, sec(0.53)), (-0.95, sec(0.53))])
    # dark vent set into the front face
    r = bmesh.ops.inset_region(bm, faces=[c_front], thickness=0.03, depth=-0.05)
    c_front.material_index = VENT
    finish(bm)
    parts.append(new_obj("Scoop", bm))

# Spine along the deck centre
bm = bmesh.new()
loft(bm, [(y, [(0.11, zt), (0.15, 0.30), (-0.15, 0.30), (-0.11, zt)]) for (y, zt) in
          [(-2.85, 0.40), (-1.0, 0.45), (1.05, 0.42), (1.45, 0.32)]])
finish(bm)
parts.append(new_obj("Spine", bm))

# Keel under the belly
bm = bmesh.new()
loft(bm, [(y, [(0.30, -0.30), (0.26, zb), (-0.26, zb), (-0.30, -0.30)]) for (y, zb) in
          [(-2.3, -0.40), (-1.8, -0.47), (0.9, -0.48), (1.5, -0.36)]])
finish(bm)
parts.append(new_obj("Keel", bm))

# Canopy: faceted, windows set into its front and side facets
bm = bmesh.new()
segs, c0, c1 = loft(bm, [(1.45, octa(0.40, 0.42, 0.05, deck=0.45, belly=0.9)),
                         (2.05, octa(0.36, 0.40, 0.08, deck=0.45, belly=0.9)),
                         (2.62, octa(0.14, 0.22, 0.10, deck=0.5, belly=0.9))])
win = [f for f in segs[1] if f.calc_center_median().z > 0.12] + \
      [f for f in segs[0] if abs(f.calc_center_median().x) > 0.3]
win = [f for f in win if f.calc_area() > 0.012]
res = bmesh.ops.inset_individual(bm, faces=win, thickness=0.018, depth=-0.008)
for f in win:
    f.material_index = GLASS
finish(bm)
parts.append(new_obj("Canopy", bm))

# Union into one closed mesh. Each part must be closed with its faces consistently wound (a part whose sections
# twist or whose insets fold makes the exact solver return NOTHING, silently): the PART line says so.
for o in parts:
    _b = bmesh.new()
    _b.from_mesh(o.data)
    print("PART", o.name, len(_b.faces), "open edges", sum(1 for e in _b.edges if len(e.link_faces) != 2),
          "volume %.3f" % _b.calc_volume(signed=True))
    _b.free()
ship = parts[0]
bpy.context.view_layer.objects.active = ship
for o in parts[1:]:
    b = ship.modifiers.new("u", "BOOLEAN")
    b.operation = "UNION"
    b.solver = "EXACT"
    b.object = o
    b.use_hole_tolerant = True
    b.use_self = False
    try:
        b.material_mode = "INDEX"
    except (AttributeError, TypeError):
        pass
    bpy.ops.object.modifier_apply(modifier=b.name)
    print("UNION", o.name, len(ship.data.polygons))
    assert len(ship.data.polygons) > 0, "boolean union with %s came out empty" % o.name
for o in parts[1:]:
    bpy.data.objects.remove(o)
ship.name = "PlayerShip"
me = ship.data
me.name = "PlayerShip"
bm = bmesh.new()
bm.from_mesh(me)
bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(0.5), verts=bm.verts, edges=bm.edges,
                         delimit={"MATERIAL"})
bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY", ngon_method="BEAUTY")
bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(me)
bm.free()
for p in me.polygons:
    p.use_smooth = False
print("TRIS", len(me.polygons))

# Plates: faces joined across edges flatter than 1 degree with the same kind
bm = bmesh.new()
bm.from_mesh(me)
bm.faces.ensure_lookup_table()
plate = -np.ones(len(bm.faces), int)
np_ = 0
for f in bm.faces:
    if plate[f.index] >= 0:
        continue
    plate[f.index] = np_
    stack = [f]
    while stack:
        g = stack.pop()
        for e in g.edges:
            if len(e.link_faces) != 2 or e.calc_face_angle(0) > math.radians(1.0):
                continue
            for h in e.link_faces:
                if plate[h.index] < 0 and h.material_index == g.material_index:
                    plate[h.index] = np_
                    stack.append(h)
    np_ += 1
plate_kind = np.zeros(np_, int)
plate_n = np.zeros((np_, 3))
for f in bm.faces:
    plate_kind[plate[f.index]] = f.material_index
    plate_n[plate[f.index]] = f.normal[:]
bm.free()
print("PLATES", np_)

# UVs
bpy.ops.object.select_all(action="DESELECT")
ship.select_set(True)
bpy.context.view_layer.objects.active = ship
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(30), island_margin=0.008)
bpy.ops.object.mode_set(mode="OBJECT")

# Bakes: position, plate id, edge mask
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
mat = bpy.data.materials.new("ShipBake")
mat.use_nodes = True
nt = mat.node_tree
for n in list(nt.nodes):
    nt.nodes.remove(n)
out = nt.nodes.new("ShaderNodeOutputMaterial")
emit = nt.nodes.new("ShaderNodeEmission")
geo = nt.nodes.new("ShaderNodeNewGeometry")
tco = nt.nodes.new("ShaderNodeTexCoord")
attr = nt.nodes.new("ShaderNodeAttribute")
attr.attribute_name = "plate_id"
bev = nt.nodes.new("ShaderNodeBevel")
bev.inputs["Radius"].default_value = 0.018
bev.samples = 16
dot = nt.nodes.new("ShaderNodeVectorMath")
dot.operation = "DOT_PRODUCT"
nt.links.new(emit.outputs[0], out.inputs[0])
nt.links.new(bev.outputs[0], dot.inputs[0])
nt.links.new(geo.outputs["Normal"], dot.inputs[1])
tex = nt.nodes.new("ShaderNodeTexImage")
nt.nodes.active = tex
me.materials.clear()
me.materials.append(mat)
for p in me.polygons:
    p.material_index = 0
pid = me.attributes.new("plate_id", "FLOAT", "FACE")
pid.data.foreach_set("value", (plate.astype(np.float64) / 65536.0).tolist())


def bake(socket, samples):
    img = bpy.data.images.new("tmp", TEX, TEX, alpha=True, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    for l in list(nt.links):
        if l.to_node == emit:
            nt.links.remove(l)
    nt.links.new(socket, emit.inputs[0])
    tex.image = img
    sc.cycles.samples = samples
    bpy.ops.object.bake(type="EMIT", margin=4)
    a = np.array(img.pixels[:]).reshape(TEX, TEX, 4)[::-1]
    bpy.data.images.remove(img)
    return a


P = bake(tco.outputs["Object"], 1)[..., :3]
A = bake(attr.outputs["Fac"], 1)
cover = A[..., 3] > 0.5
ID = np.clip(np.round(A[..., 0] * 65536.0).astype(int), 0, np_ - 1)
EDGE = bake(dot.outputs["Value"], 24)[..., 0]

# Colour
PAL = {"tan": [0.82, 0.67, 0.46], "tan2": [0.76, 0.60, 0.40], "tan3": [0.70, 0.55, 0.37],
       "brown": [0.55, 0.41, 0.29], "olive": [0.45, 0.43, 0.36], "trim": [0.30, 0.23, 0.17],
       "glass": [0.07, 0.08, 0.09], "dark": [0.10, 0.09, 0.08]}
rng = np.random.default_rng(11)
plate_col = np.zeros((np_, 3))
for k in range(np_):
    kind = plate_kind[k]
    if kind == HULL:
        r = rng.random()
        c = PAL["tan"] if r < 0.45 else PAL["tan2"] if r < 0.75 else PAL["tan3"] if r < 0.9 else \
            PAL["brown"] if r < 0.96 else PAL["olive"]
        c = np.array(c) * (0.92 if plate_n[k][2] < -0.5 else 1.0)   # belly a touch darker
    elif kind == GLASS:
        c = PAL["glass"]
    elif kind == INTAKE:
        c = PAL["dark"]
    elif kind == VENT:
        c = PAL["dark"]
    else:
        c = PAL["trim"]
    plate_col[k] = c
kind_t = plate_kind[ID]
col = plate_col[ID]
x, y, z = P[..., 0], P[..., 1], P[..., 2]
# slats across intakes and vents (horizontal bars)
slat = (np.mod(z * 26.0, 1.0) < 0.35) & np.isin(kind_t, [INTAKE, VENT])
col = np.where(slat[..., None], np.array(PAL["trim"]) * 0.9, col)
# glass: a faint sheen toward the top of each pane
gl = kind_t == GLASS
col = np.where(gl[..., None], col + (z[..., None] - 0.1) * 0.25 * np.array([0.6, 0.7, 0.8]), col)
# panel lines on hull plates: across the ship (spacing and offset per plate), and some along the deck
hull = kind_t == HULL
off = (ID * 0.37) % 1.0
step = 0.7 + (ID * 0.61) % 0.6          # each plate its own spacing, 0.7 to 1.3 m
lineA = np.abs(np.mod(y / step + off, 1.0) - 0.5) > 0.5 - 0.011 / step
lineB = (np.abs(np.mod(x / 0.62 + 0.5, 1.0) - 0.5) > 0.5 - 0.009 / 0.62) & (plate_n[ID][..., 2] > 0.9) & \
        (np.mod(y / 1.1 + off, 1.0) < 0.55)
col = np.where((hull & (lineA | lineB))[..., None], col * 0.62, col)
# window slots along the hull sides (the dark slots of the sheet's side views)
side = hull & (np.abs(plate_n[ID][..., 0]) > 0.85) & (z > -0.12) & (z < 0.02)
slot = side & (np.mod(y / 0.42, 1.0) < 0.62) & (y > -1.0) & (y < 1.7)
col = np.where(slot[..., None], np.array(PAL["dark"]), col)
# a little grime: darker low on the plates, subtle noise
noise = np.random.default_rng(5).normal(0, 0.018, col.shape[:2])
col = col * (1.0 + noise[..., None])
# seams along every hard edge
e = np.clip((1.0 - EDGE) / 0.06, 0, 1)
seam = np.where(cover & ~gl, e, 0)[..., None] * 0.8
col = col * (1 - seam) + np.array([0.17, 0.13, 0.10]) * seam
col = np.where(cover[..., None], col, np.array(PAL["tan"]))
col = np.clip(col, 0, 1)

color_img = bpy.data.images.new("player_ship_color", TEX, TEX, alpha=False)
px = np.ones((TEX, TEX, 4))
px[..., :3] = col
color_img.pixels[:] = px[::-1].ravel()
color_img.filepath_raw = os.path.join(ART, "player_ship_color.png")
color_img.file_format = "PNG"
color_img.save()

me.materials.clear()
me.attributes.remove(me.attributes["plate_id"])
fm = bpy.data.materials.new("PlayerShip")
fm.use_nodes = True
ft = fm.node_tree
bsdf = next(n for n in ft.nodes if n.type == "BSDF_PRINCIPLED")
ct = ft.nodes.new("ShaderNodeTexImage")
ct.image = color_img
ft.links.new(ct.outputs[0], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.75
bsdf.inputs["Metallic"].default_value = 0.2
me.materials.append(fm)
bpy.data.materials.remove(mat)
for m in mats:
    bpy.data.materials.remove(m)

# Inside-out check: a ray out of each face leaves the solid an even number of times
bm = bmesh.new()
bm.from_mesh(me)
tree = BVHTree.FromBMesh(bm)
wrong = counted = 0
for f in bm.faces:
    if f.calc_area() > 1e-8:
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
nonman = sum(1 for e in bm.edges if len(e.link_faces) != 2)
bm.free()
print("INSIDE_OUT %d of %d faces, non-manifold edges %d" % (wrong, counted, nonman))

co = np.array([v.co[:] for v in me.vertices])
print("BOUNDS", co.min(0), co.max(0))
bpy.ops.object.select_all(action="DESELECT")
ship.select_set(True)
bpy.context.view_layer.objects.active = ship
os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format="GLB", use_selection=True, export_yup=True,
                          export_apply=True, export_image_format="JPEG", export_image_quality=90)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "player_ship.blend"))
print("GLB bytes", os.path.getsize(OUT_GLB))
print("DONE")
