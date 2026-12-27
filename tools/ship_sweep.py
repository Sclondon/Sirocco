# Helpers for the house ships (after tools/ship_parts.py), whose sheets are one painted scene, not a turnaround:
# chamfered bodies swept through cross-sections, small bars, legs, pictures from six sides and from the
# sheet's own viewpoint. Places here are Vectors in metres (nose +Y, up +Z, the ship's right +X), so set sp.setup(0.01, 0, 0):
# the painter's s, u, z are then centimetres.
import math, os
import bpy, bmesh
from mathutils import Matrix, Vector
import ship_parts as sp


_face_normals = sp.face_normals


def face_normals(ob):
    """As sp.face_normals, but on round bodies too a cut edge turns from the panel on one side to the panel on the other, so it
    shares their corners: it reads softer and the file is a third smaller. (Takes its place, here and in the bake.)"""
    _face_normals(ob)
    me = ob.data
    edge = {i for i, m in enumerate(me.materials) if m and m.name.startswith("edge_")}
    att = me.attributes.get("soft")
    if not att or not edge:
        return
    soft = [0.0] * len(me.polygons)
    att.data.foreach_get("value", soft)
    out = [tuple(n.vector) for n in me.corner_normals]
    near = {}
    for p in me.polygons:
        if soft[p.index] and p.material_index not in edge:
            for v in p.vertices:
                near.setdefault(v, []).append((p.normal.copy(), p.area))
    for p in me.polygons:
        if not soft[p.index]:
            continue
        lim = math.cos(math.radians(soft[p.index]))
        for li, v in zip(p.loop_indices, p.vertices):
            fs = near.get(v)
            if not fs:
                continue
            lead = max(fs, key=lambda f: f[1])[0] if p.material_index in edge else p.normal
            n = sum((m * a for m, a in fs if m.dot(lead) > lim), Vector())
            if n.length > 0 and n.normalized().dot(p.normal) > 0.2:
                n = n.normalized()
                out[li] = tuple(round(x, 2) for x in n)
    me.normals_split_custom_set(out)


sp.face_normals = face_normals


def spline(knots, t):
    """Through evenly spaced knots (tuples) at t 0..1, smooth; mirrored in its first value past 0."""
    n = len(knots) - 1
    i = min(int(t * n), n - 1)
    f = t * n - i
    g = lambda k: knots[k] if 0 <= k <= n else (tuple(2 * a - b for a, b in zip(knots[n], knots[n - 1])) if k > n else (-knots[1][0], *knots[1][1:]))
    a, b, c, d = g(i - 1), g(i), g(i + 1), g(i + 2)
    return tuple(0.5 * (2 * q + (r - p) * f + (2 * p - 5 * q + 4 * r - s) * f * f + (3 * q - p - 3 * r + s) * f ** 3) for p, q, r, s in zip(a, b, c, d))


def lerps(rows, t):
    """Straight between rows [(t, value), ...]."""
    if t <= rows[0][0]:
        return rows[0][1]
    for (a, x), (b, y) in zip(rows, rows[1:]):
        if t <= b:
            return x + (y - x) * (t - a) / (b - a)
    return rows[-1][1]


def chamfered(q, c):
    """A flat loop of Vectors with each corner cut by c metres: 2 points a corner."""
    out = []
    n = len(q)
    for i, p in enumerate(q):
        for o in (q[i - 1], q[(i + 1) % n]):
            d = o - p
            l = d.length
            out.append(p + d * (min(c, l * 0.4) / l if l > 1e-6 else 0))
    return out


def sweep(name, loops, mat="tan", cham=0.03, angle=32.0, end=None, first=None):
    """A closed body through loops of corners (one a station, same count, in order round). Corners are cut (their faces the
    pale worn edge) and so are both ends; panels stay flat across and smooth along."""
    end = cham if end is None else end
    rings = [chamfered(l, cham) for l in loops] if cham else [list(l) for l in loops]

    def shrunk(r, away, e):
        c = sum(r, Vector()) / len(r)
        d = (c - sum(away, Vector()) / len(away)).normalized()
        return [p + (c - p).normalized() * min(e, (c - p).length * 0.5) for p in r], [p - d * e for p in r]
    e0, e1 = end if first is None else first, end
    if e0:
        cap, back = shrunk(rings[0], rings[1], e0)
        rings = [cap, back] + rings[1:]
    if e1:
        cap, back = shrunk(rings[-1], rings[-2], e1)
        rings = rings[:-1] + [back, cap]
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(vs[0])
    for k, (a, b) in enumerate(zip(vs, vs[1:])):
        for i in range(n):
            j = (i + 1) % n
            f = bm.faces.new((a[i], a[j], b[j], b[i]))
            if (cham and i % 2 == 0) or (k == 0 and e0) or (k == len(vs) - 2 and e1):
                f.material_index = 1
    bm.faces.new(vs[0])
    bm.faces.new(vs[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(sp.role(mat))
    me.materials.append(sp.role("edge_" + mat if "edge_" + mat in sp.ROLES else mat))
    return sp.soft(sp.link(bpy.data.objects.new(name, me)), angle)


def bar(a, b, w, h, up, mat="steel", ends=False):
    """A square bar from a to b, w wide, h high (up: roughly that way). Its two end faces wear the spare role "glass" unless ends:
    they stand in or against something, and the bakes leave them out (drop_ends)."""
    d = (b - a).normalized()
    x = d.cross(Vector(up)).normalized()
    y = x.cross(d).normalized() * h / 2
    x = x * w / 2
    bm = bmesh.new()
    v = [[bm.verts.new(p + sx * x + sy * y) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for p in (a, b)]
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new((v[0][i], v[0][j], v[1][j], v[1][i]))
    for q in v:
        bm.faces.new(q).material_index = 0 if ends else 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    me = bpy.data.meshes.new("slat")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(sp.role(mat))
    if not ends:
        me.materials.append(sp.role("glass"))
    ob = sp.link(bpy.data.objects.new("slat", me))      # (named so: join() leaves it unbevelled)
    ob["plain"] = 1
    return ob


def drop_ends(name, p, n, role):
    """For a bake's drop: bars' buried ends."""
    return role == "glass"


def tube(name, pts, r, seg=6, mat="steel", angle=50.0, radii=None):
    """A round pipe or rod through points."""
    rings = []
    x = None
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if x is None:
            x = d.orthogonal().normalized()
        x = (x - d * x.dot(d)).normalized()
        y = d.cross(x)
        k = radii[i] if radii else r
        rings.append([p + (x * math.cos(math.tau * j / seg) + y * math.sin(math.tau * j / seg)) * k for j in range(seg)])
    return sp.loft(name, rings, mat, True, angle)


def leg(name, at, drop, mat="dark", r=0.09):
    """A landing leg stowed inside at `at` (Vector: the hull's underside there), `drop` metres long when down."""
    st = sp.hull("strut", [at + Vector((x, y, z)) for z, k in ((0.1, r), (0.18 - drop, r * 0.75)) for x in (-k, k) for y in (-k, k)], mat)
    pi = tube("piston", [at + Vector((0, 0, 0.24 - drop)), at + Vector((0, 0, 0.05 - drop))], r * 0.5, 5)
    ft = sp.hull("foot", [at + Vector((x * a, y * b, z)) for z, a, b in ((0.10 - drop, r * 1.1, r * 1.5), (-drop, r * 2.2, r * 3.2)) for x in (-1, 1) for y in (-1, 1)], "steel")
    for o in (st, ft):
        o["plain"] = 1        # (small and seldom seen: no cut edges)
    ob = sp.join(name, [st, pi, ft], 0.01)
    sp.pivot(ob, at)
    ob.location = at + Vector((0, 0, drop))
    return ob


SIDES = {"top": ((0, 0, 1), (0, 1, 0)), "side": ((1, 0, 0), (0, 0, 1)), "front": ((0, 1, 0), (0, 0, 1)), "back": ((0, -1, 0), (0, 0, 1)), "bottom": ((0, 0, -1), (0, 1, 0)),
         "chase": ((0.0, -1, 0.75), (0, 0, 1))}


def look(out, cams={}, size=900, paint=False, hide=("Leg", "VentGlow"), span=None, only=None):
    """Pictures from six sides (one scale) and from cameras {name: (eye, aim, up, field of view degrees, (w, h))}."""
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    hid = [o for o in sc.objects if o.name.startswith(hide)]
    for o in hid:
        o.hide_render = True
    bpy.context.view_layer.update()
    co = [o.matrix_world @ v.co for o in sc.objects if o.type == "MESH" and not o.hide_render for v in o.data.vertices]
    lo, hi = (Vector([f(p[i] for p in co) for i in range(3)]) for f in (min, max))
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE" if paint else "MATERIAL"
    sh.show_cavity = not paint
    sh.show_specular_highlight = False
    sc.display.render_aa = "8"
    if paint:
        sc.view_settings.view_transform = "Standard"
        sc.view_settings.exposure = 0.85
    sc.render.film_transparent = True
    cam = sp.link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    cam.data.clip_end = 300
    sc.camera = cam
    for name, (d, up) in SIDES.items():
        if only and name not in only:
            continue
        sc.render.resolution_x, sc.render.resolution_y = size, size
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = span or max(hi - lo) * 1.04
        z = Vector(d).normalized()
        x = Vector(up).cross(z).normalized()
        cam.matrix_world = Matrix((x, z.cross(x), z)).transposed().to_4x4()
        cam.location = (lo + hi) / 2 + z * 60
        sc.render.filepath = os.path.join(out, "m_%s.png" % name)
        bpy.ops.render.render(write_still=True)
    for name, (eye, aim, up, fov, (w, h)) in cams.items():
        if only and name not in only:
            continue
        sc.render.resolution_x, sc.render.resolution_y = w, h
        cam.data.type = "PERSP"
        cam.data.angle = math.radians(fov)
        z = (Vector(eye) - Vector(aim)).normalized()
        x = Vector(up).cross(z).normalized()
        cam.matrix_world = Matrix((x, z.cross(x), z)).transposed().to_4x4()
        cam.location = Vector(eye)
        sc.render.filepath = os.path.join(out, "m_%s.png" % name)
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    for o in hid:
        o.hide_render = False
    print("LOOK", out)


def again(src, name, m):
    """One more of the part src, called name, moved by the world transform m: the same mesh, so it is painted and stored once
    (tools/ship_bake.py reads copy_of)."""
    bpy.context.view_layer.update()
    c = sp.link(bpy.data.objects.new(name, src.data))
    c.matrix_world = m @ src.matrix_world
    c["copy_of"] = src.name
    return c
