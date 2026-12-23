# Builds the goods models shown as holograms in the market: one small low-poly model per good, about 1 m tall,
# standing on its origin, in full colour. Colour lives in ONE painted palette texture shared by every good
# (assets/models/goods/goods_palette.png, 8x8 swatches with brush-like noise and a light-to-dark fall over each part); each
# part's UVs are laid into its colour's swatch. Exports assets/models/goods/<name>.glb (no texture inside; the game reads the palette) and saves
# the editable scene to art/goods/goods.blend (one collection per good). The game draws them with the shared
# hologram shader (shaders/hologram.gdshader), which reads this texture.
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b -P tools/build_goods.py
#   ... -P tools/build_goods.py -- --look <dir>   also renders each from four sides (backfaces culled) to <dir>
import bpy, bmesh, math, os, random, sys
from mathutils import Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "goods")
ART = os.path.join(ROOT, "art", "goods")
BLEND = os.path.join(ART, "goods.blend")
PALETTE = os.path.join(OUT, "goods_palette.png")
SEG = 16
TEX = 256
GRID = 8  # swatches per side
SW = TEX // GRID

_colours = []  # swatch colours in order


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(col):
    """A stand-in material that only carries the part's colour until the palette is painted."""
    key = "c_%.3f_%.3f_%.3f" % col
    m = bpy.data.materials.get(key)
    if m is None:
        m = bpy.data.materials.new(key)
        m.diffuse_color = (*col, 1)
        _colours.append(col)
    return m


def new_obj(name, me, m):
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(m)
    return ob


def lathe(name, prof, col, seg=SEG, cap_bottom=True, cap_top=False):
    """A turned shape from (radius, height) points, bottom to top, faces outward."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rings = []
    for r, z in prof:
        rings.append([bm.verts.new((r * math.cos(2 * math.pi * i / seg), r * math.sin(2 * math.pi * i / seg), z))
                      for i in range(seg)])
    for k in range(len(rings) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    if cap_bottom and prof[0][0] > 0:
        bm.faces.new(list(reversed(rings[0])))
    if cap_top and prof[-1][0] > 0:
        bm.faces.new(rings[-1])
    bm.to_mesh(me)
    bm.free()
    ob = new_obj(name, me, mat(col))
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def prim(kind, col, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), smooth=False, **kw):
    getattr(bpy.ops.mesh, "primitive_%s_add" % kind)(location=loc, rotation=rot, **kw)
    ob = bpy.context.active_object
    ob.scale = scale
    ob.data.materials.append(mat(col))
    if smooth:
        bpy.ops.object.shade_smooth()
    return ob


def bevel(ob, w=0.03, seg=2):
    b = ob.modifiers.new("bev", "BEVEL")
    b.width = w
    b.segments = seg
    return ob


def rock(col, loc, s, seed, subdiv=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdiv, location=loc)
    ob = bpy.context.active_object
    ob.scale = s
    r = random.Random(seed)
    for v in ob.data.vertices:
        v.co *= 0.82 + 0.3 * r.random()
    ob.data.materials.append(mat(col))
    return ob


# ---- the goods (names match Data.GOODS, lower case) ----

CLAY = (0.78, 0.55, 0.36)
GLAZE = (0.16, 0.42, 0.78)
WATER = (0.45, 0.78, 1.0)


def water():
    lathe("jar", [(0.26, 0.0), (0.34, 0.06), (0.4, 0.25), (0.4, 0.42), (0.32, 0.6), (0.17, 0.74), (0.14, 0.86),
                  (0.19, 0.95), (0.16, 0.97)], CLAY)
    lathe("band", [(0.405, 0.27), (0.415, 0.3), (0.415, 0.4), (0.405, 0.43)], GLAZE, cap_bottom=False)
    lathe("neckband", [(0.15, 0.8), (0.16, 0.81), (0.16, 0.86), (0.15, 0.87)], GLAZE, cap_bottom=False)
    prim("torus", CLAY, (-0.36, 0, 0.6), (1, 1, 1), (math.pi / 2, 0, 0), major_radius=0.15, minor_radius=0.035,
         major_segments=12, minor_segments=6, smooth=True)
    lathe("surface", [(0.14, 0.93), (0.0, 0.935)], WATER, cap_bottom=False)
    for x, z, s in [(0.24, 0.84, 0.045), (0.36, 0.64, 0.04)]:
        prim("ico_sphere", WATER, (x, -0.12, z), (s, s, s * 1.5), subdivisions=1, smooth=True)


def spice():
    wood = (0.5, 0.29, 0.15)
    red = (0.88, 0.32, 0.06)
    yellow = (0.95, 0.72, 0.12)
    lathe("bowl", [(0.22, 0.0), (0.38, 0.06), (0.5, 0.2), (0.52, 0.28)], wood)
    lathe("mound", [(0.5, 0.26), (0.4, 0.38), (0.22, 0.5), (0.0, 0.55)], red, cap_bottom=False)
    for x, y, c in [(0.55, -0.3, red), (0.42, -0.5, yellow), (0.66, -0.05, yellow)]:
        prim("uv_sphere", c, (x, y, 0.02), (0.12, 0.12, 0.04), segments=8, ring_count=4, smooth=True)
    prim("cone", (0.35, 0.18, 0.08), (-0.1, -0.18, 0.54), (0.09, 0.09, 0.025), vertices=8)


def ore():
    stone = (0.46, 0.43, 0.42)
    dark = (0.32, 0.3, 0.31)
    gold = (0.98, 0.76, 0.28)
    rock(stone, (0, 0, 0.3), (0.38, 0.33, 0.3), 1)
    rock(dark, (0.36, -0.2, 0.18), (0.24, 0.22, 0.18), 2)
    rock(stone, (-0.32, -0.25, 0.17), (0.22, 0.2, 0.17), 3)
    rock(dark, (0.08, 0.28, 0.5), (0.2, 0.18, 0.18), 4)
    for i, loc in enumerate([(0.12, -0.3, 0.38), (-0.18, -0.26, 0.48), (0.3, -0.36, 0.26), (-0.4, -0.38, 0.22),
                             (0.0, -0.2, 0.6)]):
        rock(gold, loc, (0.06, 0.05, 0.05), 20 + i, subdiv=1)


def silk():
    cols = [(0.82, 0.22, 0.52), (0.98, 0.7, 0.82), (0.45, 0.2, 0.62)]
    for i, c in enumerate(cols):
        bevel(prim("cube", c, (0.03 * i, -0.02 * i, 0.07 + 0.14 * i), (0.48 - 0.03 * i, 0.32, 0.065),
                   (0, 0, 0.08 * i - 0.08)), 0.05)
    prim("cube", (0.95, 0.75, 0.25), (0.08, -0.03, 0.24), (0.05, 0.35, 0.22))
    prim("cylinder", cols[0], (0.32, -0.36, 0.15), (0.16, 0.025, 0.15), (0.3, 0, 0.2), vertices=12)


def parts():
    steel = (0.62, 0.66, 0.7)
    brass = (0.86, 0.62, 0.26)
    rust = (0.55, 0.3, 0.18)
    prim("cylinder", steel, (0, 0, 0.5), (0.36, 0.36, 0.08), (math.pi / 2, 0, 0), vertices=24)
    for i in range(10):
        a = 2 * math.pi * i / 10
        prim("cube", steel, (0.42 * math.cos(a), 0, 0.5 + 0.42 * math.sin(a)), (0.07, 0.08, 0.06), (0, -a, 0))
    prim("cylinder", brass, (0, -0.1, 0.5), (0.14, 0.14, 0.05), (math.pi / 2, 0, 0), vertices=6)
    prim("cylinder", rust, (0, 0, 0.04), (0.2, 0.2, 0.04), vertices=12)
    prim("cube", rust, (0, 0, 0.12), (0.05, 0.05, 0.1))


def glass():
    teal = (0.42, 0.92, 0.88)
    pale = (0.75, 1.0, 0.96)
    base = (0.4, 0.36, 0.42)
    for loc, s, r, c in [((0, 0, 0.0), (0.16, 0.16, 0.42), (0, 0, 0), teal),
                         ((0.2, -0.12, 0.0), (0.11, 0.11, 0.28), (0.0, 0.4, 0.3), pale),
                         ((-0.2, -0.1, 0.0), (0.1, 0.1, 0.25), (0.0, -0.45, -0.3), teal)]:
        cyl = prim("cylinder", c, loc, s, r, vertices=6)
        bpy.context.view_layer.update()
        up = (cyl.matrix_world.to_3x3() @ Vector((0, 0, 1))).normalized()
        cyl.location = Vector(loc) + up * s[2] + Vector((0, 0, 0.05))
        tip = prim("cone", c, (0, 0, 0), (s[0], s[1], s[0] * 1.6), r, vertices=6)
        tip.location = cyl.location + up * (s[2] + s[0] * 1.6)
    rock(base, (0, 0, 0.02), (0.45, 0.35, 0.08), 11)


def relics():
    gold = (1.0, 0.76, 0.3)
    ruby = (0.85, 0.08, 0.14)
    lathe("cup", [(0.0, 0.0), (0.26, 0.0), (0.27, 0.04), (0.1, 0.09), (0.05, 0.2), (0.05, 0.36), (0.1, 0.42),
                  (0.27, 0.52), (0.33, 0.72), (0.34, 0.8)], gold, cap_bottom=False, cap_top=True)
    prim("torus", gold, (0, 0, 0.36), (1, 1, 1), major_radius=0.08, minor_radius=0.025, major_segments=12,
         minor_segments=6, smooth=True)
    prim("ico_sphere", ruby, (0, -0.33, 0.64), (0.06, 0.04, 0.06), subdivisions=1)
    prim("ico_sphere", (0.2, 0.55, 0.9), (0.26, -0.22, 0.66), (0.04, 0.03, 0.04), subdivisions=1)
    prim("ico_sphere", (0.2, 0.75, 0.4), (-0.26, -0.22, 0.66), (0.04, 0.03, 0.04), subdivisions=1)


def crate():
    wood = (0.74, 0.52, 0.3)
    plank = (0.48, 0.3, 0.16)
    bevel(prim("cube", wood, (0, 0, 0.35), (0.35, 0.35, 0.35)))
    for x in (-1, 1):
        for y in (-1, 1):
            prim("cube", plank, (0.34 * x, 0.34 * y, 0.35), (0.04, 0.04, 0.36))


GOODS = {"water": water, "spice": spice, "ore": ore, "silk": silk, "parts": parts, "glass": glass,
         "relics": relics, "crate": crate}


def fix_normals(obs):
    """Closed parts get their normals made consistent outward; prints any part with faces still pointing in."""
    bad = 0
    for ob in obs:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        boundary = any(e.is_boundary for e in bm.edges)
        if not boundary:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if boundary:
            # open turned shapes: faces should point away from the vertical axis through the part
            c = sum((v.co for v in bm.verts), Vector()) / max(1, len(bm.verts))
            inward = 0
            for f in bm.faces:
                d = f.calc_center_median() - c
                d.z = 0.0
                if d.length > 1e-4 and abs(f.normal.z) < 0.9 and d.dot(f.normal) < 0:
                    inward += 1
            bad_part = inward > len(bm.faces) * 0.25
        else:
            # closed: the signed volume is negative if the shell is inside out
            vol = 0.0
            for f in bm.faces:
                vs = [v.co for v in f.verts]
                for i in range(1, len(vs) - 1):
                    vol += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
            bad_part = vol < 0
            inward = -1
        bm.to_mesh(ob.data)
        bm.free()
        if bad_part:
            bad += 1
            print("WINDING? %s (inward faces %d of %d)" % (ob.name, inward, len(ob.data.polygons)))
    return bad


def swatch_uvs(ob):
    """Lays the part's UVs into its colour's swatch: u round the part, v up it (light at the top)."""
    col = tuple(round(c, 3) for c in ob.data.materials[0].diffuse_color[:3])
    idx = next(i for i, c in enumerate(_colours) if tuple(round(x, 3) for x in c) == col)
    sx, sy = idx % GRID, idx // GRID
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv = me.uv_layers.active.data
    zs = [v.co.z for v in me.vertices]
    z0, z1 = min(zs), max(zs)
    pad = 2.0 / TEX
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            u = (math.atan2(co.y, co.x) / (2 * math.pi) + 0.5)
            v = (co.z - z0) / max(1e-4, z1 - z0)
            uv[li].uv = ((sx + pad * GRID + u * (1 - 2 * pad * GRID)) / GRID,
                         1.0 - (sy + pad * GRID + (1 - v) * (1 - 2 * pad * GRID)) / GRID)


def paint_palette():
    """Each swatch: the colour, lit toward the top, with soft brush-stroke noise and a few flecks."""
    img = bpy.data.images.new("goods_palette", TEX, TEX, alpha=False)
    px = [0.0] * (TEX * TEX * 4)
    for idx in range(GRID * GRID):
        col = _colours[idx] if idx < len(_colours) else (0.5, 0.5, 0.5)
        sx, sy = idx % GRID, idx // GRID
        for y in range(SW):
            for x in range(SW):
                gx, gy = sx * SW + x, TEX - 1 - (sy * SW + y)
                v = 1.0 - y / (SW - 1)  # 1 at the swatch top (part's top)
                n = noise.noise(Vector((gx * 0.18, gy * 0.05, idx * 3.1)))
                n2 = noise.noise(Vector((gx * 0.6, gy * 0.6, idx * 1.7)))
                light = 0.72 + 0.45 * v + 0.16 * n + 0.06 * n2
                o = (gy * TEX + gx) * 4
                for c in range(3):
                    px[o + c] = max(0.0, min(1.0, col[c] * light))
                px[o + 3] = 1.0
    img.pixels = px
    img.filepath_raw = PALETTE
    img.file_format = "PNG"
    img.save()
    return img


def palette_material(img):
    m = bpy.data.materials.new("goods_palette")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.6
    return m


def look(name, out_dir):
    """Four views (front, left, back, right), backfaces culled, so an inside-out part shows as a hole."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.show_backface_culling = True
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x = 256
    sc.render.resolution_y = 256
    cam = bpy.data.objects.get("lookcam") or bpy.data.objects.new("lookcam", bpy.data.cameras.new("lookcam"))
    if cam.name not in sc.collection.objects:
        sc.collection.objects.link(cam)
    sc.camera = cam
    t = Vector((0, 0, 0.4))
    for k, a in enumerate([-90, 180, 90, 0]):
        r = math.radians(a)
        cam.location = t + Vector((3.2 * math.cos(r), 3.2 * math.sin(r), 1.4))
        cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out_dir, "%s_%d.png" % (name, k))
        bpy.ops.render.render(write_still=True)
    sc.collection.objects.unlink(cam)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    look_dir = argv[argv.index("--look") + 1] if "--look" in argv else ""
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(ART, exist_ok=True)
    reset()
    sc = bpy.context.scene
    groups = {}
    bad = 0
    for name, build in GOODS.items():
        before = set(sc.collection.objects)
        build()
        obs = [o for o in sc.collection.objects if o not in before]
        # bake transforms and modifiers into the mesh, so UVs and normals are worked out on the final shape
        bpy.ops.object.select_all(action="DESELECT")
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        bpy.ops.object.convert(target="MESH")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        bad += fix_normals(obs)
        col = bpy.data.collections.new(name)
        sc.collection.children.link(col)
        for o in obs:
            sc.collection.objects.unlink(o)
            col.objects.link(o)
        groups[name] = obs
    img = paint_palette()
    pm = palette_material(img)
    for name, obs in groups.items():
        for o in obs:
            swatch_uvs(o)
            o.data.materials.clear()
            o.data.materials.append(pm)
    for name, obs in groups.items():
        for c in bpy.context.view_layer.layer_collection.children:
            c.exclude = c.name != name
        bpy.ops.object.select_all(action="DESELECT")
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True,
                                  export_apply=True, export_yup=True, export_image_format="NONE")
        tris = sum(len(p.vertices) - 2 for o in obs for p in o.data.polygons)
        print("GOOD %s parts %d tris ~%d" % (name, len(obs), tris))
        if look_dir:
            os.makedirs(look_dir, exist_ok=True)
            look(name, look_dir)
    for c in bpy.context.view_layer.layer_collection.children:
        c.exclude = False
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("GOODS DONE colours %d, winding warnings %d" % (len(_colours), bad))


main()
