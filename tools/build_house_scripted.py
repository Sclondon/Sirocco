# The two great-house ships whose shapes are rings round open middles, built and painted in Blender instead of by the
# image generator (which fills or melts the gaps) and the painting's projection (which smeared over parts the
# painting draws in other places): Astrel, a sphere inside three crossed rings, and Corith, a walled ring with ten
# towers round an open centre.
#   blender -b --factory-startup --python tools/build_house_scripted.py -- astrel corith
# Writes assets/models/houses/<name>.glb (nose -Z in Godot, centred, largest side = the row's size in
# tools/house_ships.py), with colour, normal and glow JPEGs, and art/ship/houses/<name>/<name>.blend plus the PNGs.
# Every part is a closed solid wound outward (bmesh.ops.recalc_face_normals per part) and carries a part id. The
# textures are painted on the model's own UVs: Cycles bakes each texel's place, normal and part id, numpy paints the
# colours from those (blocks, bands, clamps, seams laid out on the part's own shape, so every side is drawn whole),
# and the seams' height is baked through a bump into the normal map. No light is painted in. Colours match the
# paintings (art/concept/houses/v3/12_astrel.png, 13_corith.png). Proportions read off them; Claude's picks.
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from house_ships import HOUSE_SHIPS

TEX = 1024  # baked at 1024; the .import caps it (colour 512, normal and glow 256)


def outward(bm, faces):
    # wind a closed part outward: recalc_face_normals alone left some boxes inside out, so the signed volume decides
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    vol = 0.0
    for f in faces:
        vs = [v.co for v in f.verts]
        for k in range(1, len(vs) - 1):
            vol += vs[0].dot(vs[k].cross(vs[k + 1]))
    if vol < 0:
        bmesh.ops.reverse_faces(bm, faces=faces)


def ring(bm, radius, w, h, seg, mat=Matrix.Identity(4), ids=(0, 0, 0, 0)):
    # a ring of rectangular section (w across, h tall) round the Z axis, then moved by mat; ids per side:
    # (bottom, outer, top, inner)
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
            f = bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]))
            f.material_index = ids[k]
            faces.append(f)
    outward(bm, faces)


def box(bm, centre, size, mat=Matrix.Identity(4), taper=1.0, mid=0):
    # a box (taper < 1 narrows its top), moved by mat
    r = bmesh.ops.create_cube(bm, size=1.0)
    vs = r["verts"]
    for v in vs:
        k = taper if v.co.z > 0 else 1.0
        v.co = mat @ (Vector((v.co.x * size[0] * k, v.co.y * size[1] * k, v.co.z * size[2])) + Vector(centre))
    faces = list({f for v in vs for f in v.link_faces})
    for f in faces:
        f.material_index = mid
    outward(bm, faces)


ASTREL_TILTS = (Matrix.Rotation(math.radians(70), 4, "X") @ Matrix.Rotation(math.radians(25), 4, "Y"),
                Matrix.Rotation(math.radians(80), 4, "Y") @ Matrix.Rotation(math.radians(-30), 4, "X"),
                Matrix.Rotation(math.radians(15), 4, "X"))
ASTREL_RADII = (0.98, 0.9, 0.82)


def build_astrel(bm):
    # ids: 1 sphere, 2-4 the rings, 5-7 their clamps
    r = bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=20, radius=0.5)
    fs = list({f for v in r["verts"] for f in v.link_faces})
    for f in fs:
        f.material_index = 1
    outward(bm, fs)
    for j, (m, rad) in enumerate(zip(ASTREL_TILTS, ASTREL_RADII)):
        ring(bm, rad, 0.13, 0.16, 72, m, ids=(2 + j,) * 4)
        for i in range(8):  # the clamp bands round each ring: short blocks standing proud of it
            a = 2 * math.pi * (i + 0.5) / 8
            box(bm, (rad, 0, 0), (0.17, 0.07, 0.2), m @ Matrix.Rotation(a, 4, "Z"), mid=5 + j)


def build_corith(bm):
    # ids: 1 the wall's outer, top and bottom, 2 its inner face, 3 the stepped base, 4 the walkway, 5 towers,
    # 6 tower feet, 7 battlements
    ring(bm, 0.85, 0.3, 0.2, 80, ids=(1, 1, 1, 2))
    ring(bm, 0.8, 0.36, 0.08, 80, Matrix.Translation((0, 0, -0.13)), ids=(3, 3, 3, 3))
    ring(bm, 0.66, 0.06, 0.12, 80, Matrix.Translation((0, 0, 0.04)), ids=(4, 4, 4, 4))
    for i in range(10):
        a = 2 * math.pi * i / 10
        rot = Matrix.Rotation(a, 4, "Z")
        box(bm, (1.0, 0, 0.06), (0.16, 0.14, 0.46), rot, taper=0.75, mid=5)
        box(bm, (1.0, 0, -0.2), (0.2, 0.18, 0.1), rot, mid=6)
    for i in range(50):
        a = 2 * math.pi * (i + 0.5) / 50
        box(bm, (0.97, 0, 0.13), (0.03, 0.045, 0.05), Matrix.Rotation(a, 4, "Z"), mid=7)


# --- painting helpers (all in the unit shape's coordinates) ---

def hash1(*a):
    # a repeatable pseudo-random 0..1 per integer cell
    h = np.zeros(a[0].shape, np.float64)
    for k, x in enumerate(a):
        h = h + np.asarray(x, np.float64) * (12.9898 + 31.7 * k)
    return np.modf(np.abs(np.sin(h) * 43758.5453))[0]


def vnoise(p, f):
    # smooth value noise of 3D places p (..., 3) at frequency f
    q = p * f
    i = np.floor(q)
    t = q - i
    t = t * t * (3 - 2 * t)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (t[..., 0] if dx else 1 - t[..., 0]) * (t[..., 1] if dy else 1 - t[..., 1]) * \
                    (t[..., 2] if dz else 1 - t[..., 2])
                out = out + w * hash1(i[..., 0] + dx, i[..., 1] + dy, i[..., 2] + dz)
    return out


def fbm(p, f, n=4):
    s, a, tot = 0.0, 1.0, 0.0
    for k in range(n):
        s = s + a * vnoise(p + k * 7.31, f * 2 ** k)
        tot += a
        a *= 0.5
    return s / tot


def line(x, period, half):
    # 1 on thin lines every `period` along x (each `half` wide either side), else 0, softened over a little
    d = np.abs((x / period + 0.5) % 1.0 - 0.5) * period
    return np.clip(1.0 - (d - half) / (half * 0.6), 0.0, 1.0)


def band(x, lo, hi, soft=0.002):
    return np.clip((x - lo) / soft + 0.5, 0, 1) * np.clip((hi - x) / soft + 0.5, 0, 1)


def blocks(u, v, bu, bv):
    # running-bond blocks: (seam 0..1, per-block id pair)
    row = np.floor(v / bv)
    uu = u + (row % 2) * bu * 0.5
    col = np.floor(uu / bu)
    seam = np.maximum(line(uu, bu, 0.0035), line(v, bv, 0.0035))
    return seam, col, row


MARBLE = np.array([0.94, 0.93, 0.90])  # paler than the painting reads: the scene light is warm
MARBLE2 = np.array([0.70, 0.67, 0.61])
BLACK = np.array([0.10, 0.10, 0.11])
GOLD = np.array([0.78, 0.60, 0.28])
GOLD_LIGHT = np.array([1.0, 0.78, 0.42])
STONE = np.array([0.93, 0.91, 0.87])
BRONZE = np.array([0.46, 0.34, 0.21])
SPHERE = np.array([0.24, 0.27, 0.43])
VIOLET = np.array([0.62, 0.40, 1.0])
FILL = np.array([0.30, 0.32, 0.36])  # the faint even self-light that keeps the stone pale in the game's warm light


def weather(p, col, k=1.0):
    # pale stone weathering: soft broad mottling, fine grain, a few darker stains (no light, no shade)
    m = fbm(p, 6.0)
    g = vnoise(p, 90.0)
    stain = np.clip((fbm(p + 3.3, 14.0, 3) - 0.68) * 4.0, 0, 1)
    f = 1.0 + k * (0.10 * (m - 0.5) + 0.05 * (g - 0.5)) - k * 0.06 * stain
    return col * f[..., None]


def paint_corith(P, N, ID):
    H, W = ID.shape
    col = np.zeros((H, W, 3))
    glow = np.zeros((H, W, 3))
    hgt = np.ones((H, W))
    th = np.arctan2(P[..., 1], P[..., 0])
    r = np.hypot(P[..., 0], P[..., 1])
    z = P[..., 2]
    nz = N[..., 2]
    side = np.abs(nz) < 0.6
    # stone blocks: on walls laid along the arc and up, on flat tops along the arc and across
    arc = th * 0.85
    vv = np.where(side, z, r)
    seam, c0, r0 = blocks(arc, vv, 0.17, 0.07)
    var = hash1(c0, r0, ID)
    base = MARBLE[None, None] * (0.93 + 0.12 * var[..., None])
    base = weather(P, base)
    col[:] = base * (1 - 0.35 * seam[..., None])
    hgt = 1.0 - 0.8 * seam
    # tower blocks: their own tall courses, and a dark slit cross on the outward face
    tw = ID == 5
    tsec = np.round(th / (2 * math.pi / 10)) * (2 * math.pi / 10)
    tt = (-np.sin(tsec)) * P[..., 0] + np.cos(tsec) * P[..., 1]  # across the tower's face
    tr = np.cos(tsec) * P[..., 0] + np.sin(tsec) * P[..., 1]  # out from the centre
    seam_t, c1, r1 = blocks(tt + 3.0, z, 0.07, 0.045)
    tvar = hash1(c1, r1, np.round(tsec * 10))
    tcol = weather(P, MARBLE[None, None] * (0.93 + 0.12 * tvar[..., None]))
    tcol = tcol * (1 - 0.35 * seam_t[..., None])
    outward = (tw & (N[..., 0] * np.cos(tsec) + N[..., 1] * np.sin(tsec) > 0.6))
    slit = outward & (((np.abs(tt) < 0.011) & (z > -0.02) & (z < 0.22)) | ((np.abs(z - 0.15) < 0.011) & (np.abs(tt) < 0.035)))
    col[tw] = tcol[tw]
    hgt[tw] = 1.0 - 0.8 * seam_t[tw]
    col[slit] = BLACK
    hgt[slit] = 0.2
    # black bands edged in gold: round the wall's outer face, the base, the towers
    def gold_band(mask, lo, hi, edge=0.006):
        inner = mask & band(z, lo + edge, hi - edge).astype(bool)
        rim = mask & band(z, lo, hi).astype(bool) & ~inner
        col[inner] = BLACK * (0.9 + 0.2 * vnoise(P[inner], 40.0))[..., None]
        col[rim] = GOLD
        hgt[inner] = 0.55
        hgt[rim] = 0.9
    wall_out = (ID == 1) & side & (N[..., 0] * np.cos(th) + N[..., 1] * np.sin(th) > 0.5)
    gold_band(wall_out, -0.075, -0.035)
    gold_band(wall_out, 0.055, 0.075, 0.004)
    gold_band((ID == 3) & side, -0.15, -0.11)
    gold_band(tw & side, 0.13, 0.18)
    gold_band(tw & side, -0.13, -0.10, 0.004)
    gold_band((ID == 6) & side, -0.23, -0.19, 0.004)
    # the open middle's gold light, on the wall's inner face and the walkway (into the glow map)
    inside = (ID == 2) | (ID == 4)
    k = np.clip(1.0 - (z + 0.1) / 0.22, 0.35, 1.0)
    col[inside] = col[inside] * 0.75 + GOLD_LIGHT * 0.25
    glow[inside] = GOLD_LIGHT * (0.55 * k[inside])[..., None]
    gold_band(((ID == 2) | (ID == 4)) & side, 0.03, 0.045, 0.004)
    # a faint even fill on the stone in the glow map (no direction, so no painted light): the scene's warm ambient
    # and far light turned the pale marble tan in flight; this keeps it reading pale away from a star
    stone = (ID > 0) & ~inside
    glow[stone] = np.maximum(glow[stone], FILL)
    return col, glow, hgt


def paint_astrel(P, N, ID):
    H, W = ID.shape
    col = np.zeros((H, W, 3))
    glow = np.zeros((H, W, 3))
    hgt = np.ones((H, W))
    # the sphere: deep blue plates on a latitude-longitude grid, thin violet lit seams on three great circles
    sp = ID == 1
    q = P / np.maximum(np.linalg.norm(P, axis=-1, keepdims=True), 1e-6)
    lat = np.arcsin(np.clip(q[..., 2], -1, 1))
    lon = np.arctan2(q[..., 1], q[..., 0])
    pl = np.maximum(line(lat * 0.5, 0.5 * math.pi / 9, 0.0022),
                    line(lon * 0.5 * np.cos(lat), 0.5 * math.pi / 9, 0.0022))
    pv = hash1(np.floor(lat / (math.pi / 9)), np.floor(lon / (math.pi / 9)))
    scol = SPHERE[None, None] * (0.9 + 0.18 * pv[..., None]) * (1 + 0.12 * (fbm(P, 5.0)[..., None] - 0.5))
    scol = scol * (1 - 0.3 * pl[..., None])
    lit = np.maximum.reduce([line(np.arcsin(np.clip(q[..., 2], -1, 1)), 10.0, 0.004),
                             line(np.arcsin(np.clip(q[..., 0], -1, 1)), 10.0, 0.004),
                             line(np.arcsin(np.clip(q[..., 1] * 0.8 + q[..., 2] * 0.6, -1, 1)), 10.0, 0.004)])
    col[sp] = (scol * (1 - lit[..., None]) + VIOLET * 0.8 * lit[..., None])[sp]
    glow[sp] = (VIOLET * lit[..., None])[sp]
    hgt[sp] = (1.0 - 0.7 * np.maximum(pl, lit))[sp]
    # rings and clamps: in each ring's own frame
    for j, (m, rad) in enumerate(zip(ASTREL_TILTS, ASTREL_RADII)):
        inv = np.array(m.inverted().to_3x3())
        for mid in (2 + j, 5 + j):
            sel = ID == mid
            if not sel.any():
                continue
            L = P[sel] @ inv.T
            Ln = N[sel] @ inv.T
            th = np.arctan2(L[:, 1], L[:, 0])
            rr = np.hypot(L[:, 0], L[:, 1])
            lz = L[:, 2]
            if mid < 5:
                # pale stone segments along the ring, a sunken channel round the outer face with small blocks in it
                seg = th * rad
                seam = line(seg, 2 * math.pi * rad / 48, 0.004)
                sid = np.floor(seg / (2 * math.pi * rad / 48))
                c = STONE[None] * (0.92 + 0.14 * hash1(sid, np.full_like(sid, j))[:, None])
                sub = np.maximum(seam, line(lz, 0.08, 0.003) * (np.abs(Ln[:, 2]) < 0.5))
                c = weather(L, c) * (1 - 0.35 * sub[:, None])
                outer = (Ln[:, 0] * np.cos(th) + Ln[:, 1] * np.sin(th)) > 0.6
                chan = outer & (np.abs(lz) < 0.03)
                trim = outer & (np.abs(np.abs(lz) - 0.035) < 0.006)
                c[chan] = c[chan] * 0.55 + BRONZE * 0.2
                c[trim] = BRONZE * 1.1
                h = 1.0 - 0.8 * sub
                h[chan] = 0.45
                col[sel] = c
                hgt[sel] = h
            else:
                # bronze clamps with a darker frame and two rivet-like studs
                cl = np.round((th / (2 * math.pi / 8)) - 0.5) + 0.5
                ca = cl * 2 * math.pi / 8
                along = (th - ca) * rr
                edge = np.maximum(np.abs(along) > 0.026, np.abs(np.abs(lz) - 0.1) < 0.012)
                c = BRONZE[None] * (0.92 + 0.16 * vnoise(L, 50.0)[:, None])
                c[edge] *= 0.7
                stud = (np.abs(along) < 0.008) & (np.abs(np.abs(lz) - 0.06) < 0.008)
                c[stud] = BRONZE * 1.35
                col[sel] = c
                hgt[sel] = np.where(edge, 0.6, 1.0)
    # the same faint fill: pale on the stone, the sphere's own blue under its seams
    ring = (ID >= 2) & (ID <= 4)
    glow[ring] = np.maximum(glow[ring], FILL)
    glow[sp] = np.maximum(glow[sp], SPHERE * 0.35)
    return col, glow, hgt


def make_img(name, data, nonc=False, float_buf=False):
    im = bpy.data.images.new(name, TEX, TEX, alpha=False, float_buffer=float_buf)
    if nonc:
        im.colorspace_settings.name = "Non-Color"
    if data is not None:
        px = np.ones((TEX, TEX, 4))
        px[..., :3] = data
        im.pixels[:] = px[::-1].ravel()
    return im


PART = None  # each face's part id, kept apart: clearing a mesh's material slots resets its faces' indices


def bake_emit(ob, mat_for, img):
    # bake EMIT of a per-part material (mat_for(i) builds part i's emission nodes) into img
    ob.data.materials.clear()
    mats = []
    for i in range(8):
        m = bpy.data.materials.new("bk%d" % i)
        m.use_nodes = True
        nt = m.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        em = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(em.outputs[0], out.inputs[0])
        mat_for(i, nt, em)
        tx = nt.nodes.new("ShaderNodeTexImage")
        tx.image = img
        nt.nodes.active = tx
        ob.data.materials.append(m)
        mats.append(m)
    ob.data.polygons.foreach_set("material_index", PART)
    ob.data.update()
    bpy.ops.object.bake(type="EMIT", margin=8)
    px = np.array(img.pixels[:]).reshape(TEX, TEX, 4)[::-1, :, :3].copy()
    ob.data.materials.clear()
    for m in mats:
        bpy.data.materials.remove(m)
    return px


def build(name):
    cfg = HOUSE_SHIPS[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    {"astrel": build_astrel, "corith": build_corith}[name](bm)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    global PART
    PART = np.zeros(len(me.polygons), np.int32)
    me.polygons.foreach_get("material_index", PART)
    print("PARTS", np.bincount(PART))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    # centre and size (largest side = the row's size, as build_fighter does), keeping the unit shape for painting
    co = np.array([v.co[:] for v in me.vertices])
    mid = (co.min(0) + co.max(0)) / 2
    K = cfg["size"] / (co.max(0) - co.min(0)).max()
    # smart UVs on the unit shape
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 1
    sc.cycles.device = "CPU"
    sc.render.bake.margin = 8

    def pos_mat(i, nt, em):
        g = nt.nodes.new("ShaderNodeNewGeometry")
        nt.links.new(g.outputs["Position"], em.inputs["Color"])

    def nrm_mat(i, nt, em):
        g = nt.nodes.new("ShaderNodeNewGeometry")
        nt.links.new(g.outputs["Normal"], em.inputs["Color"])

    def id_mat(i, nt, em):
        em.inputs["Color"].default_value = (i / 10.0, 0.5, 0, 1)

    P = bake_emit(ob, pos_mat, make_img("pos", None, True, True))
    N = bake_emit(ob, nrm_mat, make_img("nrm", None, True, True))
    raw = bake_emit(ob, id_mat, make_img("ids", None, True, True))
    ID = np.where(raw[..., 1] > 0.25, np.round(raw[..., 0] * 10), 0).astype(int)
    N = N / np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-6)
    col, glow, hgt = {"astrel": paint_astrel, "corith": paint_corith}[name](P, N, ID)
    col = np.clip(col, 0, 1)
    glow = np.clip(glow, 0, 1)
    d = os.path.join(ROOT, "art", "ship", "houses", name)
    os.makedirs(d, exist_ok=True)

    def save(im, fn):
        im.filepath_raw = os.path.join(d, fn)
        im.file_format = "PNG"
        im.save()

    # colour images are stored sRGB: the painted values are the colours as seen
    color_img = make_img(name + "_color", col)
    save(color_img, name + "_color.png")
    emit_img = make_img(name + "_emit", glow)
    save(emit_img, name + "_emit.png")
    h_img = make_img("height", np.repeat(hgt[..., None], 3, -1), True)
    # normal map: the seams' height through a bump, baked in tangent space on the real-size model
    for v in me.vertices:
        v.co = (Vector(v.co) - Vector(mid)) * K
    me.update()
    nrm_out = make_img(name + "_normal", None, True)
    ob.data.materials.clear()
    m = bpy.data.materials.new("bump")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    ht = nt.nodes.new("ShaderNodeTexImage")
    ht.image = h_img
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.6
    bump.inputs["Distance"].default_value = 0.02
    nt.links.new(ht.outputs[0], bump.inputs["Height"])
    nt.links.new(bump.outputs[0], bsdf.inputs["Normal"])
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = nrm_out
    nt.nodes.active = tx
    ob.data.materials.append(m)
    bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", margin=8)
    save(nrm_out, name + "_normal.png")
    ob.data.materials.clear()
    bpy.data.materials.remove(m)
    bpy.data.images.remove(h_img)
    # the ship's material, as build_fighter makes it
    fm = bpy.data.materials.new(name)
    fm.use_nodes = True
    ft = fm.node_tree
    bsdf = next(n for n in ft.nodes if n.type == "BSDF_PRINCIPLED")
    ct = ft.nodes.new("ShaderNodeTexImage")
    ct.image = color_img
    nn = ft.nodes.new("ShaderNodeTexImage")
    nn.image = nrm_out
    nmap = ft.nodes.new("ShaderNodeNormalMap")
    et = ft.nodes.new("ShaderNodeTexImage")
    et.image = emit_img
    ft.links.new(ct.outputs[0], bsdf.inputs["Base Color"])
    ft.links.new(nn.outputs[0], nmap.inputs["Color"])
    ft.links.new(nmap.outputs[0], bsdf.inputs["Normal"])
    ft.links.new(et.outputs[0], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0
    bsdf.inputs["Roughness"].default_value = 0.8
    bsdf.inputs["Metallic"].default_value = 0.0
    ob.data.materials.append(fm)
    for p in me.polygons:
        p.material_index = 0
    # inside-out check: ray parity per face and winding against shading normals
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    wrong = 0
    for f in bm.faces:
        at = f.calc_center_median() + f.normal * 1e-4
        hits = 0
        while hits < 40:
            hit = tree.ray_cast(at, f.normal)
            if hit[0] is None:
                break
            hits += 1
            at = hit[0] + f.normal * 1e-4
        wrong += hits % 2
    open_edges = sum(1 for e in bm.edges if not e.is_manifold)
    bm.free()
    against = sum(1 for p in me.polygons
                  if sum((me.corner_normals[l].vector for l in p.loop_indices), p.normal * 0).dot(p.normal) < 0)
    print("INSIDE_OUT %d of %d faces (ray parity; overlapping parts flag buried faces), winding against shading "
          "normals %d, non-manifold edges %d" % (wrong, len(me.polygons), against, open_edges))
    for nm in ("pos", "nrm", "ids"):
        bpy.data.images.remove(bpy.data.images[nm])
    out = os.path.join(ROOT, "assets", "models", "houses", name + ".glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_image_format="JPEG", export_jpeg_quality=88)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(d, name + ".blend"))
    dd = np.array([v.co[:] for v in me.vertices])
    dd = dd.max(0) - dd.min(0)
    print("RESULT %s tris %d  width %.2f length %.2f height %.2f  glb bytes %d" % (
        name, len(me.polygons), dd[0], dd[1], dd[2], os.path.getsize(out)))


for nm in sys.argv[sys.argv.index("--") + 1:]:
    build(nm)
print("DONE")
