# Paints and exports a ship built with tools/ship_parts.py (after tools/bake_drifter.py, whose way this is): the
# starboard half and the centre share one 1024 colour map, a 512 normal map and a 256 glow map (port is the mirror).
# Per-texel place, part, role, bevel and soft occlusion are baked with Cycles, then painted in numpy: plates with thin
# dark seams traced from the sheet (in its pixels), pale worn bevels, grime. No painted light. Exports
#   assets/models/ships/<name>.glb      the ship in parts, for the hull you fly and the viewer
#   assets/models/ships/<name>_far.glb  the same ship as one mesh, for ships other than yours (1 draw, the same maps:
#                                       its material is set in the game to the parts version's)
# A ship's own script (bake_mantle.py ...) gives a table and calls run():
#   name, art (folder), blend, base (sRGB of the hull colour), gun (sRGB of the dark parts), half (parts that are the
#   mirror's source end in _R), seams [(mask fn, plane, lines)], plates [(mask fn, plane, (a0, a1, b0, b1), kind)],
#   glow(ctx) -> emission picture, cull (names to drop hidden faces of), small {prefix: texture share}, look(ctx, img)
#   for a last touch; for a ship made of copies (bake_corith.py): prep(parts) before the layout, planes(ctx) -> more planes for
#   the lines, copies(stage, parts) makes the rest of the ship ("ao": loose, names ending in _L; "ship": for good); far False: no one-mesh version. ctx has s, u, z, nx, ny, nz, rid, obj, ao, on, is_obj, fbm, col.
# Also: gloss ((part names), metallic, roughness), emission (strength of the glow), unroll(parts, uv per metre) to lay some faces out by hand, jpeg (quality of the maps in the .glb; without it Blender's 75), grain (how strong the fine bump is), far_small (metres: smaller loose bits are left off <name>_far.glb), ctx.x and
# ctx.sx (place across and normal with their sides, for parts that are not mirrored).
# For ships whose parts repeat (Rusk, Solenne, Ossuren): an object with the property copy_of (another part's name) is one more of that
# part, turned or grown by its own transform: painted once, one mesh in the file. And: edges (metres: bakes c.edge, 1 along
# outward edges, and c.crev, 1 in crevices), cull_with (names: parts that never move, faces they hide from each other go),
# drop(name, middle, normal, role) -> True to leave a face out, island_k(middle, normal) -> a face's share of the layout.
# And: far_cull (True leaves out of the one-mesh version what is hidden at rest), far_ratio (the share of its triangles it keeps), uv_angle
# (how far a piece of the layout may bend, degrees; more: fewer pieces, fewer split points, a smaller file); look may also cut into
# ctx.height (metres, for the normal map).
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import ship_parts as sp

ROOT = os.path.dirname(TOOLS)
SHIPS = os.path.join(ROOT, "assets", "models", "ships")
N = 2048          # painted at this, saved at half


def col(r, g, b):
    return np.array([r, g, b], np.float32)


def rect(a, b, c, d):
    return [(a, c), (b, c), (b, d), (a, d), (a, c)]


def cull(ob, others=()):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    tb = bmesh.new()
    tb.from_mesh(ob.data)
    for o in others:                      # (they stand where ob does, unturned)
        k = len(tb.verts)
        tb.from_mesh(o.data)
        tb.verts.ensure_lookup_table()
        for v in tb.verts[k:]:
            v.co += o.location - ob.location
    tree = BVHTree.FromBMesh(tb)
    tb.free()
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
        vs = [v.co for v in f.verts]
        pts = [c]
        for i in range(1, len(vs) - 1):       # (spread over the face: a floor behind bars shows only here and there)
            for j in range(9):
                a, b = ((j * 0.7549 + 0.17) % 1.0), ((j * 0.5698 + 0.41) % 1.0)
                if a + b > 1:
                    a, b = 1 - a, 1 - b
                pts.append(vs[0] + (vs[i] - vs[0]) * (a * 0.96 + 0.01) + (vs[i + 1] - vs[0]) * (b * 0.96 + 0.01))
        pts += [c.lerp(v.co, 0.93) for v in f.verts] + [c.lerp((l.vert.co + l.link_loop_next.vert.co) / 2, 0.9) for l in f.loops]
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


def drop_small(o, size, keep):
    """Loose bodies whose longest side is under `size` metres go."""
    if o.name.lower().startswith(tuple(keep)) if keep else False:
        return 0
    bm = bmesh.new()
    bm.from_mesh(o.data)
    left, kill = set(bm.faces), []
    at = {}
    for f in bm.faces:                    # (split edges count as joined: bodies are found by place)
        for v in f.verts:
            at.setdefault(tuple(round(x, 4) for x in v.co), []).append(f)
    while left:
        st = [left.pop()]
        piece = list(st)
        while st:
            for v in st.pop().verts:
                for g in at[tuple(round(x, 4) for x in v.co)]:
                    if g in left:
                        left.discard(g)
                        st.append(g)
                        piece.append(g)
        vs = [v.co for f in piece for v in f.verts]
        if max(max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3)) < size:
            kill += piece
    n = sum(len(f.verts) - 2 for f in kill)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    return n


def cull_far(ob):
    """cull() for the joined, painted ship: the corners' own normals kept as they are."""
    me = ob.data
    ns = [[tuple(me.corner_normals[li].vector) for li in p.loop_indices] for p in me.polygons]
    a = me.attributes.new("was", "INT", "FACE")
    a.data.foreach_set("value", list(range(len(me.polygons))))
    n = cull(ob)
    me = ob.data
    was = [0] * len(me.polygons)
    me.attributes["was"].data.foreach_get("value", was)
    out = [None] * len(me.loops)
    for p in me.polygons:
        for li, q in zip(p.loop_indices, ns[was[p.index]]):
            out[li] = q
    me.normals_split_custom_set(out)
    me.attributes.remove(me.attributes["was"])
    print("CULL far", n, "left", sum(len(p.vertices) - 2 for p in me.polygons))


def thin_far(ob, ratio):
    """The one-mesh version with this share of its triangles, the shading taken over from the full one."""
    full = ob.copy()
    full.data = ob.data.copy()
    sp.link(full)
    m = ob.modifiers.new("thin", "DECIMATE")
    m.ratio = ratio
    t = ob.modifiers.new("shade", "DATA_TRANSFER")
    t.object = full
    t.use_loop_data = True
    t.data_types_loops = {"CUSTOM_NORMAL"}
    t.loop_mapping = "POLYINTERP_LNORPROJ"
    for q in (m.name, t.name):
        bpy.ops.object.modifier_apply(modifier=q)
    bpy.data.objects.remove(full)
    # (taken over corner by corner they differ by a hair, and every corner would be a point of its own in the file)
    me = ob.data
    at = {}
    for p in me.polygons:
        for li in p.loop_indices:
            at.setdefault(me.loops[li].vertex_index, []).append((li, me.corner_normals[li].vector.copy()))
    out = [None] * len(me.loops)
    for ls in at.values():
        for li, n in ls:
            out[li] = tuple(sum((q for _, q in ls if q.dot(n) > 0.94), Vector()).normalized())
    me.normals_split_custom_set(out)
    print("THIN far", sum(len(p.vertices) - 2 for p in ob.data.polygons))


def segdist(px, py, line):
    d = np.full(px.shape, 1e9, np.float32)
    for (x0, y0), (x1, y1) in zip(line[:-1], line[1:]):
        dx, dy = x1 - x0, y1 - y0
        t = np.clip(((px - x0) * dx + (py - y0) * dy) / (dx * dx + dy * dy + 1e-9), 0, 1)
        d = np.minimum(d, np.hypot(px - x0 - t * dx, py - y0 - t * dy))
    return d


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
    im.filepath_raw = os.path.join(ART[0], name + ".png")
    im.file_format = "PNG"
    im.save()
    return im


ART = [""]


def scale_islands(o, k, role_k, island_k=None):
    """Each piece of the layout scaled by the part's share and by what it is mostly made of (dark recesses need less)."""
    uv = o.data.uv_layers[0].data
    at = {}
    up = list(range(len(o.data.polygons)))

    def find(i):
        while up[i] != i:
            up[i] = up[up[i]]
            i = up[i]
        return i
    for p in o.data.polygons:
        for li in p.loop_indices:
            key = (o.data.loops[li].vertex_index, round(uv[li].uv.x, 5), round(uv[li].uv.y, 5))
            if key in at:
                up[find(p.index)] = find(at[key])
            else:
                at[key] = p.index
    area = {}
    for p in o.data.polygons:
        r = o.data.materials[p.material_index].name.replace("edge_", "")
        area.setdefault(find(p.index), {}).setdefault(r, 0.0)
        area[find(p.index)][r] += p.area
    own = {}
    for p in o.data.polygons if island_k else ():
        a = own.setdefault(find(p.index), [0.0, 0.0])
        a[0] += p.area * island_k(o.location + p.center, p.normal)
        a[1] += p.area
    for p in o.data.polygons:
        a = area[find(p.index)]
        kk = k * role_k.get(max(a, key=a.get), 1.0) * (own[find(p.index)][0] / own[find(p.index)][1] if own and own[find(p.index)][1] > 1e-9 else 1.0)
        for li in p.loop_indices:
            uv[li].uv = uv[li].uv * kk


class Ctx:
    pass


def run(T):
    name = T["name"]
    ART[0] = T["art"]
    sc = bpy.context.scene
    K, S0, Z0 = sp.K, sp.S0, sp.Z0
    copies = [(o.name, o["copy_of"], o.matrix_world.copy()) for o in sc.objects if o.get("copy_of")]
    for n, src, w in copies:
        bpy.data.objects.remove(bpy.data.objects[n])
    many = {n for n, src, w in copies}

    def again(parent=None):
        """The copies, each the same mesh as its source."""
        out = []
        for n, src, w in copies:
            c = sp.link(bpy.data.objects.new(n, bpy.data.objects[src].data))
            c.parent = parent
            c.matrix_world = w
            out.append(c)
        return out
    for o in list(sc.objects):
        if o.name.endswith("_L"):
            bpy.data.objects.remove(o)
    parts = sorted([o for o in sc.objects if o.type == "MESH"], key=lambda o: o.name)
    for o in parts:
        if o.name in T["cull"]:
            still = T.get("cull_with", ())
            print("CULL", o.name, cull(o, [q for q in parts if q.name in still and q is not o] if o.name in still else ()))
            sp.face_normals(o)
        if "drop" in T:
            bm = bmesh.new()
            bm.from_mesh(o.data)
            kill = [f for f in bm.faces if T["drop"](o.name, o.location + f.calc_center_median(), f.normal, o.data.materials[f.material_index].name)]
            bmesh.ops.delete(bm, geom=kill, context="FACES")
            bm.to_mesh(o.data)
            bm.free()
            if kill:
                print("DROP", o.name, len(kill))
                sp.face_normals(o)

    if "prep" in T:
        T["prep"](parts)

    # a part across the centre line, the same both sides: one half is laid out and painted, then mirrored back
    halves = [o for o in parts if o.name in T.get("sym", ())]
    for o in halves:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        x0 = -o.location.x
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=Vector((x0, 0, 0)), plane_no=Vector((1, 0, 0)), clear_inner=True)
        bm.to_mesh(o.data)
        bm.free()
        sp.face_normals(o)

    def whole():
        """The missing halves, as loose objects."""
        out = []
        for o in halves:
            c = o.copy()
            c.name = o.name + "_half_L"
            c.data = sp.mirrored_mesh(o.data, c.name)
            c.location.x = -o.location.x
            sp.link(c)
            out.append(c)
        return out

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
    bpy.ops.uv.smart_project(angle_limit=math.radians(T.get("uv_angle", 42)), island_margin=0.0, area_weight=0.6, correct_aspect=False, scale_to_bounds=False)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    if "unroll" in T:                    # the ship's own layout for some faces, at the scale of the rest
        a = b = 0.0
        for o in parts:
            uv = o.data.uv_layers[0].data
            for p in o.data.polygons:
                q = [uv[i].uv for i in p.loop_indices]
                a += abs(sum(q[i].x * q[(i + 1) % len(q)].y - q[(i + 1) % len(q)].x * q[i].y for i in range(len(q)))) / 2
                b += p.area
        T["unroll"](parts, math.sqrt(a / b))
    for o in parts:
        k = 1.0
        for pre, v in T.get("small", {}).items():
            if o.name.startswith(pre):
                k = v
        role_k = T.get("role_small", {})
        scale_islands(o, k, role_k, T.get("island_k"))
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
    for i, o in enumerate(parts):
        o.pass_index = i + 1
    bpy.context.view_layer.update()

    # (SHIP_CACHE=<folder> in the environment keeps these pictures there: painting the same shape again skips the baking)
    keep = os.environ.get("SHIP_CACHE")
    if keep:
        import hashlib
        hh = hashlib.md5(str((T.get("ao"), T.get("edges"), [m.name for m in bpy.data.materials])).encode())
        for o in parts:
            a = np.zeros(len(o.data.loops) * 2, np.float32)
            o.data.uv_layers[0].data.foreach_get("uv", a)
            b = np.zeros(len(o.data.vertices) * 3, np.float32)
            o.data.vertices.foreach_get("co", b)
            hh.update(np.round(a, 4).tobytes() + np.round(b, 4).tobytes())

    def bake(kind, samples=1):
        f = os.path.join(keep, "%s_%s_%s.npy" % (name, hh.hexdigest()[:10], kind)) if keep else ""
        if keep and os.path.exists(f):
            return np.load(f)
        img = bpy.data.images.new("b_" + kind, N, N, alpha=True, float_buffer=True)
        img.colorspace_settings.name = "Non-Color"
        img.generated_color = (0, 0, 0, 0)
        img.pixels.foreach_set(np.zeros(N * N * 4, np.float32))
        for idx, m in enumerate(bpy.data.materials):
            if m.name not in sp.ROLES:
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
                c.inputs[0].default_value = sp.ROLES.index(m.name) + 1
                nt.links.new(inf.outputs["Object Index"], c.inputs[1])
                nt.links.new(g.outputs["Random Per Island"], c.inputs[2])
                nt.links.new(c.outputs[0], em.inputs[0])
            elif kind == "ao":
                a = nt.nodes.new("ShaderNodeAmbientOcclusion")
                a.samples = 32
                a.inputs["Distance"].default_value = T.get("ao", 0.45)
                nt.links.new(a.outputs["AO"], em.inputs[0])
            elif kind in ("edge", "crev"):
                a = nt.nodes.new("ShaderNodeAmbientOcclusion")
                a.samples = 32
                a.inside = kind == "edge"
                a.only_local = kind == "edge"
                a.inputs["Distance"].default_value = T["edges"]
                nt.links.new(a.outputs["AO"], em.inputs[0])
        sc.cycles.samples = samples
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.bake(type="EMIT", margin=0, use_clear=False)
        a = np.zeros(N * N * 4, np.float32)
        img.pixels.foreach_get(a)
        a = a.reshape(N, N, 4)[::-1]        # rows top down
        if keep:
            np.save(f, a)
        return a


    pos, nor, ids = bake("pos"), bake("nor"), bake("id")
    # (occlusion with the port side there too)
    for o in [o for o in parts if o.name.endswith("_R") and (o.parent is None or o.parent.type != "MESH")]:
        sp.mirror_tree(o)
    whole()
    if "copies" in T:
        T["copies"]("ao", parts)
    for o in again():
        o.hide_select = True
    ao = bake("ao", 8)[:, :, 0]
    edge = crev = np.zeros((N, N), np.float32)
    if "edges" in T:
        edge, crev = (np.clip((1 - bake(k, 8)[:, :, 0]) * 2.2, 0, 1) for k in ("edge", "crev"))
    for n in many:
        bpy.data.objects.remove(bpy.data.objects[n])
    for o in list(sc.objects):
        if o.name.endswith("_L"):
            bpy.data.objects.remove(o)

    rid = np.rint(ids[:, :, 0]).astype(int) - 1
    on = rid >= 0
    obj = np.rint(ids[:, :, 1]).astype(int)
    isl = ids[:, :, 2]
    names = {i + 1: o.name for i, o in enumerate(parts)}
    s = S0 - pos[:, :, 1] / K
    u = np.abs(pos[:, :, 0] / K)
    z = Z0 - pos[:, :, 2] / K
    c = Ctx()
    c.s, c.u, c.z, c.rid, c.obj, c.ao, c.on, c.isl, c.col = s, u, z, rid, obj, ao, on, isl, col
    c.edge, c.crev = edge, crev
    c.nx, c.ny, c.nz = np.abs(nor[:, :, 0]), nor[:, :, 1], nor[:, :, 2]
    c.x, c.sx = pos[:, :, 0] / K, nor[:, :, 0]      # (with their sides, for parts that are not mirrored)
    c.up, c.down, c.belt = c.nz > 0.25, c.nz < -0.25, (np.abs(c.nz) <= 0.25) & (c.nx > 0.4)
    c.tan = np.isin(rid, [0, 6])
    c.dark = np.isin(rid, [1, 5, 7, 8])

    def is_obj(*pre):
        m = np.zeros((N, N), bool)
        for i, n in names.items():
            if n.startswith(pre):
                m |= obj == i
        return m
    c.is_obj = is_obj
    c.pos, c.nor = pos, nor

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


    c.fbm = fbm
    c.vnoise = vnoise
    plane = {"su": (s, u), "sz": (s, z), "uz": (u, z)}
    if "planes" in T:
        plane.update(T["planes"](c))
    KS = T.get("line", 1.0)      # how wide a seam is, in the Drifter's sheet pixels
    seam = np.zeros((N, N), np.float32)
    rimlit = np.zeros((N, N), np.float32)
    height = np.zeros((N, N), np.float32)
    for fn, pl, lines in T["seams"]:
        a, b = plane[pl]
        idx = np.nonzero(fn(c) & on)
        if len(idx[0]) == 0:
            print("EMPTY seam group", pl, lines[0])
            continue
        pa, pb = a[idx], b[idx]
        d = np.full(pa.shape, 1e9, np.float32)
        for l in lines:
            d = np.minimum(d, segdist(pa, pb, l))
        d = d / KS
        seam[idx] = np.maximum(seam[idx], np.clip(1.35 - d / 0.56, 0, 1))
        rimlit[idx] = np.maximum(rimlit[idx], np.clip(1 - np.abs(d - 1.7) / 0.9, 0, 1))
        height[idx] = np.minimum(height[idx], -0.012 * np.clip(1.3 - d / 0.9, 0, 1))
    gilt = np.zeros((N, N), np.float32)      # inlaid gold lines
    for fn, pl, lines in T.get("gilt", []):
        a, b = plane[pl]
        idx = np.nonzero(fn(c) & on)
        if len(idx[0]) == 0:
            print("EMPTY gilt group", pl, lines[0])
            continue
        d = np.full(idx[0].shape, 1e9, np.float32)
        for l in lines:
            d = np.minimum(d, segdist(a[idx], b[idx], l))
        gilt[idx] = np.maximum(gilt[idx], np.clip(1.5 - d / (0.62 * KS), 0, 1))
    c.gilt = gilt
    plate = np.zeros((N, N), np.float32)
    soft = np.zeros((N, N), np.float32)
    grey = np.zeros((N, N), np.float32)
    worn = np.zeros((N, N), np.float32)
    for fn, pl, quad, kind in T["plates"]:
        a, b = plane[pl]
        m = fn(c) & on
        if len(quad) == 4 and not hasattr(quad[0], "__len__"):
            a0, a1, b0, b1 = quad
            d = np.maximum(np.maximum(a0 - a, a - a1), np.maximum(b0 - b, b - b1))
        else:                    # any flat convex outline, corners in order
            d = np.full(a.shape, -1e9, np.float32)
            area = sum(quad[i][0] * quad[(i + 1) % len(quad)][1] - quad[(i + 1) % len(quad)][0] * quad[i][1] for i in range(len(quad)))
            for i in range(len(quad)):
                (x0, y0), (x1, y1) = quad[i], quad[(i + 1) % len(quad)]
                l = math.hypot(x1 - x0, y1 - y0)
                e = ((a - x0) * (y1 - y0) - (b - y0) * (x1 - x0)) / l * (1 if area > 0 else -1)
                d = np.maximum(d, e)
        f = np.where(m, np.clip(0.5 - d, 0, 1), 0)
        if kind == "plate":
            plate = np.maximum(plate, f * (0.75 + 0.25 * np.sign(np.sin(a * 1.9))))
            height = np.where(f > 0, np.minimum(height, -0.012 * f), height)
        elif kind == "grey":     # a dark grey panel let into the hull, finely ribbed
            grey = np.maximum(grey, f * (0.92 + 0.08 * np.sign(np.sin(a * 2.4))))
            ed = np.where(m, np.clip(1.3 - np.abs(d) / 0.8, 0, 1), 0)
            seam = np.maximum(seam, ed)
        elif kind == "worn":     # rubbed down to dark metal, in ragged patches
            worn = np.maximum(worn, np.where(m, np.clip(1.0 - d / 5.0, 0, 1), 0))
        else:
            soft = np.maximum(soft, f)

    # ------------------------------------------------------------------ paint (sRGB values)
    big, mid, fine = fbm(60, 3, 3), fbm(16, 9, 4), fbm(3.2, 21, 3)
    streak = fbm(9, 33, 4, stretch=7.0)
    wob = 1.5 * (fbm(20, 5, 2) - 0.5)
    flat = c.up | c.down
    px, py = s + 0.25 * np.where(flat, u, z), np.where(flat, u, z)
    cell = hash3(np.floor(px / 15 + wob).astype(np.int64), np.floor(py / 26 + wob).astype(np.int64), obj.astype(np.int64), 4)
    patch = np.where(cell > 0.72, 1.0, np.where(cell < 0.22, -1.0, 0.0)) * np.clip((fbm(12, 40, 2) - 0.35) * 5, 0, 1)
    base = np.zeros((N, N, 3), np.float32)
    base[:] = col(*T.get("base", (0.670, 0.566, 0.445)))
    ST = T.get("stain", 1.0)     # how strong the blotches and streaks are
    tone = 1 + ST * (0.14 * (big - 0.5) + 0.13 * (mid - 0.5)) + 0.10 * (fine - 0.5) + 0.075 * patch + T.get("slab", 0.10) * (isl - 0.5)   # (slab: how far whole bodies differ)
    tan = base * tone[..., None]
    grime = np.clip((streak - 0.52) * 3.2, 0, 1) * 0.32 * ST + np.clip((0.80 - ao) * 1.5, 0, 1) * 0.45
    grime = np.clip(grime, 0, 0.6)[..., None]
    tan = tan * (1 - grime) + tan * col(*T.get("grime", (0.55, 0.49, 0.45))) * grime
    tan = tan * (1 - 0.09 * soft[..., None])
    wear = np.clip((fbm(5, 55, 3) - 0.36) * 4, 0, 1) * np.clip(ao * 2.2 - 0.75, 0, 1)
    c.wear, c.mid, c.fine, c.big, c.streak, c.seam, c.rimlit, c.height = wear, mid, fine, big, streak, seam, rimlit, height
    pale = col(*T.get("pale", (0.86, 0.78, 0.65)))
    tan = tan * (1 - 0.30 * (rimlit * wear)[..., None]) + pale * 0.30 * (rimlit * wear)[..., None]
    chips = np.clip((fbm(2.6, 71, 3) - 0.60) * 14, 0, 1) * np.clip((fbm(26, 77, 2) - 0.45) * 5, 0, 1) * T.get("chips", 1.0)
    tan = tan * (1 - 0.5 * chips[..., None]) + col(*T.get("chip_col", (0.33, 0.29, 0.25))) * 0.5 * chips[..., None]
    g3 = grey[..., None]
    tan = tan * (1 - g3) + col(0.40, 0.375, 0.345) * tone[..., None] * g3
    w3 = (worn * np.clip((0.5 * mid + 0.5 * fbm(9, 88, 3) - 0.47) * 14, 0, 1) * 0.75)[..., None]
    tan = tan * (1 - w3) + col(0.30, 0.285, 0.27) * tone[..., None] * w3
    line = np.maximum(seam * (0.84 + 0.16 * np.clip(mid * 2 - 0.4, 0, 1)), plate * 0.9)[..., None]
    tan = tan * (1 - line) + col(*T.get("seam_col", (0.17, 0.14, 0.115))) * line

    g3 = gilt[..., None] * 0.95
    tan = tan * (1 - g3) + col(0.82, 0.63, 0.31) * (1 + 0.3 * (mid - 0.5))[..., None] * g3

    gun = np.zeros((N, N, 3), np.float32)
    gun[:] = col(*T.get("gun", (0.205, 0.207, 0.225)))
    gun *= (1 + 0.36 * (mid - 0.5) + 0.2 * (big - 0.5) + 0.2 * (fine - 0.5) + 0.12 * (isl - 0.5))[..., None]
    dust = np.clip((streak - 0.6) * 4, 0, 1)[..., None] * T.get("dust", 0.22)
    gun = gun * (1 - dust) + col(0.46, 0.38, 0.29) * dust
    gun = gun * (1 - 0.35 * (rimlit * wear)[..., None]) + col(0.50, 0.50, 0.52) * 0.35 * (rimlit * wear)[..., None]
    gun = gun * (1 - line * 0.85) + col(0.07, 0.07, 0.075) * line * 0.85

    img = np.zeros((N, N, 3), np.float32)

    def put(k, v):
        m = rid == sp.ROLES.index(k)
        img[m] = (v if v.ndim == 3 else np.broadcast_to(v, img.shape))[m]
    one = np.ones((N, N, 1), np.float32)
    put("tan", tan)
    put("dark", gun)
    put("steel", np.clip(gun * T.get("steel", 1.32) + 0.015, 0, 1))
    put("black", col(0.075, 0.073, 0.075) * (0.8 + 0.4 * mid)[..., None])
    put("glass", col(0.115, 0.14, 0.165) * (0.85 + 0.3 * big)[..., None])
    put("glow", col(*T.get("glow_col", (0.36, 0.20, 0.10))) * one)
    e = (0.42 + 0.58 * wear)[..., None] * T.get("edge", 1.0)
    put("edge_tan", tan * (1 - e) + pale * (0.97 + 0.06 * (fine - 0.5))[..., None] * e)
    e2 = (0.15 + 0.6 * wear)[..., None] * T.get("edge2", 1.0)
    put("edge_dark", gun * (1 - e2) + col(0.52, 0.52, 0.54) * e2)
    put("edge_steel", gun * 1.3 * (1 - e2) + col(0.60, 0.59, 0.58) * e2)
    put("edge_black", col(0.13, 0.13, 0.135) * one)
    gold = col(*T.get("gold", (0.80, 0.615, 0.30))) * (1 + 0.25 * (mid - 0.5) + 0.15 * (fine - 0.5) + 0.12 * (isl - 0.5))[..., None]
    put("gold", gold)
    put("edge_gold", gold * (1 - e2) + col(1.0, 0.88, 0.60) * e2)
    if "look" in T:
        T["look"](c, img)
    img *= (0.42 + 0.58 * np.clip(ao * 1.12, 0, 1))[..., None]
    emi = T["glow"](c)

    color = save(name + "_color", shrink(spread(img, on), 2), 1024)
    emit = save(name + "_emit", shrink(spread(emi, on), 8), 256)

    # ------------------------------------------------------------------ normal map: the seams and plates as a bump
    h = height * KS + T.get("grain", 1.0) * (0.0012 * (fine - 0.5) + 0.0016 * (mid - 0.5))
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
        if m.name not in sp.ROLES:
            continue
        m.use_nodes = True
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
    normal = save(name + "_normal", a * 0.5 + 0.5, 512, True)

    # ------------------------------------------------------------------ one material, the port side back, export
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = False
    nt = m.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Metallic"].default_value = T.get("metallic", 0.1)
    bs.inputs["Roughness"].default_value = T.get("rough", 0.8)
    bs.inputs["Emission Strength"].default_value = T.get("emission", 1.0)
    for im, key in ((color, "Base Color"), (emit, "Emission Color"), (normal, None)):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = im
        if key:
            nt.links.new(t.outputs[0], bs.inputs[key])
        else:
            nmn = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(t.outputs[0], nmn.inputs["Color"])
            nt.links.new(nmn.outputs[0], bs.inputs["Normal"])
    gloss = None                         # parts that shine more than the rest (the same maps and program; one look afar)
    if "gloss" in T:
        gloss = m.copy()
        gloss.name = name + "_gloss"
        gb = next(n for n in gloss.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        gb.inputs["Metallic"].default_value, gb.inputs["Roughness"].default_value = T["gloss"][1:]
    for o in parts:
        for p in o.data.polygons:
            p.material_index = 0
        o.data.materials.clear()
        o.data.materials.append(gloss if gloss and o.name.startswith(T["gloss"][0]) else m)
    rt = next(o for o in sc.objects if o.type == "EMPTY" and o.parent is None)
    for o in [o for o in parts if o.name.endswith("_R") and o.parent == rt and o.name[:-1] + "L" not in many]:
        sp.mirror_tree(o, rt)
    for o, c in zip(halves, whole()):
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        c.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.join()
    if "copies" in T:
        T["copies"]("ship", parts)
    again(rt)
    bpy.context.view_layer.update()
    tri = sum(len(p.vertices) - 2 for o in sc.objects if o.type == "MESH" for p in o.data.polygons)
    print("TRIS painted", tri)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(T["art"], name + "_painted.blend"))
    kw = dict(export_format="GLB", export_apply=False, export_normals=True, export_yup=True, export_animations=False)
    out = os.path.join(SHIPS, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=out, export_image_format="JPEG", export_jpeg_quality=92, **({"export_image_quality": T["jpeg"]} if "jpeg" in T else {}), **kw)
    print("EXPORT", out, os.path.getsize(out))

    if not T.get("far", True):
        return
    # the one-mesh version: everything joined but what only shows when it moves
    for o in list(sc.objects):
        if o.name.startswith(T.get("far_drop", ("Leg", "VentGlow"))):
            bpy.data.objects.remove(o)
    ms = [o for o in sc.objects if o.type == "MESH"]
    if T.get("far_small"):               # bits smaller than this (m) are left off the version seen from afar
        for o in ms:
            print("FAR", o.name, drop_small(o, T["far_small"], [m.lower() for m in T.get("far_keep", ())]))
    bpy.context.view_layer.update()
    for o in ms:
        if o.data.users > 1:
            o.data = o.data.copy()
        w = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = w
    bpy.ops.object.select_all(action="DESELECT")
    for o in ms:
        o.select_set(True)
    for o in ms:
        o.data.materials[0] = m
    bpy.context.view_layer.objects.active = next(o for o in ms if o.name == "Hull")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    if T.get("far_cull"):       # (nothing on it ever moves: what is hidden at rest is left out)
        cull_far(bpy.context.view_layer.objects.active)
    if T.get("far_ratio"):
        thin_far(bpy.context.view_layer.objects.active, T["far_ratio"])
    out = os.path.join(SHIPS, name + "_far.glb")
    bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_materials="NONE", **kw)
    print("EXPORT", out, os.path.getsize(out))
