# Shared helpers for ships built from corners read off a turnaround sheet (after tools/build_drifter.py, whose header
# tells the method): closed bodies from corner points, cuts, recesses, slats, bevels, engine mouths, mirrored
# parts, and pictures of the model in the sheet's own views and scale. Used by build_mantle.py and others: call
# setup() with the ship's scale first; corners are then (s, u, z) in that sheet's pixels (along from the nose, out
# from the centre line, down). Frame: nose +Y, up +Z, the ship's right +X.
import bpy, bmesh, math, os
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROLES = ["tan", "dark", "black", "glass", "glow", "steel", "edge_tan", "edge_dark", "edge_steel", "edge_black", "gold", "edge_gold"]
COL = {"tan": (0.62, 0.53, 0.40), "dark": (0.17, 0.17, 0.18), "black": (0.05, 0.05, 0.055),
       "glass": (0.10, 0.13, 0.16), "glow": (0.9, 0.55, 0.2), "steel": (0.32, 0.32, 0.33), "edge_tan": (0.75, 0.66, 0.52), "edge_dark": (0.3, 0.3, 0.31),
       "edge_steel": (0.42, 0.42, 0.43), "edge_black": (0.1, 0.1, 0.1), "gold": (0.65, 0.45, 0.12), "edge_gold": (0.85, 0.65, 0.3)}
K, S0, Z0 = 0.01, 0.0, 0.0


def setup(k, s0, z0):
    global K, S0, Z0
    K, S0, Z0 = k, s0, z0


def P(s, u, z):
    return Vector((u * K, (S0 - s) * K, (Z0 - z) * K))


def start():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for r in ROLES:
        role(r)


def role(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = (*COL[name], 1)
    return m


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def hull(name, pts, mat="tan"):
    """A closed body: the convex hull of the corners, flat panels merged."""
    bm = bmesh.new()
    for p in pts:
        bm.verts.new(p if isinstance(p, Vector) else P(*p))
    r = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=list({v for v in r["geom_interior"] if isinstance(v, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1.5), verts=bm.verts, edges=bm.edges)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(role(mat))
    return link(bpy.data.objects.new(name, me))


def both(pts):
    """The corners and their mirror across the centre line."""
    return list(pts) + [(s, -u, z) for s, u, z in pts]


def soft(ob, angle=40.0):
    """Marks a body round: no bevel, its normals smoothed over folds under `angle` degrees (sharper ones stay sharp), so
    what the sheet draws smooth is not faceted. join() carries it as a face attribute."""
    ob["soft"] = angle
    return ob


def loft(name, rings, mat="tan", caps=True, angle=40.0):
    """A round body through rings of the same number of corners each ((s, u, z) or Vectors), nose to tail, its ends
    capped (caps False: the last ring joins the first, a ring-shaped body)."""
    bm = bmesh.new()
    vs = [[bm.verts.new(p if isinstance(p, Vector) else P(*p)) for p in r] for r in rings]
    n = len(vs[0])
    for a, b in list(zip(vs[:-1], vs[1:])) + ([] if caps else [(vs[-1], vs[0])]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    if caps:
        bm.faces.new(vs[0])
        bm.faces.new(vs[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(role(mat))
    return soft(link(bpy.data.objects.new(name, me)), angle)


def lathe(name, at, axis, profile, seg=16, mat="steel", angle=40.0, turn=0.0):
    """A turned body: profile [(px along the axis, radius px), ...] about the axis (a model direction) through `at`. A
    profile that ends where it began makes a ring or a nozzle with a wall; else the ends are capped."""
    c, ax = at if isinstance(at, Vector) else P(*at), Vector(axis).normalized()
    x = Vector((1, 0, 0)) if abs(ax.x) < 0.9 else Vector((0, 1, 0))
    x = (x - ax * x.dot(ax)).normalized()
    y = ax.cross(x)
    ring = len(profile) > 3 and profile[0] == profile[-1]
    rings = [[c + ax * d * K + (x * math.cos(a) + y * math.sin(a)) * max(r, 0.0) * K
              for a in (turn + math.tau * i / seg for i in range(seg))] for d, r in (profile[:-1] if ring else profile)]
    return loft(name, rings, mat, not ring, angle)


def cut(ob, cutter):
    """Take the cutter out of ob; the new walls and floor keep the cutter's material."""
    m = ob.modifiers.new("b", "BOOLEAN")
    m.operation = "DIFFERENCE"
    m.solver = "EXACT"
    m.material_mode = "TRANSFER"
    m.object = cutter
    apply_mod(ob, m)
    bpy.data.objects.remove(cutter)
    if not ob.data.polygons:
        raise RuntimeError("cut left %s empty" % ob.name)
    return ob


def apply_mod(ob, m):
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=m.name)


def quad_frame(q, out):
    n = (q[1] - q[0]).cross(q[2] - q[0]).normalized()
    if n.dot(out) < 0:
        n = -n
    return n


def recess(ob, quad, out, depth, mat="black", taper=1.0):
    """A recess with the outline `quad` (flat, corners in order) sunk `depth` px into ob, seen from `out`."""
    q = [P(*p) for p in quad]
    n = quad_frame(q, Vector(out))
    c = sum(q, Vector()) / len(q)
    cut(ob, hull("cutter", [c + (p - c) * 1.0 + n * 0.12 for p in q] +
                 [c + (p - c) * taper - n * depth * K for p in q], mat))


def slats(quad, out, count, depth, mat="dark", fill=0.5, thick=3.0, lean=0.0, along=0):
    """Bars across the recess, from edge 0-1 to edge 3-2 (along=1: from 1-2 to 0-3), their tops `depth` px down."""
    q = [P(*p) for p in quad]
    if along:
        q = q[1:] + q[:1]
    n = quad_frame(q, Vector(out))
    obs = []
    for i in range(count):
        a, b = (i + 0.5 - fill / 2) / count, (i + 0.5 + fill / 2) / count
        e = [q[0].lerp(q[1], a), q[0].lerp(q[1], b), q[3].lerp(q[2], b), q[3].lerp(q[2], a)]
        t = [e[0], e[1] - n * lean * K, e[2] - n * lean * K, e[3]]
        obs.append(hull("slat", [p - n * depth * K for p in t] + [p - n * (depth + thick) * K for p in t], mat))
    return obs


def bevel(ob, w=0.018, angle=9):
    # folds too slight to bevel stay hard, so no big face shades into its neighbour
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for e in bm.edges:
        if len(e.link_faces) == 2 and 0.001 < e.calc_face_angle(0) < math.radians(angle):
            e.smooth = False
    bm.to_mesh(ob.data)
    bm.free()
    m = ob.modifiers.new("bev", "BEVEL")
    m.width = w
    m.segments = 1
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    m.use_clamp_overlap = True
    first = ob.data.materials[0].name
    if "edge_" + first in ROLES:
        ob.data.materials.append(role("edge_" + first))
        m.material = len(ob.data.materials) - 1
    apply_mod(ob, m)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0015)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.0015)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


def join(name, obs, w=0.019):
    """Bevel each body and make one object of them (big faces keep flat normals, bevels turn between them)."""
    for o in obs:
        if not o.name.startswith("slat") and "soft" not in o and "plain" not in o:   # (plain: chamfered already)
            bevel(o, w)
        a = o.data.attributes.get("soft") or o.data.attributes.new("soft", "FLOAT", "FACE")
        a.data.foreach_set("value", [float(o.get("soft", 0.0))] * len(o.data.polygons))
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob = obs[0]
    ob.name = name
    ob.data.name = name
    face_normals(ob)
    return ob


def face_normals(ob):
    """Panels dead flat; each bevel turns from the panel on one side to the panel on the other (a corner of a bevel
    takes the normal of the biggest panel meeting it there); round bodies (soft) smooth."""
    me = ob.data
    edge = {i for i, m in enumerate(me.materials) if m.name.startswith("edge_")}
    att = me.attributes.get("soft")
    sof = [0.0] * len(me.polygons)
    if att:
        att.data.foreach_get("value", sof)
    best, around = {}, {}
    for p in me.polygons:
        p.use_smooth = True
        if sof[p.index]:
            for v in p.vertices:
                around.setdefault(v, []).append((p.normal.copy(), p.area))
        elif p.material_index not in edge:
            for v in p.vertices:
                if v not in best or best[v][0] < p.area:
                    best[v] = (p.area, p.normal.copy())
    out = [None] * len(me.loops)
    for p in me.polygons:
        lim = math.cos(math.radians(sof[p.index]))
        for li, v in zip(p.loop_indices, p.vertices):
            if sof[p.index]:
                n = sum((m * a for m, a in around[v] if m.dot(p.normal) > lim), Vector())
                out[li] = tuple(n.normalized() if n.length > 0 else p.normal)
                continue
            n = best[v][1] if p.material_index in edge and v in best else p.normal
            out[li] = tuple(n if n.dot(p.normal) > 0.2 else p.normal)
    me.normals_split_custom_set(out)


def pivot(ob, p):
    ob.data.transform(Matrix.Translation(-p))
    ob.location = p


def scaled(outline, k, s):
    cu = sum(u for u, z in outline) / len(outline)
    cz = sum(z for u, z in outline) / len(outline)
    return [P(s, cu + (u - cu) * k, cz + (z - cz) * k) for u, z in outline]


def bell(name, outline, s0, s1):
    """An engine mouth on its own pivot: a stepped collar round a deep opening, its floor the glow."""
    ob = hull(name, scaled(outline, 1.06, s0) + scaled(outline, 1.1, s1 - 5) + scaled(outline, 1.04, s1), "steel")
    cut(ob, hull("step", scaled(outline, 0.86, s1 - 7) + scaled(outline, 0.9, s1 + 8), "dark"))
    cut(ob, hull("hole", scaled(outline, 0.56, s1 - 26) + scaled(outline, 0.72, s1 + 8), "black"))
    floor = hull("slat_floor", scaled(outline, 0.60, s1 - 25) + scaled(outline, 0.60, s1 - 28), "glow")
    ob = join(name, [ob, floor], 0.014)
    pivot(ob, sum(scaled(outline, 1, s0), Vector()) / len(outline))
    return ob


# ------------------------------------------------------------------ reading a place off one view

RAYS = {"top": (0, 0, -1), "bottom": (0, 0, 1), "side": (-1, 0, 0), "front": (0, -1, 0), "back": (0, 1, 0)}


def on(ob, pts, view):
    """Corners read in one view, laid on the flat panel of ob seen there under their middle: (s, u) from the top or
    below, (s, z) from the right side, (u, z) from the front or behind. Gives (s, u, z), all in that panel's plane."""
    d = Vector(RAYS[view])

    def at(p):
        if view in ("top", "bottom"):
            return Vector((p[1] * K, (S0 - p[0]) * K, 0)) - d * 60
        if view == "side":
            return Vector((0, (S0 - p[0]) * K, (Z0 - p[1]) * K)) - d * 60
        return Vector((p[0] * K, 0, (Z0 - p[1]) * K)) - d * 60
    c = tuple(sum(p[i] for p in pts) / len(pts) for i in (0, 1))
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    loc, n, _, _ = tree.ray_cast(at(c), d)
    if loc is None:
        raise RuntimeError("on(): nothing of %s under %s" % (ob.name, c))
    out = []
    for p in pts:
        a = at(p)
        q = a + d * ((loc - a).dot(n) / d.dot(n))
        out.append((S0 - q.y / K, q.x / K, Z0 - q.z / K))
    return out


def frame(q, f0, f1):
    """The part of a quad from share f0 to the end (along 0-1): (corner on edge 0-1, corner on edge 3-2)."""
    l = lambda a, b: tuple(a[i] + (b[i] - a[i]) * f0 for i in range(3))
    return l(q[0], q[1]), l(q[3], q[2])


def rim(q, out, wide, high):
    """A raised frame round an opening with the outline q (its corners in order)."""
    q = [P(*p) for p in q]
    n = quad_frame(q, Vector(out))
    c = sum(q, Vector()) / len(q)
    grow = lambda e: [p + ((p - q[i - 1]).normalized() + (p - q[(i + 1) % len(q)]).normalized()) * e * K for i, p in enumerate(q)]
    a, b = grow(wide), grow(wide * 0.75)
    ob = hull("rim", [p - n * 3 * K for p in a] + [p + n * high * K for p in b])
    return cut(ob, hull("cutter", [p - n * 6 * K for p in q] + [p + n * 6 * K for p in q], "dark"))


def child(o, parent):
    w = o.matrix_world.copy()
    o.parent = parent
    o.matrix_parent_inverse = Matrix()
    o.matrix_local = parent.matrix_world.inverted() @ w
    bpy.context.view_layer.update()


def root(name):
    r = link(bpy.data.objects.new(name, None))
    for o in list(bpy.context.scene.objects):
        if o is not r and o.parent is None:
            o.parent = r
    bpy.context.view_layer.update()
    return r


def report():
    n = 0
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            t = sum(len(p.vertices) - 2 for p in o.data.polygons)
            n += t
            print("PART", o.name, t)
            for v in o.data.vertices:
                w = o.matrix_world @ v.co
                lo = Vector(map(min, lo, w))
                hi = Vector(map(max, hi, w))
    print("TRIS", n, "BOX", [round(x, 2) for x in lo], [round(x, 2) for x in hi])


def mirrored_mesh(src, name):
    me = src.copy()
    me.name = name
    ns = {(p.index, src.loops[li].vertex_index): src.corner_normals[li].vector.copy() for p in src.polygons for li in p.loop_indices}
    me.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
    me.flip_normals()
    out = [None] * len(me.loops)
    for p in me.polygons:
        for li in p.loop_indices:
            n = ns[(p.index, me.loops[li].vertex_index)]
            out[li] = (-n.x, n.y, n.z)
    me.normals_split_custom_set(out)
    return me


def mirror_tree(ob, parent=None):
    """The port side: a mirrored copy of ob and everything under it, names _R -> _L."""
    c = ob.copy()
    c.name = ob.name[:-1] + "L"
    c.data = mirrored_mesh(ob.data, c.name)
    link(c)
    c.parent = parent
    c.matrix_parent_inverse = Matrix()
    c.location = Vector((-ob.location.x, ob.location.y, ob.location.z))
    for k in list(ob.children):
        mirror_tree(k, c)
    bpy.context.view_layer.update()
    return c


def look(out, views, paint=False):
    """The model in the sheet's views at 2x: views = {name: (from, up, px a unit of width in the view, (w, h), (x, y) of
    the ship's origin in the view's pixels)}. Then tools/ship_compare.py lays them beside the sheet."""
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    hid = [o for o in sc.objects if o.name.startswith("Leg")]
    for o in hid:
        o.hide_render = True
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE" if paint else "MATERIAL"
    sh.show_cavity = True
    sh.cavity_type = "BOTH"
    if paint:
        sh.show_cavity = False
        sc.view_settings.view_transform = "Standard"
        sh.show_specular_highlight = False
        sc.view_settings.exposure = 0.85      # (the studio light is dim: about the sheet's own brightness)
    sc.render.film_transparent = True
    cam = link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    cam.data.type = "ORTHO"
    cam.data.clip_end = 90
    sc.camera = cam
    for name, (d, up, k, (w, h), (ox, oy)) in views.items():
        sc.render.resolution_x, sc.render.resolution_y = w * 2, h * 2
        m = K / k
        cam.data.ortho_scale = max(w, h) * m
        z = Vector(d)
        x = Vector(up).cross(z)
        y = z.cross(x)
        cam.matrix_world = Matrix((x, y, z)).transposed().to_4x4()
        cam.location = z * 40 + x * ((w / 2 - ox) * m) + y * ((oy - h / 2) * m)
        sc.render.filepath = os.path.join(out, "m_%s.png" % name)
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    for o in hid:
        o.hide_render = False
    print("LOOK", out)


def prism(name, outline, s0, s1, mat="tan", in0=1.0, in1=1.0, cut0=0.0, cut1=0.0):
    """A body with one cross-section (its corners (u, z); convex) from s0 to s1; in0 / in1 the share of its size it has
    at the ends, reached over cut0 / cut1 px (a chamfer, a raked end)."""
    n = len(outline)
    cu, cz = sum(u for u, z in outline) / n, sum(z for u, z in outline) / n
    sc = lambda k, s: [(s, cu + (u - cu) * k, cz + (z - cz) * k) for u, z in outline]
    pts = sc(in0, s0) + sc(in1, s1)
    if cut0:
        pts += sc(1.0, s0 + cut0)
    if cut1:
        pts += sc(1.0, s1 - cut1)
    return hull(name, pts, mat)


def twin(outline):
    """A right half's corners (u, z) and their mirror, for a body across the centre line."""
    return list(outline) + [(-u, z) for u, z in outline]


def octagon(u0, u1, z0, z1, c):
    return [(u0 + c, z0), (u1 - c, z0), (u1, z0 + c), (u1, z1 - c), (u1 - c, z1), (u0 + c, z1), (u0, z1 - c), (u0, z0 + c)]


def mirror_body(o):
    """A mirrored copy of a loose body, for the other side of the centre part."""
    c = o.copy()
    c.data = o.data.copy()
    link(c)
    c.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
    c.data.flip_normals()
    return c
