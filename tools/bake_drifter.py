# Paints and exports the Drifter (tools/build_drifter.py): one 1024 colour map, a 512 normal map and a 256 glow map,
# laid out over the starboard half and the centre (port is the mirror). Colour lives in the map: per-texel place,
# part, role, bevel and soft occlusion are baked with Cycles, then painted in numpy: sand plates with thin dark
# seams (hand-traced from the sheet, in its pixels), pale worn bevels, grime; gunmetal; dark glass. No painted light.
#   blender -b --factory-startup art/ship/fleet/dune_ship/v5/dune_ship_v5.blend --python tools/bake_drifter.py
# writes v5/drifter_{color,normal,emit}.png, dune_ship_v5_painted.blend and assets/models/ships/drifter.glb.
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import build_drifter as bd

ROOT, ART, K = bd.ROOT, bd.ART, bd.K
OUT = os.path.join(ROOT, "assets", "models", "ships", "drifter.glb")
N = 2048          # painted at this, saved at half
sc = bpy.context.scene
rng = np.random.default_rng(7)

for o in list(sc.objects):
    if o.name.endswith("_L"):
        bpy.data.objects.remove(o)
parts = sorted([o for o in sc.objects if o.type == "MESH"], key=lambda o: o.name)


# ------------------------------------------------------------------ hidden faces out (inside the part's own bodies)

def cull(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    tree = BVHTree.FromBMesh(bm)
    dirs = []
    for i in range(48):
        z = 1 - (i + 0.5) / 48
        a = i * 2.399963
        r = math.sqrt(1 - z * z)
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    kill = []
    for f in bm.faces:
        q = f.normal.to_track_quat("Z", "Y")
        c = f.calc_center_median()
        pts = [c] + [c.lerp(v.co, 0.93) for v in f.verts] + [c.lerp((l.vert.co + l.link_loop_next.vert.co) / 2, 0.9) for l in f.loops]
        seen = False
        for p in pts:
            for d in dirs:
                if tree.ray_cast(p + f.normal * 0.0008, q @ d)[0] is None:
                    seen = True
                    break
            if seen:
                break
        if not seen:
            kill.append(f)
    n = sum(len(f.verts) - 2 for f in kill)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    return n


for o in parts:
    if o.name in ("Hull", "Pod_R"):
        print("CULL", o.name, cull(o))
        bd.face_normals(o)


# ------------------------------------------------------------------ layout

bpy.ops.object.select_all(action="DESELECT")
for o in parts:
    o.hide_render = False
    while o.data.uv_layers:
        o.data.uv_layers.remove(o.data.uv_layers[0])
    o.data.uv_layers.new(name="UVMap")
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(42), island_margin=0.0, area_weight=0.6, correct_aspect=False, scale_to_bounds=False)
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.average_islands_scale()
bpy.ops.object.mode_set(mode="OBJECT")
# legs, their doors' insides and the slats need less than the skin
for o in parts:
    k = 0.45 if o.name.startswith(("Leg", "VentGlow")) else (0.8 if o.name.startswith("Bell") else 1.0)
    if k != 1.0:
        uv = o.data.uv_layers[0].data
        a = np.zeros(len(uv) * 2)
        uv.foreach_get("uv", a)
        uv.foreach_set("uv", a * k)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.pack_islands(udim_source="CLOSEST_UDIM", rotate=True, scale=True, margin_method="FRACTION", margin=0.0025, shape_method="CONCAVE")
bpy.ops.object.mode_set(mode="OBJECT")
uva = wa = 0.0
for o in parts:
    uv = o.data.uv_layers[0].data
    for p in o.data.polygons:
        q = [uv[i].uv for i in p.loop_indices]
        uva += abs(sum(q[i].x * q[(i + 1) % len(q)].y - q[(i + 1) % len(q)].x * q[i].y for i in range(len(q)))) / 2
        wa += p.area
print("UV used %.2f, %.0f texels a metre at 1024" % (uva, math.sqrt(uva / wa) * 1024))


# ------------------------------------------------------------------ what the painter needs, baked

sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 1
sc.render.bake.margin = 0
sc.render.bake.use_clear = False
home = {}
for i, o in enumerate(parts):
    o.pass_index = i + 1
    if o.name.startswith("Leg"):          # painted out in the open, not in the dark of the hull
        home[o.name] = o.location.copy()
        o.location = o.location + Vector((0, 40 + 10 * i, 0))
bpy.context.view_layer.update()


def bake(kind, samples=1):
    img = bpy.data.images.new("b_" + kind, N, N, alpha=True, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    img.generated_color = (0, 0, 0, 0)
    img.pixels.foreach_set(np.zeros(N * N * 4, np.float32))
    for idx, m in enumerate(bpy.data.materials):
        if m.name not in bd.ROLES:
            continue
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        em = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(em.outputs[0], out.inputs[0])
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        nt.nodes.active = t
        if kind == "pos":
            g = nt.nodes.new("ShaderNodeNewGeometry")
            nt.links.new(g.outputs["Position"], em.inputs[0])
        elif kind == "nor":
            g = nt.nodes.new("ShaderNodeNewGeometry")
            nt.links.new(g.outputs["True Normal"], em.inputs[0])
        elif kind == "id":
            c = nt.nodes.new("ShaderNodeCombineXYZ")
            inf = nt.nodes.new("ShaderNodeObjectInfo")
            g = nt.nodes.new("ShaderNodeNewGeometry")
            c.inputs[0].default_value = bd.ROLES.index(m.name) + 1
            nt.links.new(inf.outputs["Object Index"], c.inputs[1])
            nt.links.new(g.outputs["Random Per Island"], c.inputs[2])
            nt.links.new(c.outputs[0], em.inputs[0])
        elif kind == "ao":
            a = nt.nodes.new("ShaderNodeAmbientOcclusion")
            a.samples = 32
            a.inputs["Distance"].default_value = 0.45
            nt.links.new(a.outputs["AO"], em.inputs[0])
    sc.cycles.samples = samples
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.bake(type="EMIT", margin=0, use_clear=False)
    a = np.zeros(N * N * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(N, N, 4)[::-1]        # rows top down


pos = bake("pos")
nor = bake("nor")
ids = bake("id")
# (occlusion with the port side there too: the grooves between the hulls)
bd.mirror_tree(bpy.data.objects["Pod_R"])
for o in sc.objects:
    if o.name.endswith("_L") and o.name.startswith("Leg"):
        o.hide_render = True
ao = bake("ao", 8)[:, :, 0]
for o in list(sc.objects):
    if o.name.endswith("_L"):
        bpy.data.objects.remove(o)

rid = np.rint(ids[:, :, 0]).astype(int) - 1
on = rid >= 0
obj = np.rint(ids[:, :, 1]).astype(int)
isl = ids[:, :, 2]
names = {i + 1: o.name for i, o in enumerate(parts)}
s = 273.0 - pos[:, :, 1] / K
u = np.abs(pos[:, :, 0] / K)
z = 121.0 - pos[:, :, 2] / K
nx, ny, nz = np.abs(nor[:, :, 0]), nor[:, :, 1], nor[:, :, 2]


def is_obj(*pre):
    m = np.zeros((N, N), bool)
    for i, n in names.items():
        if n.startswith(pre):
            m |= obj == i
    return m


# ------------------------------------------------------------------ noise by place (so seams of the layout never show)

def hash3(a, b, c, seed=0):
    h = (a * 374761393 + b * 668265263 + c * 2147483647 + seed * 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def vnoise(x, y, w, seed=0):
    xi, yi, wi = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64), np.floor(w).astype(np.int64)
    xf, yf, wf = x - xi, y - yi, w - wi
    f = lambda t: t * t * (3 - 2 * t)
    xf, yf, wf = f(xf), f(yf), f(wf)
    out = 0
    for i in (0, 1):
        for j in (0, 1):
            for k in (0, 1):
                out = out + hash3(xi + i, yi + j, wi + k, seed) * (xf if i else 1 - xf) * (yf if j else 1 - yf) * (wf if k else 1 - wf)
    return out


def fbm(scale, seed=0, octaves=4, stretch=1.0):
    t, a, tot = 0, 1.0, 0
    for o in range(octaves):
        f = 2 ** o / scale
        t = t + a * vnoise(s * f / stretch, u * f, z * f, seed + o)
        tot += a
        a *= 0.5
    return t / tot


# ------------------------------------------------------------------ the sheet's lines (its own pixels)

def segdist(px, py, line):
    d = np.full(px.shape, 1e9, np.float32)
    for (x0, y0), (x1, y1) in zip(line[:-1], line[1:]):
        dx, dy = x1 - x0, y1 - y0
        t = np.clip(((px - x0) * dx + (py - y0) * dy) / (dx * dx + dy * dy + 1e-9), 0, 1)
        d = np.minimum(d, np.hypot(px - x0 - t * dx, py - y0 - t * dy))
    return d


def rect(a, b, c, d):
    return [(a, c), (b, c), (b, d), (a, d), (a, c)]


pod, core, fin_u, fin_l = is_obj("Pod"), is_obj("Hull"), is_obj("FinUp"), is_obj("FinLo")
up, down, belt = nz > 0.25, nz < -0.25, (np.abs(nz) <= 0.25) & (nx > 0.4)
tanish = np.isin(rid, [0, 6])
darkish = np.isin(rid, [1, 5, 7, 8])

SEAMS = [   # (texels it may touch, which plane, lines)
    (pod & up & tanish, "su", [
        # wedge from above
        [(22, 60), (41, 53), (82, 55.5), (74, 80)], [(82, 55.5), (133, 58), (191, 59)], [(211, 60.5), (221, 61), (236, 92), (206, 115), (178, 103), (171, 117)],
        [(133, 58), (118, 97)], [(121, 91), (148, 101), (172, 110)], [(63, 54.5), (60, 49)], [(89, 55.5), (88, 49)], [(94, 55), (94, 59), (99, 59), (99, 55)],
        # housing from above
        [(301, 120), (314, 153), (376, 153), (432, 122)], [(301, 120), (307, 117)], [(262, 98), (286, 98)], [(342, 153), (342, 165)],
        [(369, 118), (369, 124), (390, 124), (393, 118)], [(306, 118.6), (470, 118.6)],
        # shoulder
        [(342, 57), (342, 75), (346, 77), (346, 83), (426, 83)], [(390, 53), (390, 73), (386, 76), (386, 83)], [(376, 83), (376, 77), (386, 77)],
        [(427, 92), (427, 81), (452, 81), (452, 90)], [(432, 81), (432, 44)], [(471, 95), (471, 44)], [(448, 52), (449, 55), (461, 55), (463, 52)],
        [(344, 51), (344, 44)], [(387, 52), (387, 44)], [(468, 94), (478, 116)], [(330, 95), (330, 104), (344, 104), (344, 95)]]),
    (pod & belt & tanish, "sz", [
        rect(56, 67, 115.5, 122), [(98, 110), (98, 128)], [(126, 110), (126, 128)], [(302, 102), (302, 131)], [(398, 102), (398, 131)], rect(307, 311, 108, 118),
        [(360, 101), (360, 107)], [(360, 131), (360, 126)], [(24, 111), (24, 128)]]),
    (pod & down & tanish, "sz", [
        [(33, 135), (217, 173)], [(127, 153), (135, 134), (174, 134), (186, 137.5), (204, 137.5), (229, 158), (212, 170)], [(88, 141), (86, 147)],
        [(302, 160), (321, 140), (392, 140), (428, 160)], [(303, 161.5), (468, 161.5)], [(305, 162), (305, 187)], [(321, 162), (321, 187)],
        [(272, 183), (283, 180), (285, 173), (295, 172), (304, 162)], [(360, 132), (360, 140)], [(466, 162), (462, 187)], [(232, 181.5), (470, 187.5)],
        rect(378, 401, 154, 160), [(274, 188), (274, 212)], [(345, 188), (345, 212)], [(420, 188), (420, 208)], rect(284, 292, 204, 208)]),
    (core & up & tanish, "su", [
        [(57, 21), (58, 9), (67, 9), (67, 0)], [(128, 17), (128, 9), (119, 9), (119, 0)], [(135, 42), (135, 0)], [(135, 19.5), (165, 21), (167, 42)],
        [(198, 16.5), (235, 15), (231, 42)], [(235, 14), (215, 14), (215, 0)], [(235, 18), (252, 18)], [(309, 33.5), (309, 42)], [(353, 33.5), (353, 42)],
        [(314, 19.5), (314, 14.5), (335, 14.5), (335, 18.5), (355, 18.5), (355, 14.5)], [(335, 14.5), (366, 14.5)], [(369, 14.5), (375, 14.5), (375, 0)],
        [(92, 31), (118, 20)], [(83, 14.5), (95, 15)]]),
    (core & ~up & tanish, "uz", [[(12.5, 118), (12.5, 176)], [(20, 118), (20, 176)], [(12.5, 141), (17, 141), (17, 148), (20, 148)]]),
    (core & darkish, "sz", [[(208, 170), (208, 189), (238, 197)], [(120, 131), (152, 196)], [(40, 176), (160, 198)]]),
    (core & darkish & up, "su", [[(392, 22.5), (500, 20)], [(500, 20), (505, 17), (505, 0)], [(470, 30), (474, 23)]]),
    (pod & darkish, "su", [[(224, 118), (272, 134)], [(219, 124), (227, 113)], [(246, 140), (254, 122)]]),
    (fin_u, "sz", [[(374, 51), (433, 9.5), (463, 9.5)], [(424, 53), (445, 14), (463, 14)]]),
    (fin_l, "sz", [[(374, 180), (428, 215), (466, 215)], [(421, 179), (446, 214)]]),
]
GROOVES = [   # broad dark cuts and little inset plates: (mask, plane, line, half width or None for a filled box, tone)
    (pod & up & tanish, "su", (193, 206, 57.5, 61.5), "plate"), (pod & up & tanish, "su", (473, 487, 57.5, 60.5), "plate"),
    (pod & up & tanish, "su", (497, 504, 60, 70), "soft"), (core & up & tanish, "su", (144, 152, -1, 6), "soft"),
    (pod & belt & tanish, "sz", (389, 402, 113, 119.5), "plate"), (pod & belt & tanish, "sz", (321, 328, 111, 121), "soft"),
    (pod & up & tanish, "su", (347, 362, 151, 154.5), "plate"), (pod & up & tanish, "su", (337, 344, 105, 112), "soft"),
    (core & up & tanish, "su", (336, 354, 15.5, 18), "plate"), (core & darkish & ~up, "sz", (139, 149, 183, 189), "soft")]
plane = {"su": (s, u), "sz": (s, z), "uz": (u, z)}

seam = np.zeros((N, N), np.float32)      # 0..1, dark line
rimlit = np.zeros((N, N), np.float32)    # worn pale beside a line
height = np.zeros((N, N), np.float32)    # m
for mask, pl, lines in SEAMS:
    a, b = plane[pl]
    idx = np.nonzero(mask & on)
    if len(idx[0]) == 0:
        print("EMPTY seam group", pl)
        continue
    pa, pb = a[idx], b[idx]
    d = np.full(pa.shape, 1e9, np.float32)
    for l in lines:
        d = np.minimum(d, segdist(pa, pb, l))
    seam[idx] = np.maximum(seam[idx], np.clip(1.35 - d / 0.56, 0, 1))
    rimlit[idx] = np.maximum(rimlit[idx], np.clip(1 - np.abs(d - 1.7) / 0.9, 0, 1))
    height[idx] = np.minimum(height[idx], -0.012 * np.clip(1.3 - d / 0.9, 0, 1))
plate = np.zeros((N, N), np.float32)
soft = np.zeros((N, N), np.float32)
for mask, pl, (a0, a1, b0, b1), kind in GROOVES:
    a, b = plane[pl]
    d = np.maximum(np.maximum(a0 - a, a - a1), np.maximum(b0 - b, b - b1))
    f = np.where(mask & on, np.clip(0.5 - d, 0, 1), 0)
    if kind == "plate":
        bars = 0.75 + 0.25 * np.sign(np.sin(a * 1.9))
        plate = np.maximum(plate, f * bars)
        height = np.where(f > 0, np.minimum(height, -0.012 * f), height)
    else:
        soft = np.maximum(soft, f)
# the chin's two slanted slots (side view)
chin = core & darkish & on & (nx > 0.3)
for l in ([(64, 169), (76, 150)], [(74, 169), (86, 151)]):
    d = segdist(s, z, l)
    f = np.where(chin, np.clip(2.6 - d, 0, 1), 0)
    plate = np.maximum(plate, f)
    height = np.minimum(height, -0.02 * f)


# ------------------------------------------------------------------ paint (sRGB values)

def col(r, g, b):
    return np.array([r, g, b], np.float32)


big = fbm(60, 3, 3)
mid = fbm(16, 9, 4)
fine = fbm(3.2, 21, 3)
streak = fbm(9, 33, 4, stretch=7.0)
# soft oblong patches, a touch lighter or darker (the sheet's repainted plates)
wob = 1.5 * (fbm(20, 5, 2) - 0.5)
px, py = s + 0.25 * np.where(pod, u, z), np.where(up | down, u, z)
cell = hash3(np.floor(px / 15 + wob).astype(np.int64), np.floor(py / 26 + wob).astype(np.int64), obj.astype(np.int64), 4)
patch = np.where(cell > 0.72, 1.0, np.where(cell < 0.22, -1.0, 0.0)) * np.clip((fbm(12, 40, 2) - 0.35) * 5, 0, 1)

base = np.zeros((N, N, 3), np.float32)
base[:] = col(0.670, 0.566, 0.445)
tone = 1 + 0.14 * (big - 0.5) + 0.13 * (mid - 0.5) + 0.10 * (fine - 0.5) + 0.075 * patch + 0.10 * (isl - 0.5)
tan = base * tone[..., None]
grime = np.clip((streak - 0.52) * 3.2, 0, 1) * 0.32 + np.clip((0.80 - ao) * 1.5, 0, 1) * 0.45
grime = np.clip(grime, 0, 0.6)[..., None]
tan = tan * (1 - grime) + tan * col(0.55, 0.49, 0.45) * grime
tan = tan * (1 - 0.09 * soft[..., None])
wear = np.clip((fbm(5, 55, 3) - 0.36) * 4, 0, 1) * np.clip(ao * 2.2 - 0.75, 0, 1)
pale = col(0.86, 0.78, 0.65)
tan = tan * (1 - 0.30 * (rimlit * wear)[..., None]) + pale * 0.30 * (rimlit * wear)[..., None]
chips = np.clip((fbm(2.6, 71, 3) - 0.60) * 14, 0, 1) * np.clip((fbm(26, 77, 2) - 0.45) * 5, 0, 1)
tan = tan * (1 - 0.5 * chips[..., None]) + col(0.33, 0.29, 0.25) * 0.5 * chips[..., None]
line = np.maximum(seam * (0.84 + 0.16 * np.clip(mid * 2 - 0.4, 0, 1)), plate * 0.9)[..., None]
tan = tan * (1 - line) + col(0.17, 0.14, 0.115) * line

gun = np.zeros((N, N, 3), np.float32)
gun[:] = col(0.205, 0.207, 0.225)
gun *= (1 + 0.36 * (mid - 0.5) + 0.2 * (big - 0.5) + 0.2 * (fine - 0.5) + 0.12 * (isl - 0.5))[..., None]
dust = np.clip((streak - 0.6) * 4, 0, 1)[..., None] * 0.22
gun = gun * (1 - dust) + col(0.46, 0.38, 0.29) * dust
gun = gun * (1 - 0.35 * (rimlit * wear)[..., None]) + col(0.50, 0.50, 0.52) * 0.35 * (rimlit * wear)[..., None]
gun = gun * (1 - line * 0.85) + col(0.07, 0.07, 0.075) * line * 0.85

img = np.zeros((N, N, 3), np.float32)
def put(k, c):
    m = rid == bd.ROLES.index(k)
    img[m] = (c if c.ndim == 3 else np.broadcast_to(c, img.shape))[m]
put("tan", tan)
put("dark", gun)
put("steel", np.clip(gun * 1.32 + 0.015, 0, 1))
put("black", col(0.075, 0.073, 0.075) * (0.8 + 0.4 * mid)[..., None])
put("glass", col(0.115, 0.14, 0.165) * (0.85 + 0.3 * big)[..., None])
put("glow", col(0.36, 0.20, 0.10) * np.ones((N, N, 1), np.float32))
e = (0.42 + 0.58 * wear)[..., None]
put("edge_tan", tan * (1 - e) + pale * (0.97 + 0.06 * (fine - 0.5))[..., None] * e)
e2 = (0.15 + 0.6 * wear)[..., None]
put("edge_dark", gun * (1 - e2) + col(0.52, 0.52, 0.54) * e2)
put("edge_steel", gun * 1.3 * (1 - e2) + col(0.60, 0.59, 0.58) * e2)
put("edge_black", col(0.13, 0.13, 0.135) * np.ones((N, N, 1), np.float32))
# soft occlusion, part strength (the game has no baked light of its own)
img *= (0.42 + 0.58 * np.clip(ao * 1.12, 0, 1))[..., None]

# glow: engine throats, louvre glow, the slot's lamps, a low light behind the glass
emi = np.zeros((N, N, 3), np.float32)
g = (rid == 4) & is_obj("Bell")
hot = np.clip(1.3 - np.hypot(u - 73, z - np.where(z < 121, 87.5, 155)) / 15, 0.22, 1)[..., None]     # hottest in the middle
emi[g] = (col(1.0, 0.56, 0.20) * hot * np.array([1, 0.55, 0.3]) ** (1 - hot))[g]
g = (rid == 4) & is_obj("VentGlow")
emi[g] = col(1.0, 0.50, 0.16)
throat = is_obj("Bell") & (rid == 2)
emi[throat] = (col(0.62, 0.25, 0.06) * np.clip(1 - np.abs(s - 522) / 26, 0, 1)[..., None])[throat]
glass = (rid == 3)
row = np.clip(1 - np.abs(((s + z * 0.4) % 11) - 5.5) / 1.1, 0, 1)
emi[glass] = (col(0.16, 0.13, 0.085) * (0.35 + 0.65 * row)[..., None])[glass]
lamp = pod & on & (rid == 2) & (s > 132) & (s < 199) & (u < 128) & (np.abs(z - 118.4) < 1.6)
emi[lamp] = col(0.85, 0.45, 0.14)


def spread(a, mask, px=14):
    """Colour carried out past each island so the small mip levels never pull in the gaps."""
    a = a.copy()
    m = mask.copy()
    for _ in range(px):
        acc = np.zeros_like(a)
        cnt = np.zeros(m.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            mm = np.roll(m, (dy, dx), (0, 1))
            acc += np.roll(a, (dy, dx), (0, 1)) * mm[..., None]
            cnt += mm
        new = ~m & (cnt > 0)
        a[new] = acc[new] / cnt[new][:, None]
        m |= new
    a[~m] = a[m].mean(0)
    return a


def shrink(a, k):
    h = a.shape[0] // k
    return a.reshape(h, k, h, k, -1).mean((1, 3))


def save(name, a, size, noncolor=False):
    im = bpy.data.images.new(name, size, size, alpha=False)
    if noncolor:
        im.colorspace_settings.name = "Non-Color"
    px = np.ones((size, size, 4), np.float32)
    px[..., :3] = np.clip(a, 0, 1)
    im.pixels.foreach_set(px[::-1].ravel())
    im.filepath_raw = os.path.join(ART, name + ".png")
    im.file_format = "PNG"
    im.save()
    return im


color = save("drifter_color", shrink(spread(img, on), 2), 1024)
emit = save("drifter_emit", shrink(spread(emi, on), 8), 256)

# ------------------------------------------------------------------ normal map: the seams and plates as a bump

h = height + 0.0012 * (fine - 0.5) + 0.0016 * (mid - 0.5)
h = np.where(np.isin(rid, [3, 4]), 0, h)
hi = bpy.data.images.new("height", N, N, float_buffer=True)
hi.colorspace_settings.name = "Non-Color"
hp = np.ones((N, N, 4), np.float32)
hp[..., :3] = spread(h[..., None], on)
hi.pixels.foreach_set(hp[::-1].ravel())
nim = bpy.data.images.new("nrm", 1024, 1024, float_buffer=True)
nim.colorspace_settings.name = "Non-Color"
nim.pixels.foreach_set(np.tile(np.array([0.5, 0.5, 1, 1], np.float32), 1024 * 1024))
for m in bpy.data.materials:
    if m.name not in bd.ROLES:
        continue
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfDiffuse")
    bp = nt.nodes.new("ShaderNodeBump")
    ti = nt.nodes.new("ShaderNodeTexImage")
    ti.image = hi
    bp.inputs["Distance"].default_value = 1.0
    nt.links.new(ti.outputs[0], bp.inputs["Height"])
    nt.links.new(bp.outputs[0], b.inputs["Normal"])
    nt.links.new(b.outputs[0], out.inputs[0])
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = nim
    nt.nodes.active = t
sc.cycles.samples = 4
bpy.ops.object.select_all(action="DESELECT")
for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.bake(type="NORMAL", margin=0, use_clear=False)
a = np.zeros(1024 * 1024 * 4, np.float32)
nim.pixels.foreach_get(a)
a = a.reshape(1024, 1024, 4)[::-1][..., :3]
a = shrink(a, 2) * 2 - 1
a /= np.maximum(np.linalg.norm(a, axis=2, keepdims=True), 1e-6)
normal = save("drifter_normal", a * 0.5 + 0.5, 512, True)

# ------------------------------------------------------------------ one material, the port side back, export

for o in parts:
    if o.name in home:
        o.location = home[o.name]


def final(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = False
    nt = m.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Metallic"].default_value = 0.1
    bs.inputs["Roughness"].default_value = 0.8
    bs.inputs["Emission Strength"].default_value = 1.0
    for im, key in ((color, "Base Color"), (emit, "Emission Color"), (normal, None)):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = im
        if key:
            nt.links.new(t.outputs[0], bs.inputs[key])
        else:
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(t.outputs[0], nm.inputs["Color"])
            nt.links.new(nm.outputs[0], bs.inputs["Normal"])
    return m


mat = final("drifter")
for o in parts:
    for p in o.data.polygons:
        p.material_index = 0
    o.data.materials.clear()
    o.data.materials.append(mat)
bd.mirror_tree(bpy.data.objects["Pod_R"])
bpy.data.objects["Pod_L"].parent = bpy.data.objects["Drifter"]
tri = sum(len(p.vertices) - 2 for o in sc.objects if o.type == "MESH" for p in o.data.polygons)
print("TRIS painted", tri)
# save beside the shape .blend (the shape one stays the editable source; this one is what is exported)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "dune_ship_v5_painted.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=92,
                          export_apply=False, export_normals=True, export_yup=True, export_animations=False)
print("EXPORT", OUT, os.path.getsize(OUT))
