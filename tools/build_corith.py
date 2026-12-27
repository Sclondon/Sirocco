# Corith, the Emperor's house ship (the user, 2026-12-26: "Just do all of them"), after art/concept/houses/v3/13_corith.png:
# a walled ring with ten towers round an open middle. The first model (tools/build_house_scripted.py) gave the plan of the
# ring; this one is built like the seven rebuilt ships: real relief, and parts that move.
#   blender -b --factory-startup --python tools/build_corith.py -- [--look <dir>]
# writes art/ship/houses/corith/v2/corith.blend; then tools/bake_corith.py paints and exports it.
# The ring is five times the same 72 degrees (two lengths of wall, two towers): only those are built, unwrapped and
# painted here, so each stone gets five times the texture; ring() turns the copies in for the pictures and the export.
# Places are in metres: tower frames are (r out from the middle, t along the wall, z up). Nose +Y, between two towers.
import math, os, sys
import bpy, bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
from ship_parts import hull, cut, join, soft

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art", "ship", "houses", "corith", "v2")
sp.setup(0.01, 0.0, 0.0)
DEG = math.radians
STEPS = 4            # facets of wall to a tower
FOLD = 5             # the ring is this many times the same
COPIED = ("Wall", "Tower", "Cap", "Drum", "Skirt")     # parts of the repeated piece (names before the first "_")
CAPS = {0: "CapF", 1: "CapF", 2: "CapM", 3: "CapB", 4: "CapB"}      # which tops rise together: by the tower's place from the nose


def frame(a):
    """Out, along and up at the angle a from the nose, clockwise from above."""
    return Vector((math.sin(a), math.cos(a), 0)), Vector((math.cos(a), -math.sin(a), 0))


class At:
    """A tower's own frame."""
    def __init__(self, deg):
        self.o, self.t = frame(DEG(deg))

    def __call__(self, r, t, z):
        return self.o * r + self.t * t + Vector((0, 0, z))

    def box(self, name, r0, r1, t0, t1, z0, z1, mat="tan", top=None):
        """A block; top = (r0, r1, t0, t1) at its upper face."""
        q = top or (r0, r1, t0, t1)
        return hull(name, [self(r, t, z0) for r in (r0, r1) for t in (t0, t1)] + [self(r, t, z1) for r in q[:2] for t in q[2:]], mat)


# ------------------------------------------------------------------ the wall

# its section, (r, z, what the band to the next corner is made of), up the outside, over the top, down the inside
WALL = [(5.42, -1.52, "tan"), (5.62, -1.26, "gold"), (5.62, -1.19, "dark"), (5.62, -0.86, "gold"), (5.72, -0.80, "tan"), (5.72, -0.72, "tan"),
        (5.60, -0.66, "tan"), (5.60, 0.56, "dark"), (5.55, 0.60, "dark"), (5.55, 0.80, "tan"),
        (5.76, 0.86, "tan"), (5.76, 0.97, "tan"), (5.68, 1.02, "tan"), (5.12, 1.02, "tan"), (5.06, 0.80, "tan"), (3.62, 0.70, "tan"), (3.44, 0.64, "tan"), (3.40, 0.28, "black"), (3.98, 0.22, "black"), (3.98, -0.92, "tan"), (3.44, -0.98, "tan"),
        (3.44, -1.22, "tan"), (3.60, -1.34, "steel"), (4.40, -1.40, "steel")]


def strip(name, prof, a0, a1, steps, angle_ref=None):
    """A closed section swept round the ring from a0 to a1 (degrees), its ends left open (the next length closes them).
    Its normals turn smoothly round the ring and break at the section's corners."""
    bm = bmesh.new()
    n = len(prof)
    rings = []
    for i in range(steps + 1):
        o, _ = frame(DEG(a0 + (a1 - a0) * i / steps))
        rings.append([bm.verts.new(o * r + Vector((0, 0, z))) for r, z, _ in prof])
    roles = []
    for p in prof:
        if p[2] not in roles:
            roles.append(p[2])
    for i in range(steps):
        for j in range(n):
            k = (j + 1) % n
            f = bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
            f.material_index = roles.index(prof[j][2])
    area = sum(prof[j][0] * prof[(j + 1) % n][1] - prof[(j + 1) % n][0] * prof[j][1] for j in range(n))
    bm.normal_update()
    # outward: up the outside the normal points out
    j = max(range(n), key=lambda q: prof[q][0] + prof[(q + 1) % n][0])
    f = bm.faces[:]
    want = 1 if area > 0 else -1
    o, _ = frame(DEG(a0))
    if f[j].normal.dot(o) < 0:
        bmesh.ops.reverse_faces(bm, faces=f)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for r in roles:
        me.materials.append(sp.role(r))
    out = [None] * len(me.loops)
    for p in me.polygons:
        p.use_smooth = True
        nr = Vector(p.normal)
        c = Vector(p.center)
        co = Vector((c.x, c.y, 0)).normalized()
        flat = nr.dot(co)
        for li in p.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            o = Vector((v.x, v.y, 0)).normalized()
            out[li] = tuple((o * flat + Vector((0, 0, nr.z))).normalized())
    me.normals_split_custom_set(out)
    ob = sp.link(bpy.data.objects.new(name, me))
    return ob


def bracket(a):
    """A gold clamp over the edge of the wall."""
    at = At(a)
    prof = [(5.40, 1.00), (5.40, 1.09), (5.80, 1.09), (5.85, 1.04), (5.85, 0.46), (5.72, 0.46), (5.72, 1.00)]
    w = 0.055
    bm = bmesh.new()
    x = [bm.verts.new(at(r, -w, z)) for r, z in prof]
    y = [bm.verts.new(at(r, w, z)) for r, z in prof]
    bm.faces.new(x)
    bm.faces.new(y)
    for i in range(len(prof)):
        j = (i + 1) % len(prof)
        bm.faces.new((x[i], x[j], y[j], y[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("bracket")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(sp.role("gold"))
    ob = sp.link(bpy.data.objects.new("bracket", me))
    ob["plain"] = 1
    return ob


def plain(ob):
    ob["plain"] = 1
    return ob


# ------------------------------------------------------------------ a tower

def arch(at, face, r_in, t, z0, z1, w, mat="black", out=0.4):
    """The cutter of an arched door: `face` how far out its mouth is, r_in its back wall (either way about)."""
    pts = []
    for r in (r_in, face):
        pts += [at(r, t - w, z0), at(r, t + w, z0)]
        for k in range(4):
            b = math.pi * k / 3
            pts.append(at(r, t + w * math.cos(b), z1 - w + w * math.sin(b)))
    return hull("cutter", pts, mat)


def edged(ob, w=0.022):
    """Chamfered now, so the edges of what is cut into it later stay sharp (and cheap)."""
    sp.bevel(ob, w)
    return plain(ob)


def lean(z, lo, hi, z0, z1):
    return lo + (hi - lo) * (z - z0) / (z1 - z0)


def tower(name, deg):
    at = At(deg)
    obs = []
    Z0, Z1 = -1.02, 1.24
    shaft = edged(at.box("shaft", 5.16, 6.78, -0.52, 0.52, Z0, 1.60, top=(5.36, 6.46, -0.40, 0.40)))
    fr = lambda z: lean(z, 6.78, 6.46, Z0, 1.60)      # the outward face at z
    fi = lambda z: lean(z, 5.16, 5.36, Z0, 1.60)
    # the long cross, let into the outward and the inward face
    for s, f, zz in ((1, fr, 0.14), (-1, fi, 1.10)):
        cut(shaft, hull("cutter", [at(f(z) + s * 0.2, t, z) for t in (-0.085, 0.085) for z in (zz, 1.56)] + [at(f(z) - s * 0.08, t, z) for t in (-0.085, 0.085) for z in (zz, 1.56)], "dark"))
    # the door at its foot, in a frame
    cut(shaft, arch(at, 7.2, 6.30, 0, -0.95, -0.12, 0.17))
    cut(shaft, arch(at, 4.9, 5.55, 0, 0.60, 1.12, 0.13))
    obs.append(shaft)
    obs.append(edged(at.box("shoulder", 5.2, 6.42, -0.66, 0.66, Z0, 0.86, top=(5.3, 6.24, -0.58, 0.58))))
    # the black band under the top, gold at its edges
    for z0, z1, g, m in ((1.20, 1.56, 0.035, "dark"), (1.155, 1.215, 0.065, "gold"), (1.55, 1.605, 0.06, "gold")):
        a, b = 1.38, 1.38
        k = lambda z, lo, hi: lean(z, lo, hi, Z0, 1.60)
        obs.append(plain(at.box("slat_band", k(z0, 5.16, 5.36) - g, k(z0, 6.78, 6.46) + g, -k(z0, .52, .40) - g, k(z0, .52, .40) + g, z0, z1, m,
                                top=(k(z1, 5.16, 5.36) - g, k(z1, 6.78, 6.46) + g, -k(z1, .52, .40) - g, k(z1, .52, .40) + g))))
    # the cross's upright runs over the band
    for s, f in ((1, fr), (-1, fi)):
        obs.append(plain(at.box("slat_cross", min(f(1.3), f(1.3) + s * 0.055), max(f(1.3), f(1.3) + s * 0.055), -0.075, 0.075, 1.13, 1.61, "black")))
    # the frame round the door
    f = fr(-0.5)
    door = plain(hull("frame", [at(r, t, z) for r in (f - 0.1, f + 0.055) for t, z in ((-0.29, -0.99), (0.29, -0.99), (0.29, -0.14), (0.16, 0.02), (-0.16, 0.02), (-0.29, -0.14))]))
    cut(door, arch(at, 7.3, 6.0, 0, -0.95, -0.12, 0.175))
    obs.append(door)
    # the foot: a ledge, a block and its stepped keel
    obs.append(at.box("ledge", 5.02, 6.96, -0.76, 0.76, -1.12, -0.98, top=(5.10, 6.88, -0.74, 0.74)))
    obs.append(plain(at.box("slat_line", 5.12, 6.90, -0.74, 0.74, -1.20, -1.11, "gold")))
    obs.append(hull("foot", [at(r, t, z) for r, t, z in [(a, b, c) for a in (5.02, 7.0) for b in (-0.77, 0.77) for c in (-1.19, -1.70)]
                             + [(a, b, -1.86) for a in (5.2, 6.72) for b in (-0.62, 0.62)]]))
    obs.append(plain(hull("keel", [at(r, t, z) for r, t, z in [(a, b, -1.70) for a in (5.35, 6.5) for b in (-0.52, 0.52)] + [(a, b, -2.04) for a in (5.55, 6.3) for b in (-0.36, 0.36)]], "dark")))
    # what shows when the top rises: a dark neck with lit slots
    obs.append(plain(at.box("slat_neck", 5.56, 6.26, -0.26, 0.26, 1.58, 2.04, "glow")))
    for r in (5.76, 6.06):
        obs.append(plain(at.box("slat_rib", r - 0.05, r + 0.05, -0.30, 0.30, 1.58, 2.06, "dark")))
    # the pier inside the ring, with its niche, and the rib across the walk
    pier = edged(at.box("pier", 3.20, 4.1, -0.30, 0.30, -1.30, 0.62, top=(3.24, 4.1, -0.27, 0.27)), 0.018)
    cut(pier, arch(at, 2.9, 3.42, 0, -0.55, 0.30, 0.13))
    obs.append(pier)
    obs.append(plain(hull("pierfoot", [at(r, t, z) for r, t, z in [(a, b, -1.28) for a in (3.16, 4.1) for b in (-0.35, 0.35)] + [(a, b, -1.42) for a in (3.16, 4.1) for b in (-0.35, 0.35)] + [(a, b, -1.66) for a in (3.42, 4.0) for b in (-0.2, 0.2)]])))
    obs.append(hull("rib", [at(r, t, z) for r, z in ((3.24, 0.60), (3.24, 0.76), (5.2, 0.60), (5.2, 0.93)) for t in (-0.36, 0.36)]))
    ob = join(name, obs, 0.022)
    return ob


def cap(name, deg):
    """The top of a tower: a block with a slot along it, hollow over the neck."""
    at = At(deg)
    top = edged(at.box("cap", 5.28, 6.55, -0.45, 0.45, 1.61, 2.36, top=(5.42, 6.36, -0.36, 0.36)), 0.03)
    cut(top, at.box("cutter", 4.8, 7.0, -0.15, 0.15, 2.22, 2.6, "tan"))
    cut(top, at.box("cutter", 5.50, 6.32, -0.32, 0.32, 1.4, 2.10, "black"))
    return join(name, [top], 0.022)


# ------------------------------------------------------------------ inside and under

def drum(name, a0, a1):
    """A length of the wheel that turns in the gallery: dark engines, lit between."""
    prof = [(3.60, -0.88, "dark"), (3.60, -0.74, "glow"), (3.70, -0.70, "glow"), (3.70, 0.06, "dark"), (3.60, 0.10, "dark"), (3.60, 0.20, "dark"), (3.92, 0.20, "dark"), (3.92, -0.88, "dark")]
    s = strip("strip", prof, a0, a1, STEPS * 2)
    s["plain"] = 1
    return s


def drum_blocks(a0, a1, n):
    obs = []
    for i in range(n):
        at = At(a0 + (a1 - a0) * (i + 0.5) / n)
        w = 0.20 if i % 3 else 0.27
        obs.append(plain(at.box("slat_eng", 3.52, 3.78, -w, w, -0.80, 0.14, "steel" if i % 3 == 1 else "dark", top=(3.58, 3.78, -w * 0.8, w * 0.8))))
    return obs


def skirt(name, a0, a1):
    """A length of the ring under the wall that hangs lower in a fight, and leans into a turn."""
    prof = [(4.55, -1.38, "dark"), (4.55, -1.62, "tan"), (4.70, -1.70, "tan"), (5.16, -1.66, "gold"), (5.24, -1.58, "dark"), (5.24, -1.46, "dark"), (5.18, -1.38, "glow")]
    return strip(name, prof, a0, a1,  8)


def bell(side):
    """An engine in the foot of a stern tower."""
    x, z, y = 2.09 * side, -1.44, -6.40
    e = Vector((0, -1, 0))
    c = Vector((x, y, z))
    K = 100.0
    body = sp.lathe("bell", c, e, [(d * K, r * K) for d, r in [(0.0, 0.40), (0.34, 0.44), (0.56, 0.40), (0.60, 0.36), (0.60, 0.29), (0.34, 0.23), (0.0, 0.40)]], 10, "steel", 40, DEG(18))
    fl = sp.lathe("floor", c + e * 0.32, e, [(0.0, 26.0), (4.0, 24.0)], 10, "glow", 40, DEG(18))
    ob = join("Bell_R", [body, fl], 0.01)
    sp.pivot(ob, Vector((x, y, z)))
    return ob


def gun():
    """Twin barrels that run out of the door of a bow tower."""
    at = At(18)
    obs = [at.box("mount", 5.75, 6.32, -0.13, 0.13, -0.86, -0.30, "dark")]
    for z in (-0.72, -0.44):
        obs.append(soft(barrel(at(6.2, 0, z), at.o, 0.62), 40))
    ob = join("Gun_R", obs, 0.012)
    sp.pivot(ob, at(6.0, 0, -0.58))
    return ob


def barrel(p, d, l):
    K = 100.0
    return sp.lathe("barrel", p, d, [(x * K, r * K) for x, r in [(0, 0.075), (0.28, 0.075), (0.30, 0.05), (l - 0.12, 0.05), (l - 0.10, 0.068), (l, 0.068), (l, 0.036), (l - 0.06, 0.036)]], 7, "steel", 60)


# ------------------------------------------------------------------ the copies round the ring

def turned(ob, name, k):
    """A copy of a part turned k fifths of the way round, its normals turned with it."""
    m = Matrix.Rotation(-k * math.tau / FOLD, 4, "Z")
    me = ob.data.copy()
    me.name = name
    r = m.to_3x3()
    ns = [tuple(r @ c.vector) for c in ob.data.corner_normals]
    me.transform(m)
    me.normals_split_custom_set(ns)
    o = ob.copy()
    o.data = me
    o.name = name
    sp.link(o)
    return o


def ring(sources, suffix=""):
    """Every copy of the painted 72 degrees: {final part: [objects]}."""
    out = {}
    for o in sources:
        base = o.name.split("_")[0]
        for k in range(FOLD):
            if base == "Cap":
                i = (int(o.name.split("_")[1]) + 2 * k) % 10         # the tower's number, clockwise from the nose
                part = CAPS[i if i < 5 else 9 - i]
            else:
                part = {"Wall": "Hull", "Tower": "Hull"}.get(base, base)
            out.setdefault(part, []).append(turned(o, "%s_t%d%s" % (o.name, k, suffix), k))
    return out


def fuse(groups, keep=None):
    """Joins the copies into their parts, the lengths of wall welded where they meet."""
    done = []
    for part, obs in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        bpy.ops.object.join()
        ob = obs[0]
        ob.name = ob.data.name = part
        weld(ob)
        done.append(ob)
    return done


def weld(ob):
    """Welds the open ends of neighbouring lengths (and only those: tower blocks touch elsewhere), keeping the normals."""
    me = ob.data
    ns = {}
    key = lambda v: (round(v[0], 3), round(v[1], 3), round(v[2], 3))
    for p in me.polygons:
        ns[key(p.center)] = {key(me.vertices[me.loops[li].vertex_index].co): me.corner_normals[li].vector.copy() for li in p.loop_indices}
    bm = bmesh.new()
    bm.from_mesh(me)
    ends = list({v for e in bm.edges if len(e.link_faces) == 1 for v in e.verts})
    bmesh.ops.remove_doubles(bm, verts=ends, dist=0.0005)
    bm.to_mesh(me)
    bm.free()
    out = []
    for p in me.polygons:
        t = ns.get(key(p.center), {})
        for li in p.loop_indices:
            n = t.get(key(me.vertices[me.loops[li].vertex_index].co))
            out.append(tuple(n if n is not None else p.normal))
    me.normals_split_custom_set(out)


def build():
    sp.start()
    parts = []
    for k, c in ((0, 0), (1, 36)):
        w = strip("Wall_%d" % k, WALL, c - 18, c + 18, STEPS)
        # clamps along its edge, between the towers
        obs = [w] + [bracket(c + d) for d in (-9.5, -5.7, -1.9, 1.9, 5.7, 9.5)]
        ns = [tuple(x.vector) for o in obs for x in o.data.corner_normals]
        bpy.ops.object.select_all(action="DESELECT")
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = w
        bpy.ops.object.join()
        w.data.normals_split_custom_set(ns)
        w.name = w.data.name = "Wall_%d" % k
        parts.append(w)
        parts.append(tower("Tower_%d" % k, c + 18))
        parts.append(cap("Cap_%d" % k, c + 18))
    d = drum("Drum_0", -18, 54)
    obs = [d] + drum_blocks(-18, 54, 9)
    ns = [tuple(x.vector) for o in obs for x in o.data.corner_normals]
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = d
    bpy.ops.object.join()
    d.data.normals_split_custom_set(ns)
    d.name = d.data.name = "Drum_0"
    skirt("Skirt_0", -18, 54)
    bell(1)
    gun()
    sp.root("Corith")


def main():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "corith.blend"))
    # the whole ship, for the count, the winding check and the pictures
    srcs = [o for o in bpy.context.scene.objects if o.type == "MESH" and o.name.split("_")[0] in COPIED]
    fuse(ring(srcs))
    for o in srcs:
        bpy.data.objects.remove(o)
    for n in ("Bell_R", "Gun_R"):
        sp.mirror_tree(bpy.data.objects[n])
    sp.report()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "corith_whole.blend"))
    if "--look" in a:
        look(a[a.index("--look") + 1])


# the camera of the sheet's near ship: it looks down on the ring, so that is the view to compare
SHEET = dict(crop=(170, 340, 1920, 1390), size=(1750, 1050))


def look(out, paint=False):
    """The model from the sheet's own camera, and from the front, the side, the top and below."""
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE" if paint else "MATERIAL"
    sh.show_cavity = not paint
    sh.show_shadows = True
    if paint:
        sc.view_settings.view_transform = "Standard"
        sc.view_settings.exposure = 0.7
        sh.show_specular_highlight = False
    sc.render.film_transparent = True
    cam = sp.link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    sc.camera = cam
    cam.data.clip_end = 200
    for name, eye, up, lens, res in (("sheet", (-1.3, 15.6, 8.2), (0, 0, 1), 34, (1750, 1050)), ("front", (0, 40, 0), (0, 0, 1), 85, (1200, 500)), ("side", (40, 0, 0), (0, 0, 1), 85, (1200, 500)),
                                     ("back", (0, -40, 0), (0, 0, 1), 85, (1200, 500)), ("top", (0, 0.01, 40), (0, 1, 0), 85, (1000, 1000)), ("below", (9, 9, -20), (0, 0, 1), 50, (1000, 800)), ("close", (4.5, 10.5, 3.2), (0, 0, 1), 40, (1200, 900))):
        sc.render.resolution_x, sc.render.resolution_y = res
        cam.data.lens = lens
        e = Vector(eye)
        aim = {"sheet": Vector((0.1, 0.3, -0.35)), "close": Vector((1.6, 4.6, 0.1))}.get(name, Vector())
        z = (e - aim).normalized()
        x = Vector(up).cross(z).normalized()
        y = z.cross(x)
        cam.matrix_world = Matrix((x, y, z)).transposed().to_4x4()
        cam.location = e
        sc.render.filepath = os.path.join(out, "m_%s.png" % name)
        bpy.ops.render.render(write_still=True)
    print("LOOK", out)


if __name__ == "__main__":
    main()
