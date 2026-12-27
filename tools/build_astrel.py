# House Astrel's ship, rebuilt with moving parts from its sheet (art/concept/houses/v3/12_astrel.png, one painted view), the
# way Karst's was (build_karst.py). What was good in tools/build_house_scripted.py's is kept: a ball in three crossed
# rings with open gaps, blocks and clamps laid out on each ring's own shape. New: the rings' tilts and sizes fitted to the
# painting (three circles round one middle; the painting itself is up to 90 px out of 2688 from true circles), the
# joints where they cross, real sections, and the ball in eight pieces along its lit seams.
#   blender -b --factory-startup --python tools/build_astrel.py -- [--look <dir>]
# writes art/ship/houses/astrel/v2/astrel.blend.
# Corners are (x starboard, y ahead, h up) in hundredths of a metre from the ball's middle. The small round port in the
# painting is taken as the bow.
import bpy, bmesh, math, os, random, sys
from mathutils import Matrix, Vector

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import ship_parts as sp
from ship_parts import hull, join, pivot

ROOT = os.path.dirname(TOOLS)
ART = os.path.join(ROOT, "art", "ship", "houses", "astrel", "v2")
K, S0, Z0 = 0.01, 0.0, 0.0
sp.setup(K, S0, Z0)
CAM = dict(f=2600.0, at=(1333.9, 1754.3, 447.5), rot=(0.70482, 1.96611, -1.54974), size=(2688, 1512), h0=0.0)
# the rings: the axis each turns round, its radius, half its width along that axis, half its depth
RINGS = {"A": ((-0.2509, 0.2914, 0.9231), 603.0, 45.0, 31.0), "B": ((0.9738, 0.2027, 0.1026), 505.0, 41.0, 28.0), "C": ((0.2462, -0.8167, 0.5219), 462.0, 38.0, 26.0)}
BALL = 262.0


def frame(k):
    """The ring's own axes in the ship's: columns along 0 degrees, along 90, its axis."""
    n = Vector(RINGS[k][0]).normalized()
    a = Vector((0, 1, 0)) - n * n.y
    a.normalize()
    return Matrix((a, n.cross(a), n)).transposed()


FR = {k: frame(k) for k in RINGS}


def place(k, th, r, z, along=0.0):
    """A point on ring k: th round it, r out from the middle, z along its axis, `along` its tangent at th."""
    c, s = math.cos(th), math.sin(th)
    return FR[k] @ Vector((c * r - s * along, s * r + c * along, z)) * K


def crossings(j, k):
    """The two angles on ring j where ring k crosses it, and the same on ring k."""
    d = FR[j].col[2].cross(FR[k].col[2]).normalized()
    out = []
    for q in (d, -d):
        a, b = FR[j].transposed() @ q, FR[k].transposed() @ q
        out.append((math.atan2(a.y, a.x), math.atan2(b.y, b.x)))
    return out


JOINTS = {("A", "B"): crossings("A", "B"), ("A", "C"): crossings("A", "C"), ("B", "C"): crossings("B", "C")}


def near(k, th, lim):
    """Is there a joint within lim radians on ring k?"""
    for (a, b), l in JOINTS.items():
        for x, y in l:
            for r, t in ((a, x), (b, y)):
                if r == k and abs(math.remainder(t - th, math.tau)) < lim:
                    return True
    return False


def section(k):
    """(out from the ring's middle line, along its axis), role of the strip that begins there; stone outside, bronze lips
    along the inner edges, a dark strip of works between them (flat: it is hardly seen)."""
    _, _, w, d = RINGS[k]
    return [((d, -w), "tan"), ((d, w), "tan"), ((-d * 0.52, w), "gold"), ((-d, w + 3.0), "gold"), ((-d, w * 0.66), "dark"),
            ((-d, -w * 0.66), "gold"), ((-d, -w - 3.0), "gold"), ((-d * 0.52, -w), "tan")]


def band(k, n):
    r = RINGS[k][1]
    sec = section(k)
    bm = bmesh.new()
    vs = [[bm.verts.new(place(k, math.tau * i / n, r + p[0], p[1])) for p, _ in sec] for i in range(n)]
    me = bpy.data.meshes.new("band")
    for m in ("tan", "gold", "dark"):
        me.materials.append(sp.role(m))
    for i in range(n):
        a, b = vs[i], vs[(i + 1) % n]
        for j in range(len(sec)):
            f = bm.faces.new((a[j], b[j], b[(j + 1) % len(sec)], a[(j + 1) % len(sec)]))
            f.material_index = ("tan", "gold", "dark").index(sec[j][1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if sum(f.calc_center_median().dot(f.normal) * f.calc_area() for f in bm.faces) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return sp.soft(sp.link(bpy.data.objects.new("band", me)), 25.0)


def block(k, th, half, r0, r1, z0, z1, mat, e=0.0, plain=False):
    """A block on ring k, `half` px either side of th along it; e: its outer face drawn in."""
    o = hull("bl", [place(k, th, r, z, a) for r, i in ((r0, 0), (r1, e)) for z in (z0 + i, z1 - i) for a in (-half + i, half - i)], mat)
    if plain:
        o["plain"] = 1
    return o


def clamp(k, th, half, big=0.0):
    """A bronze collar round the ring: four plates about its section, two straps raised across the outer one."""
    _, r, w, d = RINGS[k]
    g = 5.0 + big
    obs = [block(k, th, half, r + d - 6, r + d + g, -w - g, w + g, "gold", 2.0, not big),
           block(k, th, half, r - d - g * 0.7, r + d, w - 4, w + g, "gold", 0, True), block(k, th, half, r - d - g * 0.7, r + d, -w - g, -w + 4, "gold", 0, True),
           block(k, th, half * 0.92, r - d - g, r - d + 5, -w - g * 0.5, w + g * 0.5, "gold", 0, True)]
    if big:
        for s in (-1, 1):
            t = th + s * half * 0.62 / r
            obs.append(block(k, t, half * 0.16, r + d, r + d + g + 4, -w * 0.8, w * 0.8, "gold", 1.0, True))
    return obs


def arms(j, k, tj, tk):
    """From a joint's clamp on ring j in to ring k: a stub and two pairs of braces lying along ring k."""
    _, rj, wj, dj = RINGS[j]
    _, rk, wk, dk = RINGS[k]
    lo, hi = rk + dk - 6, rj - dj + 6        # (they stop at its outer face, so the rings can tumble clear of them)
    obs = [block(k, tk, 44, lo, hi, -wk * 0.72, wk * 0.72, "gold", 3.0)]
    for s in (-1, 1):
        for z in (-wk * 0.55, wk * 0.55):
            pts = [place(k, tk, r, z + e, s * a) for r, a in ((hi - 2, 40), (hi - 16, 40), (rk + dk + 1, 128), (rk + dk + 9, 128), (rk + dk + 1, 60)) for e in (-6, 6)]
            o = hull("arm", pts, "gold")
            o["plain"] = 1
            obs.append(o)
        obs.append(block(k, tk + s * 118 / rk, 16, rk + dk - 4, rk + dk + 7, -wk * 0.8, wk * 0.8, "gold", 0, True))
    return obs


def ring(k, n, clamps):
    rnd = random.Random(ord(k))
    _, r, w, d = RINGS[k]
    obs = [band(k, n)]
    for i in range(clamps):
        th = math.tau * (i + 0.5) / clamps
        if not near(k, th, 0.2):
            obs += clamp(k, th, 17)
    for (a, b), l in JOINTS.items():
        for x, y in l:
            if a == k:
                obs += clamp(k, x, 34, 5.0) + arms(a, b, x, y)
    # stone blocks standing proud of the rest, and slots of works between
    m = 0
    while m < 9:
        th = rnd.uniform(0, math.tau)
        if near(k, th, 0.24) or abs(math.remainder(th * clamps / math.tau - 0.5, 1.0)) < 0.24:
            continue
        m += 1
        s = rnd.choice((-1, 1))
        if m % 4 == 0:
            obs.append(block(k, th, 26, r + d - 4, r + d + 1.5, -w * 0.24, w * 0.24, "dark", 0, True))
        else:
            obs.append(block(k, th, rnd.uniform(20, 34), r + d * 0.2, r + d + 3.5, s * w * 0.04 if s > 0 else -w - 3, w + 3 if s > 0 else -w * 0.04, "tan", 0, False))
    ob = join("Ring" + k, obs, 0.014)
    pivot(ob, Vector((0, 0, 0)))
    return ob


def octant(name, sy, sz):
    """An eighth of the ball (starboard): its curved face and three flat walls toward the seams, lit violet inside."""
    n, g = 12, 2.6
    bm = bmesh.new()
    vs = {}
    for i in range(n + 1):
        for j in range(n + 1 - i):
            a, b, c = i / n, j / n, (n - i - j) / n
            v = Vector((math.sin(a * math.pi / 2), math.sin(b * math.pi / 2), math.sin(c * math.pi / 2)))
            v = v.normalized() * BALL
            vs[i, j] = bm.verts.new(Vector((v.x + g, sy * (v.y + g), sz * (v.z + g))) * K)
    mid = bm.verts.new(Vector((60, sy * 60, sz * 60)) * K)
    wall = []
    for i in range(n):
        for j in range(n - i):
            bm.faces.new((vs[i, j], vs[i + 1, j], vs[i, j + 1]))
            if i + j < n - 1:
                bm.faces.new((vs[i + 1, j], vs[i + 1, j + 1], vs[i, j + 1]))
    for t in range(n):
        wall += [bm.faces.new((vs[t, 0], vs[t + 1, 0], mid)), bm.faces.new((vs[0, t], vs[0, t + 1], mid)), bm.faces.new((vs[t, n - t], vs[t + 1, n - t - 1], mid))]
    for f in wall:
        f.material_index = 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(sp.role("tan"))
    me.materials.append(sp.role("glow"))
    ob = join(name, [sp.soft(sp.link(bpy.data.objects.new(name, me)), 30.0)], 0.0)
    pivot(ob, Vector((0, 0, 0)))
    return ob


def tube(axis, prof, mat, seg=10):
    return sp.lathe("tube", Vector((0, 0, 0)), axis, prof, seg, mat, 35.0)


def plug(axis, r, seg):
    """A round port: a low dome standing a little proud of the ball, a groove round it, over the end of an axle."""
    top = lambda a: math.sqrt(BALL * BALL - a * a)
    p = [(top(r) - 22, r), (top(r) + 3.5, r), (top(r) + 5.0, r - 2.5), (top(r) + 0.5, r - 6.0), (top(r - 9) + 3.0, r - 9.5), (BALL + 6.0, 0)]
    ax = Vector(axis)
    side = Vector((0, 1, 0)) if abs(ax.y) < 0.5 else Vector((1, 0, 0))
    up = ax.cross(side)
    rod = hull("rod", [(ax * d + side * a + up * e) * K for d in (120, top(r) - 10) for a in (-13, 13) for e in (-13, 13)], "dark")
    rod["plain"] = 1
    return [sp.lathe("plug", Vector((0, 0, 0)), axis, p, seg, "steel", 28.0), rod]


def frame_works():
    """What the ball is built round: an axle to each port, the violet heart. The ports abeam are the wide ones."""
    obs = plug((1, 0, 0), 60, 24) + plug((-1, 0, 0), 60, 24) + plug((0, 0, 1), 36, 18) + plug((0, 0, -1), 36, 18)
    t = math.sqrt(BALL * BALL - 36 * 36)
    ring = [(t - 24, 36), (t + 3.5, 36), (t + 5.0, 33.5), (t + 1.0, 30), (t + 2.0, 25), (t - 24, 23.5), (t - 24, 36)]
    obs.append(sp.lathe("plug", Vector((0, 0, 0)), (0, 1, 0), ring, 20, "steel", 28.0))
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=165 * K)
    h = bpy.context.object
    h.data.materials.append(sp.role("glow"))
    obs.append(sp.soft(h, 40.0))
    return join("Hull", obs, 0.0)


def eye():
    """The gun: a lens on a barrel in the bow port."""
    ob = join("Eye", [tube((0, 1, 0), [(170, 21), (260, 22.5), (264, 20), (263, 15.5)], "steel", 16), tube((0, 1, 0), [(262, 15), (266, 9), (267, 0)], "glow", 16)], 0.0)
    pivot(ob, Vector((0, 2.0, 0)))
    return ob


def feet(name, sy):
    """Two feet folded in the lowest arc of ring B."""
    k = "B"
    _, r, w, d = RINGS[k]
    y = sy * 150
    z = -math.sqrt(r * r - 150 * 150)
    P = lambda x, yy, h: Vector((x, y + yy, z + h)) * K
    st = hull("st", [P(a, b, h) for a in (-16, 16) for b in (-12, 12) for h in (-90, 12)], "dark")
    ft = hull("ft", [P(a * q, b * q, h) for h, q in ((-86, 0.55), (-100, 1.0)) for a in (-78, 78) for b in (-26, 26)], "gold")
    st["plain"] = 1
    ob = join(name, [st, ft], 0.014)
    pivot(ob, P(0, 0, -50))
    ob.location = P(0, 0, -50 + 70)
    return ob


def build():
    sp.start()
    frame_works()
    eye()
    ring("A", 50, 10)
    ring("B", 44, 8)
    ring("C", 40, 8)
    sp.bell("Bell", sp.octagon(-38, 38, -38, 38, 22), 252, 312)
    feet("LegF", 1)
    feet("LegB", -1)
    right = [octant("OctTF_R", 1, 1), octant("OctTB_R", -1, 1), octant("OctUF_R", 1, -1), octant("OctUB_R", -1, -1)]
    bpy.context.view_layer.update()
    for o in right:
        sp.mirror_tree(o)
    sp.root("Astrel")


if __name__ == "__main__":
    ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "astrel.blend"))
    if "--look" in ARGS:
        import sheet_look
        sheet_look.look(ARGS[ARGS.index("--look") + 1], CAM, S0, K)
