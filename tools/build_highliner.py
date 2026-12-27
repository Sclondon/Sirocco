# The highliner (model key spacing_guild), the giant tube ships fly through, after art/concept/user_ships/08_spacing_guild.png
# drawn out to its length in the game: plated gunmetal, black gaps with machinery, tan metal rails on the four sides,
# a ring of engines at the stern. Replaces the generated model of 2026-12-21 (spacing_guild.glb).
#   blender -b --factory-startup --python tools/build_highliner.py -- [--look <dir>]
# writes art/ship/fleet/spacing_guild/v3/highliner.blend; then tools/bake_highliner.py paints and exports it.
#
# WHAT THE GAME MEASURES (scripts/gates.gd: HALF 35.64, BORE 3.5, DISC_R 3.95, OUTER 6.6, all times 7): the length, a
# clear way of at least 3.56 all along, a wall that starts inside 3.95 at the middle (the portal's disc meets it there), and
# nothing outside 6.6. main() checks all four.
#
# The tube is the same eighth of a ring over and over (mirrored, four sides) and two lengths of 6 m in turn, nine of them,
# between a bow and a stern: only those pieces are built, unwrapped and painted, so the one 1024 map gives it four times
# the texels the old one had. pieces() says where every copy goes. Frame: bow +Y, up +Z; phi round the axis from +X.
import math, os, sys
import bpy, bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
from ship_parts import hull, cut, join, soft

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art", "ship", "fleet", "spacing_guild", "v3")
sp.setup(0.01, 0.0, 0.0)
LEN, MODS, HALF = 6.0, 9, 35.64
MID = LEN * MODS / 2          # the lengths run from -MID to MID
FACETS = 5                    # to an eighth of the ring
BORE = 3.86


class At:
    """A place round the tube: (r out from the axis, t round it, y along)."""
    def __init__(self, deg):
        a = math.radians(deg)
        self.o, self.t = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))

    def __call__(self, r, t, y):
        return self.o * r + self.t * t + Vector((0, y, 0))

    def box(self, name, r0, r1, t0, t1, y0, y1, mat="tan", top=None):
        """A block; top = (t0, t1, y0, y1) at its outer face."""
        q = top or (t0, t1, y0, y1)
        return hull(name, [self(r0, t, y) for t in (t0, t1) for y in (y0, y1)] + [self(r1, t, y) for t in q[:2] for y in q[2:]], mat)


def plain(ob):
    ob["plain"] = 1
    return ob


def edged(ob, w=0.03):
    """Chamfered now, so what is cut into it later stays sharp and cheap."""
    sp.bevel(ob, w)
    return plain(ob)


def strip(name, lines, a0=0.0, a1=45.0, steps=FACETS, fine=None):
    """Sections (lists of (y, r, what the band to the next corner is made of)) swept round the axis from a0 to a1 degrees. Open
    at both ends of each section and at a0, a1: the neighbours close them. Smooth round the ring, sharp along it. Each section
    runs so that the metal is on its right hand going along +Y outside, -Y inside. fine(y, r): corners swept with twice
    the facets (the rims, seen against the sky); a band between a fine and a plain corner is five-sided, so nothing gapes."""
    bm = bmesh.new()
    roles, ns = [], []
    for prof in lines:
        for _, _, m in prof[:-1]:
            if m not in roles:
                roles.append(m)
        rings = []           # by corner: {half step: vertex}
        for y, r, _ in prof:
            k = 1 if fine and fine(y, r) else 2
            rings.append({i: bm.verts.new(At(a0 + (a1 - a0) * i / (2 * steps))(r, 0, y)) for i in range(0, 2 * steps + 1, k)})
        for j in range(len(prof) - 1):
            a, b = rings[j], rings[j + 1]
            both = len(a) == len(b) > steps + 1
            for i in range(0, 2 * steps, 1 if both else 2):
                e = i + (1 if both else 2)
                f = bm.faces.new([a[k] for k in range(i, e + 1) if k in a] + [b[k] for k in range(e, i - 1, -1) if k in b])
                f.material_index = roles.index(prof[j][2])
                dy, dr = prof[j + 1][0] - prof[j][0], prof[j + 1][1] - prof[j][1]
                l = math.hypot(dy, dr)
                f.normal_update()
                n = (dy / l, -dr / l)          # (out from the axis, along): outside when the section runs +Y
                c = f.calc_center_median()
                o = Vector((c.x, 0, c.z)).normalized()
                if f.normal.dot(o * n[0] + Vector((0, n[1], 0))) < 0:
                    f.normal_flip()
                ns.append(n)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for r in roles:
        me.materials.append(sp.role(r))
    out = [None] * len(me.loops)
    for p in me.polygons:
        p.use_smooth = True
        for li in p.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            o = Vector((v.x, 0, v.z)).normalized()
            out[li] = tuple(o * ns[p.index][0] + Vector((0, ns[p.index][1], 0)))
    me.normals_split_custom_set(out)
    ob = sp.link(bpy.data.objects.new(name, me))
    ob["plain"] = 1
    return ob


def weld_on(first, others, name):
    """Joins finished bodies to a strip, everyone keeping the normals they have."""
    obs = [first] + others
    ns = [tuple(x.vector) for o in obs for x in o.data.corner_normals]
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = first
    if others:
        bpy.ops.object.join()
        first.data.normals_split_custom_set(ns)
    first.name = first.data.name = name
    return first


# ------------------------------------------------------------------ the two lengths

R = 6.28
OUT_A = [(0, R, "tan"), (1.30, R, "dark"), (1.34, 5.88, "dark"), (1.84, 5.88, "dark"), (1.86, 6.27, "edge_tan"), (1.96, 6.35, "tan"), (4.56, 6.35, "edge_tan"), (4.66, R, "tan"), (6.0, R, "")]
OUT_B = [(0, R, "tan"), (1.62, R, "gold"), (1.68, 6.42, "gold"), (2.12, 6.42, "dark"), (2.16, 5.66, "black"), (3.84, 5.66, "dark"), (3.88, 6.42, "gold"), (4.32, 6.42, "gold"), (4.38, R, "tan"), (6.0, R, "")]
# the way through: dark lining, and at the middle of every length a rib with a ring of light let into it
IN = [(6.0, BORE, "dark"), (3.60, BORE, "steel"), (3.44, 3.68, "steel"), (2.56, 3.68, "steel"), (2.40, BORE, "dark"), (0, BORE, "")]


def rail_a():
    """The hooded slot on each side of the hull."""
    at = At(0)
    b = plain(at.box("hood", 6.0, 6.52, -0.86, 0.86, 0.55, 5.55, "tan", top=(-0.70, 0.70, 0.85, 5.25)))
    cut(b, at.box("cutter", 6.16, 6.9, -0.36, 0.36, 1.25, 3.55, "black", top=(-0.36, 0.36, 1.25, 3.55)))
    obs = [b]
    for y in (1.62, 2.40, 3.18):
        obs.append(plain(at.box("slat", 6.1, 6.33, -0.40, 0.40, y - 0.11, y + 0.11, "steel")))
    obs.append(plain(at.box("hatch", 6.3, 6.55, -0.40, 0.40, 3.95, 4.95, "gold", top=(-0.34, 0.34, 4.01, 4.89))))
    return join("RailA", obs)


def rail_b():
    """Two tan metal rails that bridge the wheel's gap, tied across."""
    at = At(0)
    obs = []
    for s in (-1, 1):
        obs.append(plain(at.box("bar", 5.9, 6.53, s * 0.62 - 0.15, s * 0.62 + 0.15, 0.25, 5.75, "gold", top=(s * 0.62 - 0.12, s * 0.62 + 0.12, 0.45, 5.55))))
    for y, w, m in ((0.95, 0.42, "tan"), (5.05, 0.42, "tan")):
        obs.append(plain(at.box("tie", 6.1, 6.46, -0.55, 0.55, y - w, y + w, m, top=(-0.55, 0.55, y - w + 0.08, y + w - 0.08))))
    obs.append(plain(at.box("bridge", 6.22, 6.44, -0.50, 0.50, 2.72, 3.28, "steel", top=(-0.50, 0.50, 2.80, 3.20))))
    return join("RailB", obs)


def latch():
    """The clasp across the gap between plates, halfway from one rail to the next line."""
    at = At(22.5)
    b = plain(at.box("clasp", 6.05, 6.47, -0.62, 0.62, 0.95, 2.45, "tan", top=(-0.52, 0.52, 1.10, 2.30)))
    cut(b, at.box("cutter", 6.28, 6.8, -0.30, 0.30, 1.30, 1.80, "black"))
    return join("Latch", [b])


def belt():
    """An eighth of the wheel that turns in the wide gap while the ship is on its way: engines between lit windows."""
    s = strip("s", [[(2.34, 5.70, "dark"), (2.36, 6.10, "steel"), (2.80, 6.10, "glow"), (3.20, 6.10, "steel"), (3.64, 6.10, "dark"), (3.66, 5.70, "black"), (2.34, 5.70, "")]])
    obs = []
    for i in range(3):
        at = At(7.5 + 15 * i)
        obs.append(plain(at.box("slat", 5.9, 6.22, -0.36, 0.36, 2.52, 3.48, "dark" if i % 2 else "steel", top=(-0.28, 0.28, 2.60, 3.40))))
    return weld_on(s, obs, "Wheel")


# ------------------------------------------------------------------ the ends

SLOT = (32.86, 33.42, 6.24)       # the gap in the wall the doors come out of
BOW = [(MID, R, "tan"), (28.24, R, "dark"), (28.28, 5.9, "dark"), (28.73, 5.9, "dark"), (28.75, 6.26, "edge_tan"), (28.85, 6.37, "tan"), (33.2, 6.37, "tan"), (34.75, 6.16, "edge_tan"), (35.36, 5.92, "edge_tan"),
       (35.50, 5.74, "dark"), (34.95, 5.66, "black"), (34.95, 4.92, "dark"), (35.44, 4.88, "gold"), (HALF, 4.74, "gold"), (HALF, 4.62, "gold"), (35.40, 4.48, "dark"), (33.72, BORE + 0.02, "gold"),
       (33.62, 3.78, "gold"), (SLOT[1], 3.78, "black"), (SLOT[1], SLOT[2], "black"), (SLOT[0], SLOT[2], "black"), (SLOT[0], 3.78, "gold"), (32.60, 3.78, "gold"), (32.52, BORE, "dark"), (30.55, BORE, "steel"), (30.39, 3.70, "steel"), (29.51, 3.70, "steel"), (29.35, BORE, "dark"), (MID, BORE, "")]
STERN = [(MID, R, "tan"), (28.44, R, "dark"), (28.48, 5.9, "dark"), (29.03, 5.9, "dark"), (29.05, 6.26, "edge_tan"), (29.15, 6.37, "tan"), (32.6, 6.34, "gold"), (32.68, 6.42, "gold"), (33.6, 6.32, "gold"), (33.68, 6.22, "tan"),
         (34.6, 6.02, "edge_tan"), (34.95, 5.94, "edge_tan"), (35.02, 5.86, "dark"), (34.62, 5.82, "black"), (34.62, 4.60, "dark"), (35.02, 4.56, "gold"), (35.20, 4.46, "gold"), (35.20, 4.28, "gold"), (35.0, 4.18, "dark"), (33.72, BORE + 0.02, "gold"), (33.62, 3.78, "gold"), (SLOT[1], 3.78, "black"), (SLOT[1], SLOT[2], "black"), (SLOT[0], SLOT[2], "black"), (SLOT[0], 3.78, "gold"), (32.60, 3.78, "gold"), (32.52, BORE, "dark"), (30.55, BORE, "steel"), (30.39, 3.70, "steel"), (29.51, 3.70, "steel"), (29.35, BORE, "dark"), (MID, BORE, "")]


def bow_rail():
    """A clamp of tan metal from the hull's side over the lip and into the mouth, as the sheet's front view has it."""
    at = At(0)
    obs = []
    b = plain(at.box("hood", 6.0, 6.52, -0.92, 0.92, 29.3, 34.3, "tan", top=(-0.74, 0.74, 29.7, 33.9)))
    cut(b, at.box("cutter", 6.16, 6.9, -0.38, 0.38, 31.0, 34.6, "black"))
    obs.append(b)
    for y in (31.5, 32.4, 33.3):
        obs.append(plain(at.box("slat", 6.1, 6.33, -0.42, 0.42, y - 0.13, y + 0.13, "steel")))
    obs.append(plain(at.box("hatch", 6.3, 6.55, -0.42, 0.42, 29.95, 30.7, "gold", top=(-0.36, 0.36, 30.0, 30.65))))
    for s in (-1, 1):
        f = lambda r, y, w: [at(r, s * 0.84 - w, y), at(r, s * 0.84 + w, y)]
        obs.append(plain(hull("arm", f(6.42, 34.2, 0.13) + f(6.02, 34.2, 0.13) + f(6.22, 35.46, 0.13) + f(5.96, 35.62, 0.13) + f(4.62, 35.62, 0.13) + f(4.62, 35.1, 0.13) + f(5.7, 34.7, 0.13), "gold")))
    obs.append(plain(hull("web", [at(r, t, y) for r, y in ((5.84, 35.5), (5.84, 34.8), (5.05, 35.5), (5.05, 34.8)) for t in (-0.72, 0.72)], "steel")))
    # the tongue down the flare
    obs.append(plain(hull("tongue", [at(r, t * k, y) for r, y, k in ((4.70, 35.52, 1.0), (4.90, 35.2, 1.0), (3.80, 33.75, 0.62), (4.1, 33.75, 0.62), (3.84, 34.0, 0.68)) for t in (-0.78, 0.78)], "gold")))
    return join("BowRail", obs)


def stern_rail():
    at = At(0)
    y_ = lambda y: -y
    obs = []
    for s in (-1, 1):
        obs.append(plain(at.box("bar", 5.9, 6.53, s * 0.66 - 0.16, s * 0.66 + 0.16, -34.3, -29.2, "gold", top=(s * 0.66 - 0.13, s * 0.66 + 0.13, -33.6, -29.5))))
        f = lambda r, y, w: [at(r, s * 0.66 - w, -y), at(r, s * 0.66 + w, -y)]
        obs.append(plain(hull("arm", f(6.36, 34.0, 0.14) + f(6.0, 34.0, 0.14) + f(6.02, 35.28, 0.14) + f(5.8, 35.36, 0.14) + f(5.72, 34.5, 0.14), "gold")))
    obs.append(plain(at.box("tie", 6.1, 6.46, -0.6, 0.6, -32.4, -31.0, "tan", top=(-0.6, 0.6, -32.3, -31.1))))
    obs.append(plain(at.box("hatch", 6.3, 6.54, -0.36, 0.36, -32.05, -31.35, "steel", top=(-0.30, 0.30, -31.98, -31.42))))
    obs.append(plain(at.box("grille", 5.72, 5.98, -0.52, 0.52, -35.22, -34.5, "steel")))
    obs.append(plain(hull("tongue", [at(r, t * k, -y) for r, y, k in ((4.36, 35.28, 1.0), (4.60, 35.0, 1.0), (3.80, 33.75, 0.62), (4.1, 33.75, 0.62), (3.84, 34.0, 0.68)) for t in (-0.74, 0.74)], "gold")))
    return join("SternRail", obs)


def lug(y):
    """The round boss on the hull between two rails."""
    at = At(45)
    K = 100.0
    return join("Lug", [sp.lathe("boss", at(6.2, 0, y), at.o, [(x * K, r * K) for x, r in ((0.0, 0.84), (0.10, 0.80), (0.15, 0.60), (0.27, 0.52), (0.33, 0.36))], 9, "steel", 45)], 0.01)


def door():
    """A quarter of the mouth's shutter, shut; it slides out into the wall (SHUT m) when the way is open."""
    at = At(0)
    y0, y1 = 32.98, 33.30
    ang = [(1.42, -1.42), (2.77, -2.77), (3.62, -1.52), (3.94, 0), (3.62, 1.52), (2.77, 2.77), (1.42, 1.42)]
    b = plain(hull("leaf", [at(r, t, y) for r, t in ang for y in (y0, y1)], "dark"))
    cut(b, hull("cutter", [at(r, t, y1 + d) for r, t in ((1.95, -1.35), (3.10, -2.05), (3.35, -1.2), (3.35, 1.2), (3.10, 2.05), (1.95, 1.35)) for d in (0.3, -0.06)], "steel"))
    lip = plain(at.box("lip", 1.40, 1.62, -1.36, 1.36, y0 - 0.05, y1 + 0.05, "gold"))
    return join("Door", [b, lip])


SHUT = 2.42


def bell(name, r, seg):
    """An engine mouth at the origin, looking -Y."""
    K = 100.0
    e = Vector((0, -1, 0))
    body = sp.lathe("bell", Vector(), e, [(x * r * K, q * r * K) for x, q in ((0.0, 0.88), (1.55, 0.96), (1.60, 0.74), (0.75, 0.50), (0.0, 0.88))], seg, "steel", 34)
    fl = sp.lathe("floor", e * r * 0.74, e, [(0.0, r * 0.55 * K), (r * 0.06 * K, r * 0.50 * K)], seg, "glow", 34)
    return join(name, [body, fl], 0.01)


def fire(name, r):
    """The light in an engine's throat, just over its floor: drawn only while that end burns."""
    K = 100.0
    e = Vector((0, -1, 0))
    return join(name, [plain(sp.lathe("fire", e * r * 0.84, e, [(0.0, r * 0.52 * K), (r * 0.03 * K, r * 0.50 * K)], 10, "glow", 30))], 0.01)


# ------------------------------------------------------------------ where every copy goes

def turn(deg):
    return Matrix.Rotation(-math.radians(deg), 4, "Y")       # (phi goes from +X to +Z)


FLIP = Matrix.Scale(-1, 4, (0, 0, 1))     # phi -> -phi
AFT = Matrix.Scale(-1, 4, (0, 1, 0))      # bow -> stern


def pieces():
    """{source: [(part it becomes, matrix), ...]}; the first of each is where it was built, but for the bells."""
    out = {}
    eighths = [turn(90 * k) @ m for k in range(4) for m in (Matrix(), FLIP)]
    quarters = [turn(90 * k) for k in range(4)]
    go = lambda i: Matrix.Translation((0, -MID + i * LEN, 0))
    A, B = range(0, MODS, 2), range(1, MODS, 2)
    # turned end for end here and there, a clasp left off, a boss put on: no stretch of the hull is quite like the next
    turned = Matrix.Translation((0, LEN, 0)) @ AFT
    end = lambda i: turned if i in (2, 3, 6, 7, 8) else Matrix()
    out["ShellA"] = [("Hull", go(i) @ end(i) @ m) for i in A for m in eighths]
    out["ShellB"] = [("Hull", go(i) @ end(i) @ m) for i in B for m in eighths]
    out["RailA"] = [("Hull", go(i) @ (turned if (i // 2 + q) % 3 == 1 else Matrix()) @ m) for i in A for q, m in enumerate(quarters)]
    out["RailB"] = [("Hull", go(i) @ m) for i in B for m in quarters]
    out["Latch"] = [("Hull", go(i) @ end(i) @ m) for i in A for k, m in enumerate(eighths) if i == 0 or (i * 3 + k * 5) % 7 > 2]
    out["Wheel"] = [("Belt", go(i) @ turn(45 * k)) for i in B for k in range(8)]
    out["Bow"] = [("Hull", m) for m in eighths]
    out["Stern"] = [("Hull", m) for m in eighths]
    out["BowRail"] = [("Hull", m) for m in quarters]
    out["SternRail"] = [("Hull", m) for m in quarters]
    out["Lug"] = [("Hull", m) for m in quarters] + [("Hull", AFT @ m) for m in quarters]
    out["Lug"] += [("Hull", Matrix.Translation((0, y - 31.6, 0)) @ turn(90 * k)) for y, k in ((-17.4, 1), (-16.0, 1), (-4.0, 0), (-4.0, 3), (7.6, 2), (19.9, 1), (20.9, 3), (8.8, 0))]
    out["Door"] = [("DoorF%d" % k, m) for k, m in enumerate(quarters)] + [("DoorB%d" % k, AFT @ m) for k, m in enumerate(quarters)] + [("Doors", m) for m in quarters] + [("Doors", AFT @ m) for m in quarters]
    big, small, bow = [], [], []
    for k in range(8):
        big.append(("Hull", turn(45 * k) @ Matrix.Translation((5.21, -34.60, 0))))
        for a in (15.6, 29.4):
            small.append(("Hull", turn(45 * k + a) @ Matrix.Translation((5.21, -34.58, 0))))
        bow.append(("Hull", turn(45 * k + 22.5) @ Matrix.Translation((5.29, 34.93, 0)) @ Matrix.Rotation(math.pi, 4, "Z")))
    out["BellBig"], out["BellSmall"], out["BellBow"] = big, small, bow
    out["FireBig"], out["FireSmall"], out["FireBow"] = [("FireB", m) for _, m in big], [("FireB", m) for _, m in small], [("FireF", m) for _, m in bow]
    return out


def placed(ob, name, m):
    """A copy of a piece moved by m, its normals with it (turned right way out when m mirrors)."""
    me = ob.data.copy()
    me.name = name
    ns = {(p.index, me.loops[li].vertex_index): ob.data.corner_normals[li].vector.copy() for p in ob.data.polygons for li in p.loop_indices}
    me.transform(m)
    if m.determinant() < 0:
        me.flip_normals()
    r = m.to_3x3()
    out = [None] * len(me.loops)
    for p in me.polygons:
        for li in p.loop_indices:
            out[li] = tuple(r @ ns[(p.index, me.loops[li].vertex_index)])
    me.normals_split_custom_set(out)
    o = ob.copy()
    o.data = me
    o.name = name
    o.matrix_world = Matrix()
    return sp.link(o)


IN_PLACE = [False]       # set once put_first() has moved every piece to where its first copy goes


def put_first(sources):
    for o in sources:
        t = placed(o, "tmp", pieces()[o.name][0][1])
        o.data, was = t.data, o.data
        o.data.name = o.name
        bpy.data.objects.remove(t)
    IN_PLACE[0] = True


def assemble(sources, skip_first=False, suffix=""):
    """Every copy of every piece: {part: [objects]}."""
    out = {}
    where = pieces()
    for o in sources:
        for i, (part, m) in enumerate(where[o.name]):
            if skip_first and i == 0:
                continue
            if IN_PLACE[0]:
                m = m @ where[o.name][0][1].inverted()
            out.setdefault(part, []).append(placed(o, "%s_%d%s" % (o.name, i, suffix), m))
    return out


def fuse(groups):
    """Joins the copies into their parts and welds the lengths where they meet."""
    done = []
    for part, obs in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        if len(obs) > 1:
            bpy.ops.object.join()
        ob = obs[0]
        ob.name = ob.data.name = part
        weld(ob)
        done.append(ob)
    return done


def weld(ob):
    me = ob.data
    key = lambda v: (round(v[0], 3), round(v[1], 3), round(v[2], 3))
    ns = [[(me.vertices[me.loops[li].vertex_index].co.copy(), me.corner_normals[li].vector.copy()) for li in p.loop_indices] for p in me.polygons]
    bm = bmesh.new()
    bm.from_mesh(me)
    ends = list({v for e in bm.edges if len(e.link_faces) == 1 for v in e.verts})
    if ends:
        bmesh.ops.remove_doubles(bm, verts=ends, dist=0.002)
    bm.to_mesh(me)
    bm.free()
    out = []
    for p, was in zip(me.polygons, ns):       # (welding neither drops nor reorders faces)
        for li in p.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            out.append(tuple(min(was, key=lambda q: (q[0] - v).length_squared)[1]))
    me.normals_split_custom_set(out)


def build():
    sp.start()
    strip("ShellA", [[(y - MID + LEN * 0, r, m) for y, r, m in OUT_A], [(y - MID, r, m) for y, r, m in IN]])
    strip("ShellB", [OUT_B, IN])
    a = bpy.data.objects["ShellA"]
    a.data.transform(Matrix.Translation((0, MID, 0)))
    rail_a()
    rail_b()
    latch()
    belt()
    rim = lambda y, r: y > 33.0 and r != SLOT[2]
    strip("Bow", [BOW], fine=rim)
    s = strip("tmp", [STERN], fine=rim)
    t = placed(s, "Stern", AFT)
    bpy.data.objects.remove(s)
    t.name = t.data.name = "Stern"
    bow_rail()
    stern_rail()
    lug(31.6)
    door()
    bell("BellBig", 0.62, 16)
    bell("BellSmall", 0.42, 12)
    bell("BellBow", 0.32, 12)
    fire("FireBig", 0.62)
    fire("FireSmall", 0.42)
    fire("FireBow", 0.32)
    sp.root("Highliner")


def check(parts):
    """What the game measures (the header)."""
    clear, wall, reach, long_ = 1e9, 1e9, 0.0, 0.0
    for o in parts:
        for p in o.data.polygons:
            vs = [o.data.vertices[i].co for i in p.vertices]
            for a, b in zip(vs, vs[1:] + vs[:1]):
                for k in (0.0, 0.25, 0.5, 0.75):
                    v = a.lerp(b, k)
                    r = math.hypot(v.x, v.z)
                    reach = max(reach, r)
                    long_ = max(long_, abs(v.y))
                    if not o.name.startswith("Door"):
                        clear = min(clear, r)
                        if abs(v.y) < 3.1:
                            wall = min(wall, r)
    print("MEASURE clear way %.2f (3.56 needed), wall at the portal %.2f (under 3.95), outside %.2f (6.6 at most), half length %.2f (35.65 at most)" % (clear, wall, reach, long_))
    if clear < 3.56 or wall > 3.95 or reach > 6.6 or long_ > 35.65:
        raise RuntimeError("the highliner does not fit what the game measures")


def main():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "highliner.blend"))
    srcs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    parts = fuse(assemble(srcs))
    for o in srcs:
        bpy.data.objects.remove(o)
    check(parts)
    sp.report()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "highliner_whole.blend"))
    if "--look" in a:
        look(a[a.index("--look") + 1])


def look(out, paint=False):
    """The doors as they stand open, from the sheet's sides, and close by."""
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    for o in list(sc.objects):
        if o.name.startswith("Door") and o.name != "Doors":
            k = int(o.name[-1])
            if o.name[4] == "F":
                continue
            o.location = At(90 * k).o * SHUT
    for o in list(sc.objects):
        if o.name == "Doors":
            o.hide_render = True
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE" if paint else "MATERIAL"
    sh.show_cavity = not paint
    if paint:
        sc.view_settings.view_transform = "Standard"
        sc.view_settings.exposure = 0.9
        sh.show_specular_highlight = False
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.color = (0.42, 0.42, 0.44)
    sc.render.film_transparent = False
    cam = sp.link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    sc.camera = cam
    cam.data.clip_end = 400
    for name, eye, aim, lens in (("side", (85, 0, 0), (0, 0, 0), 38), ("bow", (15, 60, 8), (0.5, 22, -1), 40), ("front", (0, 62, 0), (0, 0, 0), 60), ("stern", (15, -58, 8), (0.5, -24, -1), 40), ("back", (0, -62, 0), (0, 0, 0), 60),
                                 ("wall", (13, 9, 7), (3, -4, 0), 32), ("in", (0, 25, 0.6), (0, -25, 0), 26), ("lip", (7, 43, 4), (3.5, 33, 1.5), 40)):
        sc.render.resolution_x, sc.render.resolution_y = 1000, 640
        cam.data.lens = lens
        e = Vector(eye)
        z = (e - Vector(aim)).normalized()
        x = Vector((0, 0, 1)).cross(z).normalized()
        y = z.cross(x)
        cam.matrix_world = Matrix((x, y, z)).transposed().to_4x4()
        cam.location = e
        sc.render.filepath = os.path.join(out, "m_%s.png" % name)
        bpy.ops.render.render(write_still=True)
    print("LOOK", out)


if __name__ == "__main__":
    main()
