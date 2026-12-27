# House Solenne's ship (the user, 2026-12-26: "Just do all of them"), from its approved sheet art/concept/houses/v2/08_solenne.png:
# a split white tower standing through a ring of fourteen petals, each two slabs over a dark, lit seam with an orange
# panel let into it, held by a dark ring and four arms. It flies standing, as drawn.
#   blender -b --factory-startup --python tools/build_solenne.py -- [--look <dir>]
# writes art/ship/houses/solenne/v2/solenne.blend; then tools/bake_solenne.py paints and exports it. Metres, nose +Y, up +Z.
# The petals stand either side of the centre line, so none is cut by it: seven a side, 1 at the nose.
import math, os, sys
from mathutils import Matrix, Vector
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
import ship_sweep as sw
from ship_parts import hull, cut, join, pivot, lathe
from ship_sweep import sweep, bar

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art", "ship", "houses", "solenne", "v2")
sp.setup(0.01, 0.0, 0.0)
SHEET = {"sheet": ((5.4, 20.5, 7.0), (0.35, 0.0, -0.1), (0, 0, 1), 39, (1344, 756))}
STEP = 360.0 / 14
HINGE = 2.95             # where a petal turns on the ring
# a petal's outline: how far out from the tower's axis, half its width there
LEAF = [(2.80, 0.47), (3.35, 0.62), (4.75, 0.93), (5.98, 0.52)]


def phi(i):
    """The way petal i (1..7) points: degrees from the nose, to starboard."""
    return STEP * (i - 0.5)


def place(a, r, q, z):
    """r out from the axis along the way a, q across it, z up."""
    a = math.radians(a)
    return Vector((r * math.sin(a) + q * math.cos(a), r * math.cos(a) - q * math.sin(a), z))


def slab(name, a, outline, z0, z1, mat, cham=0.05, low=0.0):
    """A flat plate with the outline [(r, q)]; its top edge cut by cham, its lower one by low."""
    return sweep(name, [[place(a, r, q, z) for r, q in outline] for z in (z0, z1)], mat, 0, 20, cham, low)


def leaf(k=1.0, r0=None, r1=None):
    pts = [(r, q * k) for r, q in LEAF]
    if r0 is not None:
        pts[0] = (r0, pts[0][1])
        pts[-1] = (r1, pts[-1][1])
    return [(r, -q) for r, q in pts] + [(r, q) for r, q in reversed(pts)]


def petal(i):
    a = phi(i)
    obs = [slab("top", a, leaf(), 0.09, 0.34, "tan", 0.05, 0.0),
           slab("under", a, leaf(0.96, 2.92, 5.93), -0.31, -0.09, "tan", 0.0, 0.06),
           slab("seam", a, leaf(0.86, 2.95, 5.80), -0.10, 0.10, "dark", 0.0),
           # the orange panel: broad by the head, a step, then the long tongue
           slab("panel", a, [(3.28, -0.40), (3.72, -0.40), (3.86, -0.29), (4.98, -0.29), (4.98, 0.29), (3.86, 0.29), (3.72, 0.40), (3.28, 0.40)], 0.32, 0.385, "gold", 0.02),
           # the head block, stepping up to the ring, an orange inset in its face
           hull("head", [place(a, r, q * k, z) for r, z, q in ((2.72, -0.20, 0.34), (2.72, 0.60, 0.29), (3.02, 0.62, 0.29), (3.50, 0.42, 0.25), (3.50, 0.30, 0.25), (3.3, -0.2, 0.34)) for k in (-1, 1)], "tan"),
           slab("face", a, [(2.695, -0.16), (2.695, 0.16), (2.76, 0.16), (2.76, -0.16)], 0.02, 0.46, "gold", 0.0)]
    if i == 7:
        # the engine: a wide slot in the seam of the two petals astern
        c = place(a, 5.72, 0, 0.0)
        q = [(5.60, -0.52), (5.60, 0.30), (5.86, 0.27), (5.86, -0.49)]
        obs.append(slab("engine", a, q, -0.10, 0.10, "steel", 0.0))
        obs.append(slab("fire", a, [(5.80, -0.44), (5.80, 0.22), (5.872, 0.21), (5.872, -0.43)], -0.06, 0.06, "glow", 0.0))
    ob = join("Petal%d_R" % i, obs, 0.02)
    pivot(ob, place(a, HINGE, 0, 0))
    return ob


def at(rows, z):
    return sw.lerps(rows, z)


def half(name, zs, w, d, cx=0.28, x0=0.11, mat="tan"):
    """Half the tower (starboard): between the slit at x0 and w(z), d(z) fore and aft, its corners cut."""
    loops = []
    for z in zs:
        a, b = at(w, z), at(d, z)
        c = cx * a
        loops.append([Vector(p) for p in ((x0, -b, z), (a - c, -b, z), (a, -b + c, z), (a, b - c, z), (a - c, b, z), (x0, b, z))])
    return sweep(name, loops, mat, 0.03, 20, 0.04)


W = [(0.45, 1.06), (1.0, 0.98), (3.0, 0.70), (3.97, 0.60)]
D = [(0.45, 1.10), (1.0, 1.02), (3.0, 0.76), (3.97, 0.66)]


def tower():
    """The upper tower's starboard half: the slab, plates stepping up its faces, buttresses at its foot."""
    obs = [half("slab", (0.45, 1.0, 3.0, 3.97), W, D)]
    up = lambda rows, z, g: at(rows, z) + g
    for s in (1, -1):
        # two plates on its face fore and aft, the lower one lapped over the higher; the slit runs between the halves
        for z1, g, x1, x2 in ((3.30, 0.055, 0.24, 0.90), (2.35, 0.13, 0.36, 0.74)):
            pts = []
            for z, x in ((0.5, x2), (z1 - 0.28, x2), (z1, x2 - 0.22)):
                for xx in (x1, x):
                    f = xx * at(W, z) if xx != x1 else x1
                    pts += [Vector((f, s * (at(D, z) + g), z)), Vector((f, s * (at(D, z) - 0.06), z))]
            obs.append(hull("plate", pts, "tan"))
        # the foot's fins beside the slit, a dark window in each
        obs.append(hull("fin", [Vector((x, s * y, z)) for x in (0.17, 0.47) for y, z in ((0.9, 0.2), (1.62, 0.2), (1.62, 0.42), (1.22, 1.35), (0.9, 1.45))], "tan"))
        obs.append(hull("window", [Vector((x, s * y, z)) for x in (0.23, 0.41) for y, z in ((1.05, 1.50), (1.135, 1.50), (1.05, 1.72), (1.115, 1.72))], "dark"))
    # the great buttress on its side, an orange panel down its back
    obs.append(hull("buttress", [Vector((x, y * k, z)) for k in (-1, 1) for x, y, z in ((0.8, 0.52, 0.15), (1.72, 0.50, 0.15), (1.72, 0.50, 0.40), (1.18, 0.36, 2.05), (1.0, 0.36, 2.20), (0.7, 0.36, 2.2))], "tan"))
    n = Vector((1.65, 0, 0.54)).normalized() * 0.03
    q = [Vector((x, y, z)) for x, y, z in ((1.655, -0.33, 0.60), (1.655, 0.33, 0.60), (1.215, 0.22, 1.945), (1.215, -0.22, 1.945))]
    obs.append(hull("inlay", [p + n for p in q] + [p - n * 2 for p in q], "gold"))
    # a plate on the side, over the buttress
    obs.append(hull("side", [Vector((x, y * k, z)) for k in (-1, 1) for x, y, z in ((0.80, 0.42, 1.9), (0.98, 0.42, 1.9), (0.79, 0.40, 3.35), (0.60, 0.40, 3.35), (0.745, 0.26, 3.58), (0.6, 0.26, 3.58))], "tan"))
    ob = join("Tower_R", obs, 0.02)
    pivot(ob, Vector((0.5, 0, 0.45)))
    return ob


def foot(name, s):
    """A quarter of the lower tower: a tapering prong, stepped, that swings out as a foot."""
    w = [(-3.97, 0.46), (-3.70, 0.60), (-2.3, 0.83), (-0.45, 0.98)]
    lo = [(-3.97, 0.17), (-3.70, 0.12), (-0.45, 0.11)]
    loops = []
    for z in (-3.97, -3.70, -2.3, -0.45):
        a, b, x0 = at(w, z), at(w, z) * 1.04, at(lo, z)
        c = 0.26 * a
        ring = [(x0, x0, z), (a, x0, z), (a, b - c, z), (a - c, b, z), (x0, b, z)]
        loops.append([Vector((x, s * y, zz)) for x, y, zz in ring])
    obs = [sweep("prong", loops, "tan", 0.025, 20, 0.03)]
    # a plate down each outer face
    pl = lambda z: at(w, z)
    obs.append(hull("plate", [Vector((pl(z) + g, s * y * pl(z), z)) for z, ys in ((-0.5, (0.2, 0.62)), (-2.5, (0.2, 0.62)), (-2.95, (0.2, 0.42))) for y in ys for g in (-0.05, 0.05)], "tan"))
    obs.append(hull("plate", [Vector((x * pl(z), s * (pl(z) * 1.04 + g), z)) for z, xs in ((-0.5, (0.2, 0.62)), (-1.9, (0.2, 0.62)), (-2.35, (0.2, 0.42))) for x in xs for g in (-0.05, 0.05)], "tan"))
    ob = join(name, obs, 0.018)
    pivot(ob, Vector((0.55, s * 0.55, -0.55)))
    return ob


def portal(s):
    """The gilt work at the foot of the slit, fore (s 1) and aft: a tall door of ribs between the fins."""
    out = []
    y = lambda z: at(D, z)
    for x0, x1, z0, z1, g in ((0.0, 0.165, 0.46, 1.30, 0.05), (0.0, 0.10, 1.28, 1.95, 0.045), (0.105, 0.150, 0.50, 1.42, 0.10), (0.03, 0.07, 0.50, 1.75, 0.10)):
        for k in ((1,) if x0 == 0 else (1, -1)):
            xs = (-x1, x1) if x0 == 0 else (x0 * k, x1 * k)
            out.append(hull("gilt", [Vector((x, s * (y(z) + q), z)) for x in xs for z in (z0, z1) for q in (-0.03, g)] + ([Vector(((xs[0] + xs[1]) / 2, s * (y(z1) + g * 0.6), z1 + 0.12))] if x0 else []), "gold"))
    return out


def ring_(name, seg, r0, r1, z0, z1, mat="dark", cham=0.0, turn=0.0):
    rings = [[place(turn + 360.0 * (i + 0.5) / seg, r, 0, z) for r, z in ((r0, z0), (r1, z0), (r1, z1), (r0, z1))] for i in range(seg)]
    return sp.loft(name, rings, mat, False, 10)


def body():
    """The ring, its arms and the collar the tower stands in."""
    obs = [ring_("ring", 14, 2.45, 3.02, -0.17, 0.17), ring_("rim", 14, 2.40, 2.60, -0.26, 0.24, "steel")]
    for i in range(14):
        a = STEP * i
        obs.append(hull("knuckle", [place(a, r, q, z) for r, w, h in ((2.55, 0.26, 0.24), (3.32, 0.30, 0.18)) for q in (-w, w) for z in (-h, h)], "dark"))
        b = bar(place(a, 2.62, 0, 0.26), place(a, 3.28, 0, 0.20), 0.20, 0.07, (0, 0, 1))
        obs.append(b)
    for a in (51.4, 128.6, 231.4, 308.6):
        obs.append(hull("arm", [place(a, r, q, z) for r, w, h in ((1.0, 0.24, 0.20), (2.5, 0.19, 0.15)) for q in (-w, w) for z in (-h, h)], "dark"))
        for q in (-0.17, 0.17):
            obs.append(bar(place(a, 1.3, q, 0.19), place(a, 2.45, q, 0.17), 0.07, 0.08, (0, 0, 1)))
    # the collar: stepped eight-sided blocks over a lit band
    for r0, r1, z0, z1, m in ((1.42, 1.42, -0.42, -0.10, "tan"), (1.30, 1.30, -0.12, 0.02, "dark"), (1.40, 1.46, 0.02, 0.16, "tan"), (1.46, 1.36, 0.16, 0.34, "tan"), (1.22, 1.22, 0.32, 0.47, "dark"), (1.18, 1.05, -0.60, -0.40, "dark")):
        obs.append(sweep("collar", [[place(45 * i + 22.5, r, 0, z) for i in range(8)] for r, z in ((r0, z0), (r1, z1))], m, 0, 20, 0.03 if m == "tan" else 0.0))
    return obs


def gun():
    """One long lance lying in the ring, that runs out between the two first petals."""
    obs = [lathe("barrel", Vector((0, 2.05, 0.0)), (0, 1, 0), [(0, 13), (60, 13), (66, 8), (150, 7), (150, 10), (168, 10), (168, 5), (160, 0.02)], 10, "steel", 30),
           hull("cradle", [Vector((x, y, z)) for x in (-0.20, 0.20) for y in (2.12, 2.52) for z in (-0.19, 0.19)], "dark")]
    ob = join("Gun", obs, 0.012)
    pivot(ob, Vector((0, 2.1, 0)))
    return ob


def build():
    sp.start()
    join("Hull", body(), 0.02)
    # the light in the slits: a slab through the tower fore and aft, and one across the foot
    def sheet(zs, rows, cross):
        return sweep("lit", [[Vector((y, x, z) if cross else (x, y, z)) for x, y in ((-0.05, -b), (0.05, -b), (0.05, b), (-0.05, b))] for z, b in zip(zs, rows)], "glow", 0, 20, 0.0)
    join("Core", [sheet((0.40, 1.0, 3.0, 3.88), (0.98, 0.90, 0.64, 0.55), False), sheet((-3.60, -2.3, -0.5), (0.40, 0.66, 0.80), False), sheet((-3.60, -2.3, -0.5), (0.40, 0.66, 0.80), True)]
        + portal(1) + portal(-1), 0.012)
    # two petals painted, twelve standing (the two astern carry the engines and are their own); one tower half, one foot
    sp.mirror_tree(petal(7))
    two = petal(1), petal(2)
    turn = lambda a: Matrix.Rotation(math.radians(a), 4, "Z")
    for i in range(1, 7):
        for k, side in ((1, "R"), (-1, "L")):
            j = i % 2 if k < 0 else 1 - i % 2
            if not (k > 0 and i < 3):
                sw.again(two[j], "Petal%d_%s" % (i, side), turn(phi(j + 1) - k * phi(i)))
    sw.again(tower(), "Tower_L", turn(180))
    f = foot("FootF_R", 1)
    for n, a in (("FootF_L", 90), ("FootB_L", 180), ("FootB_R", 270)):
        sw.again(f, n, turn(a))
    gun()
    sp.root("Solenne")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    if "--look" in args:
        sw.look(args[args.index("--look") + 1], SHEET)
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "solenne.blend"))
