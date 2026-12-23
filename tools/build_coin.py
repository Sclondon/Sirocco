# The game's coin (the user, 2026-12-23: "The gold icon should have the sirocco logo on the coin, and we should make a
# model of the coin"). A thick, worn, heavy gold coin: Gust (the mark of the card back and the title) struck in
# relief on the face from the same sums as tools/bake_backs.gd mark_polys(1), not redrawn; on the back the mark's own
# four-pointed star, large, inside a ring of square studs (plain, from the same mark).
#
# Second pass (the coordinator, 2026-12-23: "chocolate and cream", "flat and clean", the edge smooth from the side):
# - all gold: the field a deeper, dirtier gold, the mark and rim rubbed bright, dark only in the creases where the
#   relief and the rim's wall meet the field (vertex colours);
# - struck and worn: the relief has sloped, rounded sides (a middle step, smooth shaded), the field is a slight dish,
#   the rim's shoulders are rounded; dents, scratches and mottled dirt are in two baked 256 px textures (colour and
#   normal, made here from a height field, saved in art/coin/ and packed in the glb);
# - the edge is reeded right across, 72 fine even grooves, flat shaded so they catch the light.
#
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup --python tools/build_coin.py
#
# Saves art/coin/coin.blend and assets/models/coin/coin.glb (face toward Blender -Y, so Godot +Z: a camera on +Z
# looking down -Z sees the face). ~3k triangles. Prints each closed part's outward check.
# Then renders the money icon from the model, seen from the front (Icon "coin"): assets/ui/coin/coin.png (256 px, for
# icons drawn 40 px and up) and coin_small.png (64 px, for smaller), the small one from a second object kept in the
# .blend ("CoinSmall", not exported): the same coin with the mark struck bolder (arms 1.7x wide, a bigger star) and
# coloured for reading small: a bright gold disc with the swirl dark in it, so it reads as money first and the
# logo second. Shape and numbers Claude's.
import bpy
import bmesh
import math
import os
import random
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art", "coin")
OUT = os.path.join(ROOT, "assets", "models", "coin")
ICONS = os.path.join(ROOT, "assets", "ui", "coin")
for d in (ART, OUT, ICONS):
    os.makedirs(d, exist_ok=True)

R = 0.5          # outer radius (the coin is 1 across)
T = 0.075        # half thickness at the rim's top
FIELD = 0.052    # the field's depth from the middle at its edge (the rim stands T - FIELD proud of it)
DISH = 0.006     # how much lower the field's middle lies than its edge (a slight dish)
RIM_IN = 0.43    # rim's inner edge at its top
FIELD_R = 0.415  # where the rim's inner wall meets the field
M = 48           # points round the faces and rim
EDGE_K = 3       # the edge has EDGE_K times as many points: 144, so 72 grooves
GROOVE = 0.009   # the reeding's depth
RELIEF = 0.018   # how far the struck mark stands off the field (just under the rim, so the coin lies flat)
MARK_K = 0.35    # the mark's reach on the face (its arms reach 1.0 in mark units)
TEX = 256        # the wear textures' size


def lin(r, g, b):  # (colours written as seen, sRGB; vertex colours are linear)
    return (r ** 2.2, g ** 2.2, b ** 2.2)


# the coin's own colours: gold throughout, dark only in the creases
COIN = {
    "crease": lin(0.42, 0.28, 0.06),   # where dirt gathers: the foot of the relief and of the rim's wall
    "field": lin(0.74, 0.53, 0.15),    # the low field, a deeper, dirtier gold
    "field_mid": lin(0.80, 0.58, 0.17),
    "wall": lin(0.86, 0.64, 0.2),      # the relief's slopes
    "top": lin(1.0, 0.84, 0.4),        # rubbed bright where it stands proud
    "edge": lin(0.86, 0.64, 0.2),
    "groove": lin(0.55, 0.38, 0.09),   # the bottoms of the reeding
}
# the small icon's: a bright disc, the swirl dark in it
SMALL = {
    "crease": lin(0.62, 0.42, 0.1),
    "field": lin(1.0, 0.8, 0.3),
    "field_mid": lin(1.0, 0.84, 0.36),
    "wall": lin(0.24, 0.13, 0.02),
    "top": lin(0.2, 0.11, 0.02),
    "edge": lin(0.78, 0.55, 0.15),
    "groove": lin(0.55, 0.38, 0.09),
}


# ---------------------------------------------------------------- the mark (bake_backs.gd arm(), rot180(), star4())

def arm(r0, r1, a0, sweep, w0, n=24, wk=1.0):
    """bake_backs.gd arm(); wk narrows the band about its own middle line (the relief's sloped sides)."""
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        r = r0 + (r1 - r0) * t ** 0.85
        a = a0 + sweep * t
        d = (math.cos(a), math.sin(a))
        x = min(max(t / 0.14, 0.0), 1.0)
        grow = x * x * (3 - 2 * x) * 0.45 + 0.55
        w = w0 * grow * (1.0 - t) ** 0.75 * 0.5 * wk
        left.append((d[0] * (r + w), d[1] * (r + w)))
        right.append((d[0] * max(r - w, 0.0), d[1] * max(r - w, 0.0)))
    return left + right[::-1][1:]  # (the tip's two points are one)


def star4(r, inner):
    return [(math.cos(-math.pi / 2 + math.pi / 4 * i) * (r if i % 2 == 0 else inner),
             math.sin(-math.pi / 2 + math.pi / 4 * i) * (r if i % 2 == 0 else inner)) for i in range(8)]


def gust(bold=False, wk=1.0):
    """mark_polys(1), each outline at narrowing wk. Bold (the small icon only): the arms 1.7x as wide and the star
    bigger, the same layout."""
    a = arm(0.36, 1.0, math.pi * 0.02, math.pi * 1.42, 0.27 * (1.7 if bold else 1.0), wk=wk)
    s = star4(0.3, 0.1) if bold else star4(0.22, 0.06)
    return [a, [(-x, -y) for x, y in a], [(x * wk, y * wk) for x, y in s]]


# ---------------------------------------------------------------- building

bpy.ops.wm.read_factory_settings(use_empty=True)
bm = None
col_layer = None
uv_layer = None
vcol = {}
pal = COIN


def jitter(c, k=0.06):
    j = 1.0 + (random.random() - 0.5) * k
    return (min(c[0] * j, 1.0), min(c[1] * j, 1.0), min(c[2] * j, 1.0), 1.0)


def v(x, y, z, col):
    p = bm.verts.new((x, y, z))
    vcol[p] = jitter(col)
    return p


def face(verts, smooth=True):
    f = bm.faces.new(verts)
    f.smooth = smooth
    return f


def field_y(x, z, side):
    rr = min((x * x + z * z) / (FIELD_R * FIELD_R), 1.0)
    return side * (FIELD - DISH * (1.0 - rr))


def ring(n, r_of, y_of, col_of):
    out = []
    for i in range(n):
        a = math.tau * i / n
        r = r_of(i)
        x, z = math.cos(a) * r, math.sin(a) * r
        out.append(v(x, y_of(x, z), z, col_of(i)))
    return out


def band(a, b, smooth=True):
    """Faces between two rings, b having k times a's points (k a whole number)."""
    k = len(b) // len(a)
    for i in range(len(a)):
        j = (i + 1) % len(a)
        bb = [b[(k * i + s) % len(b)] for s in range(k + 1)]
        face([a[i], a[j]] + bb[::-1], smooth)


def prism(loops, cols, sink=0.012, toward=-1):
    """A struck shape: outlines (mark units, x right, y DOWN as drawn) for its foot, a middle step and its top, each
    as (poly, height share). Each point stands off the dished field where it lies. On the back (toward +1) the
    drawing is mirrored left-right so it reads the right way seen from behind."""
    rings = []
    for (poly, share), col in zip(loops, cols):
        pts = [((x if toward < 0 else -x) * MARK_K, -y * MARK_K) for x, y in poly]
        rr = []
        for px, pz in pts:
            fy = field_y(px, pz, toward)
            y = fy - toward * sink if share <= 0.0 else fy + toward * RELIEF * share
            rr.append(v(px, y, pz, col))
        rings.append((pts, rr))
    for (_p, a), (_q, b) in zip(rings, rings[1:]):
        n = len(a)
        for i in range(n):
            j = (i + 1) % n
            face([a[i], a[j], b[j], b[i]])
    for (pts, rr), flip in ((rings[-1], False), (rings[0], True)):
        for t in tessellate_polygon([[Vector((px, pz, 0.0)) for px, pz in pts]]):
            face([rr[t[2]], rr[t[1]], rr[t[0]]] if flip else [rr[t[0]], rr[t[1]], rr[t[2]]])


def make(name, small=False):
    global bm, col_layer, uv_layer, vcol, pal
    random.seed(7)
    pal = SMALL if small else COIN
    vcol = {}
    bm = bmesh.new()
    col_layer = bm.loops.layers.float_color.new("Col")  # (every layer made before any face)
    uv_layer = bm.loops.layers.uv.new("UV")

    def reed(i):
        return R - GROOVE * (i % 2)

    def reed_col(i):
        return pal["groove"] if i % 2 else pal["edge"]

    rim_top = COIN["top"]  # (the rim stays bright on the small icon too: the coin's edge reads as money)
    sides = {}
    for s in (-1, 1):
        def flat(y, s=s):
            return lambda x, z: s * y

        def fy(x, z, s=s):
            return field_y(x, z, s)
        sides[s] = [
            ring(M, lambda i: FIELD_R, fy, lambda i: pal["crease"]),
            ring(M, lambda i: RIM_IN - 0.007, flat(T - 0.011), lambda i: pal["edge"]),
            ring(M, lambda i: RIM_IN + 0.01, flat(T), lambda i: rim_top),
            ring(M, lambda i: R - 0.034, flat(T), lambda i: rim_top),
            ring(M, lambda i: R - 0.011, flat(T - 0.009), lambda i: pal["edge"]),
            ring(M * EDGE_K, reed, flat(T - 0.024), reed_col),
        ]
        rs = sides[s]
        for k in range(5):
            band(rs[k], rs[k + 1])
        # the field: a narrow dirty crease at the wall's foot, then the dish to the middle
        f1 = ring(M, lambda i: FIELD_R - 0.02, fy, lambda i: pal["field"])
        f2 = ring(M, lambda i: 0.27, fy, lambda i: pal["field"])
        f3 = ring(M, lambda i: 0.13, fy, lambda i: pal["field_mid"])
        band(rs[0], f1)
        band(f1, f2)
        band(f2, f3)
        c = v(0.0, field_y(0, 0, s), 0.0, pal["field_mid"])
        for i in range(M):
            face([f3[i], f3[(i + 1) % M], c])
    # the edge, reeded right across, flat so the grooves catch the light
    a, b = sides[-1][5], sides[1][5]
    for i in range(len(a)):
        j = (i + 1) % len(a)
        face([a[i], a[j], b[j], b[i]], smooth=False)

    # the face: Gust, struck with sloped, rounded sides; the crease dark at its foot
    cols = [pal["crease"], pal["wall"], pal["top"]]
    for k in range(3):
        prism([(gust(small, 1.0)[k], 0.0), (gust(small, 0.86)[k], 0.62), (gust(small, 0.66)[k], 1.0)], cols)
    # the back: the mark's star, large, in a ring of twelve square studs
    def s4(wk):
        return [(x * 1.25 * wk, y * 1.25 * wk) for x, y in star4(0.22, 0.06)]
    prism([(s4(1.0), 0.0), (s4(0.86), 0.62), (s4(0.68), 1.0)], cols, toward=1)
    for n in range(12):
        an = math.tau * n / 12 + math.pi / 12
        cx, cy = math.cos(an) * 0.3 / MARK_K, math.sin(an) * 0.3 / MARK_K

        def sq(q, an=an, cx=cx, cy=cy):
            return [(cx + math.cos(an + math.pi / 4 + h * math.pi / 2) * q,
                     cy + math.sin(an + math.pi / 4 + h * math.pi / 2) * q) for h in range(4)]
        prism([(sq(0.024 / MARK_K), 0.0), (sq(0.016 / MARK_K), 0.7)], [pal["crease"], pal["top"]], toward=1)

    # colours and UVs per corner: the wear textures laid flat across each face (seen from its own side), and round
    # the edge by angle
    for f in bm.faces:
        edge = not f.smooth
        for loop in f.loops:
            loop[col_layer] = vcol[loop.vert]
            x, y, z = loop.vert.co
            if edge:
                loop[uv_layer].uv = ((math.atan2(z, x) / math.tau) % 1.0 * 4.0 % 1.0, 0.5 + y * 2.0)
            else:
                loop[uv_layer].uv = ((x if y < 0 else -x) / (2 * R) + 0.5, z / (2 * R) + 0.5)

    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.triangulate(bm, faces=bm.faces)  # (a twisted quad's middle can lie under its own triangles)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)  # (consistent in each part; each then turned out by volume)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.color_attributes.active_color = me.color_attributes["Col"]
    me.color_attributes.render_color_index = me.color_attributes.find("Col")
    check(name, me)
    return ob


# ---------------------------------------------------------------- outward check, part by part

def parts_of(mesh):
    """Face index sets of each connected piece."""
    adj = {}
    for f in mesh.polygons:
        for e in f.edge_keys:
            adj.setdefault(e, []).append(f.index)
    seen = set()
    out = []
    for f in mesh.polygons:
        if f.index in seen:
            continue
        stack = [f.index]
        part = []
        seen.add(f.index)
        while stack:
            i = stack.pop()
            part.append(i)
            for e in mesh.polygons[i].edge_keys:
                for g in adj[e]:
                    if g not in seen:
                        seen.add(g)
                        stack.append(g)
        out.append(part)
    return out


def volume(mesh, part):
    vol = 0.0
    for i in part:
        p = mesh.polygons[i]
        vs = [mesh.vertices[k].co for k in p.vertices]
        for t in range(1, len(vs) - 1):
            vol += vs[0].dot(vs[t].cross(vs[t + 1])) / 6.0
    return vol


def flip(mesh, part):
    bmf = bmesh.new()
    bmf.from_mesh(mesh)
    bmf.faces.ensure_lookup_table()
    bmesh.ops.reverse_faces(bmf, faces=[bmf.faces[i] for i in part])
    bmf.to_mesh(mesh)
    bmf.free()


def inside_out(mesh, part):
    """Rays from every face's middle along its normal must leave the part's own skin an even number of times."""
    verts = [p.co.copy() for p in mesh.vertices]
    polys = [list(mesh.polygons[i].vertices) for i in part]
    tree = BVHTree.FromPolygons(verts, polys)
    bad = 0
    for i in part:
        p = mesh.polygons[i]
        if p.area < 1e-9:
            continue
        cur = p.center + p.normal * 1e-5
        hits = 0
        for _ in range(20):
            loc, _n, _i, _d = tree.ray_cast(cur, p.normal)
            if loc is None:
                break
            hits += 1
            cur = loc + p.normal * 1e-5
        if hits % 2 == 1:
            bad += 1
    return bad


def check(name, me):
    parts = parts_of(me)
    flipped = 0
    for part in parts:
        if volume(me, part) < 0.0:
            flip(me, part)
            flipped += 1
    me.update()
    parts = parts_of(me)
    bad = sum(inside_out(me, part) for part in parts)
    bmc = bmesh.new()
    bmc.from_mesh(me)
    open_edges = sum(1 for e in bmc.edges if not e.is_manifold)
    bmc.free()
    print("COIN %s: parts %d, flipped %d, inside-out faces %d, open edges %d, triangles %d"
          % (name, len(parts), flipped, bad, open_edges, len(me.polygons)))


# ---------------------------------------------------------------- wear: dents, scratches and dirt, baked once

def wear_maps():
    """A height field of dents, scratches and fine grain over a soft dirt mottle; its normal map and a colour
    multiplier (dirt in the dents, scratches rubbed bright). Seeded, so the same every build."""
    rng = np.random.default_rng(11)
    n = TEX
    h = np.zeros((n, n))
    scr = np.zeros((n, n))
    yy, xx = np.mgrid[0:n, 0:n]
    dents = np.zeros((n, n))
    for _ in range(22):
        cx, cy = rng.uniform(0, n, 2)
        rad = rng.uniform(2.0, 7.0)
        dx = (xx - cx + n / 2) % n - n / 2
        dy = (yy - cy + n / 2) % n - n / 2
        d = np.exp(-(dx * dx + dy * dy) / (rad * rad)) * rng.uniform(0.4, 1.0)
        dents = np.maximum(dents, d)
    h -= dents * 1.1
    for _ in range(70):
        x, y = rng.uniform(0, n, 2)
        ang = rng.uniform(0, math.tau)
        bend = rng.uniform(-0.02, 0.02)
        length = int(rng.uniform(8, 70))
        deep = rng.uniform(0.3, 1.0)
        for _s in range(length):
            ix, iy = int(x) % n, int(y) % n
            scr[iy, ix] = max(scr[iy, ix], deep)
            x += math.cos(ang)
            y += math.sin(ang)
            ang += bend
    # soften the scratches a touch (a 3-tap blur each way, wrapping)
    s2 = (np.roll(scr, 1, 0) + np.roll(scr, -1, 0) + scr * 2) / 4
    s2 = (np.roll(s2, 1, 1) + np.roll(s2, -1, 1) + s2 * 2) / 4
    h -= s2 * 0.9
    grain = rng.normal(0, 1, (n, n))
    for _ in range(2):
        grain = (np.roll(grain, 1, 0) + np.roll(grain, -1, 0) + np.roll(grain, 1, 1) + np.roll(grain, -1, 1) + grain) / 5
    h += grain * 0.25
    mott = rng.normal(0, 1, (n // 16, n // 16))
    mott = np.kron(mott, np.ones((16, 16)))
    for _ in range(10):
        mott = (np.roll(mott, 1, 0) + np.roll(mott, -1, 0) + np.roll(mott, 1, 1) + np.roll(mott, -1, 1) + mott) / 5
    mott /= max(1e-6, np.abs(mott).max())
    # normal map (tangent space, +y along v as Blender's pixel rows run)
    k = 1.4
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * k
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * k
    nz = 1.0 / np.sqrt(gx * gx + gy * gy + 1.0)
    nor = np.stack([-gx * nz * 0.5 + 0.5, -gy * nz * 0.5 + 0.5, nz * 0.5 + 0.5, np.ones((n, n))], -1)
    # colour multiplier: dirt in the dents and the mottle, scratches bright
    c = np.clip(0.93 + mott * 0.06 - dents * 0.3 + s2 * 0.12, 0.0, 1.0)
    col = np.stack([c, c * 0.985, c * 0.96, np.ones((n, n))], -1)
    out = []
    for nm, arr, data in (("coin_wear", col, False), ("coin_normal", nor, True)):
        img = bpy.data.images.new(nm, n, n)
        if data:
            img.colorspace_settings.name = "Non-Color"
        img.pixels.foreach_set(arr.astype(np.float32).ravel())
        img.filepath_raw = os.path.join(ART, nm + ".png")
        img.file_format = "PNG"
        img.save()
        out.append(img)
    return out


# ---------------------------------------------------------------- material, shading, save

coin = make("Coin")
small = make("CoinSmall", small=True)
wear_img, normal_img = wear_maps()

mat = bpy.data.materials.new("coin_gold")
mat.use_nodes = True
nt = mat.node_tree
bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
tex_c = nt.nodes.new("ShaderNodeTexImage")
tex_c.image = wear_img
tex_n = nt.nodes.new("ShaderNodeTexImage")
tex_n.image = normal_img
nmap = nt.nodes.new("ShaderNodeNormalMap")
nmap.inputs["Strength"].default_value = 0.55
nt.links.new(tex_c.outputs["Color"], bsdf.inputs["Base Color"])  # (the glb's COLOR_0 multiplies it in Godot)
nt.links.new(tex_n.outputs["Color"], nmap.inputs["Color"])
nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
bsdf.inputs["Metallic"].default_value = 0.85
bsdf.inputs["Roughness"].default_value = 0.45
for ob in (coin, small):
    ob.data.materials.append(mat)
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.scene.objects:
        o.select_set(o == ob)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
small.location.x = 1.5  # (beside the coin in the .blend; moved back for its render)

for o in bpy.context.scene.objects:
    o.select_set(o == coin)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "coin.glb"), use_selection=True, export_apply=True,
                          export_vertex_color="ACTIVE", export_all_vertex_colors=False)
coin.select_set(False)

# for Blender's own renders (the .blend and the icons) the vertex colours multiply the wear texture, as Godot does
vc = nt.nodes.new("ShaderNodeVertexColor")
vc.layer_name = "Col"
mix = nt.nodes.new("ShaderNodeMix")
mix.data_type = "RGBA"
mix.blend_type = "MULTIPLY"
mix.inputs["Factor"].default_value = 1.0
nt.links.new(vc.outputs["Color"], mix.inputs["A"])
nt.links.new(tex_c.outputs["Color"], mix.inputs["B"])
nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
wear_img.pack()
normal_img.pack()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "coin.blend"))

# ---------------------------------------------------------------- the icon: the model seen from the front
# Orthographic, transparent, the coin filling the picture. Lit from the top left like the UI's kit, with a warm fill,
# so the struck mark catches light on its upper-left slopes. Brighter and less mirror-like than the model's own gold
# (a flat picture has nothing round it to reflect). Not saved in the .blend.
sc = bpy.context.scene
try:
    sc.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    sc.render.engine = "BLENDER_EEVEE"
sc.render.film_transparent = True
sc.render.image_settings.color_mode = "RGBA"
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("icon_world")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (1.0, 0.88, 0.65, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.55
for d, e in [((-1.0, -1.6, 1.2), 3.4), ((1.2, -1.0, -0.8), 0.5)]:
    li = bpy.data.lights.new("icon_light", "SUN")
    li.energy = e
    lo = bpy.data.objects.new("icon_light", li)
    sc.collection.objects.link(lo)
    lo.rotation_euler = Vector(d).to_track_quat("Z", "Y").to_euler()
bsdf.inputs["Metallic"].default_value = 0.3
bsdf.inputs["Roughness"].default_value = 0.4
cam = bpy.data.cameras.new("icon_cam")
cam.type = "ORTHO"
cam.ortho_scale = 2 * R * 1.02
co = bpy.data.objects.new("icon_cam", cam)
sc.collection.objects.link(co)
sc.camera = co
co.location = (0, -3, 0)
co.rotation_euler = Vector((0, 1, 0)).to_track_quat("-Z", "Z").to_euler()
small.location.x = 0.0
for ob, file, px in [(coin, "coin.png", 256), (small, "coin_small.png", 64)]:
    for o in (coin, small):
        o.hide_render = o != ob
    sc.render.resolution_x = px * 2  # (worked at twice and filtered down)
    sc.render.resolution_y = px * 2
    sc.render.filepath = os.path.join(ICONS, "_big_" + file)
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(sc.render.filepath)
    img.scale(px, px)
    img.filepath_raw = os.path.join(ICONS, file)
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    os.replace(sc.render.filepath, os.path.join(ART, "_big_" + file))  # (the 2x render kept with the art)
print("COIN saved")
