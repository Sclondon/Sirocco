# The game's coin (the user, 2026-12-23: "The gold icon should have the sirocco logo on the coin, and we should make a
# model of the coin"). A thick, worn, heavy gold coin: raised rim, a reeded edge, Gust (the mark of the card back and
# the title) struck in relief on the face from the same sums as tools/bake_backs.gd mark_polys(1), not redrawn; on the
# back the mark's own four-pointed star, large, inside a ring of square studs (plain, from the same mark).
# Colour is in vertex colours (worn bright on what stands proud, darker gold in the field), one material.
#
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup --python tools/build_coin.py
#
# Saves art/coin/coin.blend and assets/models/coin/coin.glb (face toward Blender -Y, so Godot +Z: a camera on +Z
# looking down -Z sees the face). 1.8k triangles. Prints each closed part's outward check.
# Then renders the money icon from the model, seen from the front (Icon "coin"): assets/ui/coin/coin.png (256 px, for
# icons drawn 24 px and up) and coin_small.png (64 px, for 10-23 px), the small one from a second object kept in the
# .blend ("CoinSmall", not exported): the same coin with the mark struck bolder (arms 1.7x wide, a bigger star, no
# reeding), so the swirl still reads at 12 px. Shape and numbers Claude's.
import bpy
import bmesh
import math
import os
import random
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
T = 0.075        # half thickness at the rim
FIELD = 0.052    # the field's depth from the middle (the rim stands T - FIELD proud of it)
RIM_IN = 0.43    # rim's inner edge at its top
FIELD_R = 0.415  # where the rim's inner wall meets the field
M = 64           # points round
RELIEF = 0.018   # how far the struck mark stands off the field (just under the rim, so the coin lies flat)
MARK_K = 0.35    # the mark's reach on the face (its arms reach 1.0 in mark units)

def lin(r, g, b):  # (colours written as seen, sRGB; vertex colours are linear)
    return (r ** 2.2, g ** 2.2, b ** 2.2)


GOLD = lin(0.86, 0.63, 0.2)
FIELD_COL = lin(0.46, 0.3, 0.07)   # dirt and age in the low field
WORN = lin(1.0, 0.85, 0.46)        # rubbed bright where it stands proud
WALL = lin(0.66, 0.45, 0.12)


# ---------------------------------------------------------------- the mark (bake_backs.gd arm(), rot180(), star4())

def arm(r0, r1, a0, sweep, w0, n=36):
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        r = r0 + (r1 - r0) * t ** 0.85
        a = a0 + sweep * t
        d = (math.cos(a), math.sin(a))
        x = min(max(t / 0.14, 0.0), 1.0)
        grow = x * x * (3 - 2 * x) * 0.45 + 0.55
        w = w0 * grow * (1.0 - t) ** 0.75 * 0.5
        left.append((d[0] * (r + w), d[1] * (r + w)))
        right.append((d[0] * max(r - w, 0.0), d[1] * max(r - w, 0.0)))
    return left + right[::-1][1:]  # (the tip's two points are one)


def star4(r, inner):
    return [(math.cos(-math.pi / 2 + math.pi / 4 * i) * (r if i % 2 == 0 else inner),
             math.sin(-math.pi / 2 + math.pi / 4 * i) * (r if i % 2 == 0 else inner)) for i in range(8)]


def gust(bold=False):
    """mark_polys(1). Bold (the small icon only): the arms 1.7x as wide and the star bigger, the same layout."""
    a = arm(0.36, 1.0, math.pi * 0.02, math.pi * 1.42, 0.27 * (1.7 if bold else 1.0))
    return [a, [(-x, -y) for x, y in a], star4(0.3, 0.1) if bold else star4(0.22, 0.06)]


# ---------------------------------------------------------------- building

bpy.ops.wm.read_factory_settings(use_empty=True)
bm = None
col_layer = None


def jitter(c, k=0.05):
    j = 1.0 + (random.random() - 0.5) * k
    return (min(c[0] * j, 1.0), min(c[1] * j, 1.0), min(c[2] * j, 1.0), 1.0)


def face(verts, col):
    f = bm.faces.new(verts)
    for loop in f.loops:
        loop[col_layer] = jitter(col)
    return f


def v(x, y, z):
    return bm.verts.new((x, y, z))


def ring(r_of, y):
    """M points round at depth y (Blender Y: - is the face); r_of(i) the radius of point i. The coin lies in XZ."""
    out = []
    for i in range(M):
        a = math.tau * i / M
        r = r_of(i)
        out.append(v(math.cos(a) * r, y, math.sin(a) * r))
    return out


def prism(poly2, k, y_field, toward, height, sink=0.006):
    """A struck shape: the outline poly2 (mark units, x right, y DOWN as drawn) scaled by k, standing off the field
    at y_field by height toward -1 (the face, -Y) or +1 (the back). On the back the drawing is mirrored left-right
    so it reads the right way seen from behind."""
    pts = [((x if toward < 0 else -x) * k, -y * k) for x, y in poly2]  # (v = -y: drawn y-down)
    base_y = y_field - toward * sink
    top_y = y_field + toward * height
    bot = [v(px, base_y, pz) for px, pz in pts]
    top = [v(px, top_y, pz) for px, pz in pts]
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        face([bot[i], bot[j], top[j], top[i]], WALL)
    tris = tessellate_polygon([[Vector((px, pz, 0.0)) for px, pz in pts]])
    for t in tris:
        face([top[t[0]], top[t[1]], top[t[2]]], WORN)
        face([bot[t[2]], bot[t[1]], bot[t[0]]], WALL)


def make(name, small=False):
    global bm, col_layer
    random.seed(7)
    bm = bmesh.new()
    col_layer = bm.loops.layers.float_color.new("Col")

    def reed(i):
        return R * (1.0 - (0.0 if small else 0.022) * (i % 2))

    rings = [
        ring(lambda i: FIELD_R, -FIELD),
        ring(lambda i: RIM_IN, -T),
        ring(lambda i: R - 0.016, -T),
        ring(reed, -T + 0.016),
        ring(reed, T - 0.016),
        ring(lambda i: R - 0.016, T),
        ring(lambda i: RIM_IN, T),
        ring(lambda i: FIELD_R, FIELD),
    ]
    band_col = [WALL, WORN, GOLD, GOLD, GOLD, WORN, WALL]
    for k in range(len(rings) - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(M):
            j = (i + 1) % M
            face([a[i], a[j], b[j], b[i]], band_col[k])
    # the two fields: fans to a middle point
    cf = v(0.0, -FIELD, 0.0)
    cb = v(0.0, FIELD, 0.0)
    for i in range(M):
        j = (i + 1) % M
        face([cf, rings[0][j], rings[0][i]], FIELD_COL)
        face([cb, rings[-1][i], rings[-1][j]], FIELD_COL)
    for poly in gust(small):
        prism(poly, MARK_K * (1.08 if small else 1.0), -FIELD, -1, RELIEF)
    # the back: the mark's star, large, in a ring of twelve square studs
    prism(star4(0.22, 0.06), MARK_K * 1.25, FIELD, 1, RELIEF)
    for s in range(12):
        a = math.tau * s / 12 + math.pi / 12
        c = (math.cos(a) * 0.3 / MARK_K, math.sin(a) * 0.3 / MARK_K)
        q = 0.022 / MARK_K
        sq = [(c[0] + math.cos(a + math.pi / 4 + h * math.pi / 2) * q,
               c[1] + math.sin(a + math.pi / 4 + h * math.pi / 2) * q) for h in range(4)]
        prism(sq, MARK_K, FIELD, 1, RELIEF * 0.7)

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


# ---------------------------------------------------------------- material, shading, save

coin = make("Coin")
small = make("CoinSmall", small=True)

mat = bpy.data.materials.new("coin_gold")
mat.use_nodes = True
nt = mat.node_tree
bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
ca = nt.nodes.new("ShaderNodeVertexColor")
ca.layer_name = "Col"
nt.links.new(ca.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Metallic"].default_value = 0.85
bsdf.inputs["Roughness"].default_value = 0.48
for ob in (coin, small):
    ob.data.materials.append(mat)
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.scene.objects:
        o.select_set(o == ob)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(32))
small.location.x = 1.5  # (beside the coin in the .blend; moved back for its render)

for o in bpy.context.scene.objects:
    o.select_set(o == coin)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "coin.glb"), use_selection=True, export_apply=True,
                          export_vertex_color="ACTIVE", export_all_vertex_colors=False)
coin.select_set(False)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "coin.blend"))

# ---------------------------------------------------------------- the icon: the model seen from the front
# Orthographic, transparent, the coin filling the picture. Lit from the top left like the UI's kit, a warm fill, so
# the struck mark catches light on its upper-left walls and shades on the lower right. A brighter, less mirror-like
# gold than the model's own (a flat 2D picture has nothing round it to reflect). Not saved in the .blend.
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
w.node_tree.nodes["Background"].inputs[0].default_value = (1.0, 0.85, 0.6, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.4
for d, e in [((-1.0, -1.6, 1.2), 2.8), ((1.2, -1.0, -0.8), 0.35)]:
    li = bpy.data.lights.new("icon_light", "SUN")
    li.energy = e
    lo = bpy.data.objects.new("icon_light", li)
    sc.collection.objects.link(lo)
    lo.rotation_euler = Vector(d).to_track_quat("Z", "Y").to_euler()
bsdf.inputs["Metallic"].default_value = 0.35
bsdf.inputs["Roughness"].default_value = 0.42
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
    sc.render.resolution_x = px * 2  # (worked at twice and filtered down by the render's own filter)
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
