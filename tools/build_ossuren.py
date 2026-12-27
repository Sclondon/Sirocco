# House Ossuren's ship (the user, 2026-12-26: "Just do all of them"), from its approved sheet art/concept/houses/v3/02_ossuren.png:
# a crescent of bleached bone plates over dark machinery, two horns, a cage of ribs across the middle, a keel in plates with
# gold-lit mouths. It flies lying flat, horns first, the sheet's face up. The sheet is one painted view, so both arms
# are built alike (the near one drawn) and the ribs stand in the middle.
#   blender -b --factory-startup --python tools/build_ossuren.py -- [--look <dir>]
# writes art/ship/houses/ossuren/v2/ossuren.blend; then tools/bake_ossuren.py paints and exports it.
# Places are (t, w, h): t along the arm from the middle (0) to the horn's tip (1), w across from the inner edge (0) to the
# outer (1), h up in shares of the ship's half thickness there.
import math, os, sys
from mathutils import Matrix, Vector
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
import ship_sweep as sw
from ship_parts import hull, cut, join, pivot, lathe
from ship_sweep import sweep, bar, tube, lerps, spline

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art", "ship", "houses", "ossuren", "v2")
sp.setup(0.01, 0.0, 0.0)
OUTER = [(0, -3.40), (1.45, -3.28), (2.85, -2.92), (4.15, -2.30), (5.30, -1.42), (6.25, -0.30), (7.00, 0.98), (7.49, 2.30), (7.30, 3.53)]
INNER = [(0, -0.92), (1.16, -0.82), (2.26, -0.55), (3.27, -0.12), (4.18, 0.44), (5.02, 1.10), (5.82, 1.88), (6.60, 2.72), (7.21, 3.53)]
HALF = [(0, 0.95), (0, 0.95), (0, 0.94), (0, 0.90), (0, 0.82), (0, 0.71), (0, 0.56), (0, 0.35), (0, 0.04)]
SHEET = {"sheet": ((-12.16, -10.43, 28.23), (-0.54, -0.08, -0.29), (-0.074, 0.947, 0.313), 31.5, (1344, 756))}


def at(t, w, h):
    a = abs(t)
    o, i = spline(OUTER, a), spline(INNER, a)
    x, y = i[0] + (o[0] - i[0]) * w, i[1] + (o[1] - i[1]) * w
    return Vector((x if t >= 0 else -x, y, spline(HALF, a)[1] * h))


def stations(t0, t1, step=0.045):
    n = max(1, round(abs(t1 - t0) / step))
    return [t0 + (t1 - t0) * i / n for i in range(n + 1)]


def rough(i, j):
    return math.sin(i * 12.9898 + j * 78.233) * 43758.5453 % 1.0 - 0.5


def plate(name, t0, t1, section, mat="tan", cham=0.035, jag=0.0, seed=0, step=0.06, angle=32.0, end=None):
    """A body along the arm with the corners section (or section(t)); jag: how ragged its ends are (share of the arm)."""
    ts = stations(t0, t1, step)
    f = section if callable(section) else (lambda t: section)
    loops = []
    for i, t in enumerate(ts):
        j = jag if i in (0, len(ts) - 1) else 0.0
        loops.append([at(t + j * rough(k + seed, i), w, h) for k, (w, h) in enumerate(f(t))])
    return sweep(name, loops, mat, cham, angle)


UPPER = [(0.0, -0.10), (0.0, 0.60), (0.09, 0.68), (0.25, 0.70), (0.42, 1.0), (0.49, 0.97), (0.60, 0.44), (0.36, 0.1)]
KEEL = [(0.75, 0.38), (0.92, 0.33), (1.0, 0.04), (0.98, -0.46), (0.82, -0.88), (0.48, -0.95), (0.44, -0.6), (0.70, -0.1)]
UNDER = [(0.0, -0.14), (0.02, -0.52), (0.20, -0.86), (0.40, -0.92), (0.42, -0.5), (0.14, -0.05)]
CORE = [(0.07, 0.30), (0.16, 0.56), (0.44, 0.56), (0.74, 0.22), (0.92, 0.12), (0.92, -0.45), (0.66, -0.74), (0.14, -0.62)]


def ribs(name, ts):
    """Curled bones from the inner edge over the crest and down across the trench to the keel."""
    path = [(0.08, 0.38, 0.8), (-0.02, 0.44, 1.12), (-0.03, 0.66, 1.42), (0.05, 0.75, 1.2), (0.20, 0.71, 0.84), (0.36, 0.92, 0.92), (0.445, 0.97, 1.45), (0.53, 0.82, 1.08),
            (0.61, 0.48, 0.82), (0.70, 0.35, 0.82), (0.785, 0.38, 1.35)]     # (thick at the knuckles, thin in the shaft)
    obs = []
    for t in ts:
        ps = [at(t, w, h) for w, h, k in path]
        across = (at(t + 0.01, 0.4, 0) - at(t - 0.01, 0.4, 0)).normalized()
        loops = []
        for i, (p, (w, h, k)) in enumerate(zip(ps, path)):
            d = (ps[min(i + 1, len(ps) - 1)] - ps[max(i - 1, 0)]).normalized()
            up = across.cross(d).normalized()     # (turns with the bone, so its back stays outward round the curl)
            a, b = across * 0.150 * k, up * 0.135 * k
            loops.append([p + a * math.cos(q) + b * math.sin(q) for q in (math.tau * (j + 0.5) / 6 for j in range(6))])
        obs.append(sweep("rib", loops, "tan", 0, 100, 0.03))
    ob = join(name, obs, 0)
    pivot(ob, at(sum(ts) / len(ts), 0.775, 0.40))
    return ob


def pose(t):
    """The frame a pair of ribs stands in at t: along the arm, across it, up; grown with the arm's width."""
    x = (at(t + 0.01, 0.4, 0) - at(t - 0.01, 0.4, 0)).normalized()
    x.z = 0
    x.normalize()
    k = (at(t, 1, 0) - at(t, 0, 0)).length
    z = Vector((0, 0, 1))
    m = Matrix((x, z.cross(x), z)).transposed() * k
    return Matrix.Translation(at(t, 0.775, 0.40)) @ m.to_4x4()


def body():
    """The hull, and apart from it the small works (bars, pipes) that the one-mesh version leaves to the paint."""
    works = []
    obs = [plate("core", -0.70, 0.70, CORE, "dark", 0, step=0.10)]
    # the keel: a middle piece and two a side, the last flared and open at its end; bone plates below
    obs.append(plate("keel0", -0.155, 0.155, KEEL, jag=0.006, seed=3, step=0.05))
    obs.append(plate("under0", -0.145, 0.145, UNDER, cham=0.0, jag=0.004, seed=31, step=0.09))
    for k in (1, -1):
        obs.append(plate("keel1", 0.166 * k, 0.362 * k, KEEL, jag=0.008 * k, seed=5))

        def big(t):
            f = min(1, max(0, (abs(t) - 0.37) / 0.06))
            return [(w - (0.05 * f if i in (0, 7) else 0), h * (1 + 0.10 * f)) for i, (w, h) in enumerate(KEEL)]
        last = plate("keel2", 0.372 * k, 0.56 * k, big, jag=0.006 * k, seed=9)
        mouth = [at(t * k, w, h) for t, m in ((0.49, 0.62), (0.59, 1.12)) for w, h in ((0.75 - 0.05 * m, 0.24 * m - 0.02), (0.90, 0.24 * m - 0.02), (0.90 + 0.06 * m, -0.05), (0.92, -0.42 * m),
                                                                                         (0.80, -0.66 * m), (0.80 - 0.10 * m, -0.5 * m))]
        cut(last, hull("cutter", mouth, "glow"))
        obs.append(last)
        # the block of machinery past the mouth, hung on struts
        obs.append(plate("block", 0.605 * k, 0.695 * k, [(0.60, 0.62), (0.88, 0.56), (1.05, 0.20), (1.05, -0.40), (0.86, -0.78), (0.60, -0.8)], "dark", 0.05, step=0.05))
        for i in range(5):
            t = (0.614 + 0.0175 * i) * k
            works.append(bar(at(t, 0.70, 0.66), at(t, 0.97, 0.46), 0.05, 0.10, (0, 0, 1), "steel", True))
            works.append(bar(at(t, 1.06, 0.20), at(t, 1.06, -0.36), 0.05, 0.08, (1, 0, 0), "steel", True))
        for w, h in ((0.72, 0.42), (0.97, 0.12), (0.95, -0.38)):
            obs.append(bar(at(0.52 * k, w, h), at(0.62 * k, w, h), 0.10, 0.10, (0, 0, 1), "dark"))
        # the bone plates on its face, and those below
        obs.append(plate("upper1", 0.312 * k, 0.482 * k, UPPER, jag=0.012 * k, seed=11))
        obs.append(plate("upper2", 0.492 * k, 0.694 * k, UPPER, jag=0.010 * k, seed=17))
        obs.append(plate("under1", 0.155 * k, 0.43 * k, UNDER, cham=0.0, jag=0.006 * k, seed=23, step=0.09))
        obs.append(plate("under2", 0.44 * k, 0.690 * k, UNDER, cham=0.0, jag=0.006 * k, seed=29, step=0.09))
        # the trench between plates and keel: bars, a pipe, the gold vessel lying in it
        t = 0.315
        while t < 0.60:
            works.append(bar(at(t * k, 0.52, 0.56), at(t * k, 0.80, 0.30), 0.055, 0.07, (0, 0, 1)))
            t += 0.027
        works.append(tube("pipe", [at(t * k, 0.60, 0.68 if 0.35 < t < 0.59 else 0.45) for t in stations(0.30, 0.62, 0.08)], 0.045, 6))
        obs.append(vessel(k))
        # the gold lining of the keel's open mouth, bulging into the gap before the block
        obs.append(sweep("mouth", [[at(t * k, 0.83 + 0.13 * m * math.cos(a), -0.06 + 0.42 * m * math.sin(a)) for a in (math.tau * i / 8 for i in range(8))]
                                    for t, m in ((0.50, 0.9), (0.55, 1.0), (0.585, 0.85), (0.612, 0.5))], "glow", 0, 60, 0.0))
    # pipes under the ribs
    for w, h, r in ((0.20, 0.60, 0.05), (0.33, 0.60, 0.06), (0.60, 0.40, 0.05), (0.68, 0.34, 0.05)):
        works.append(tube("pipe", [at(t, w, h) for t in stations(-0.32, 0.32, 0.08)], r, 6))
    return obs, works


def vessel(k):
    """The gold tank lying in the trench."""
    loops = []
    for t in stations(0.325, 0.445, 0.02):
        f = (t - 0.325) / 0.12
        r = 0.45 + 0.55 * math.sin(math.pi * (f * 0.94 + 0.03)) ** 0.5
        loops.append([at(t * k, 0.675 + 0.075 * r * math.cos(a), 0.36 + 0.26 * r * math.sin(a)) for a in (math.tau * i / 8 for i in range(8))])
    return sweep("vessel", loops, "glow", 0, 60, 0.0)


def horn():
    """The horn and its root: bone, round, with a ridge down its face, a slot of dark bars on its outer side."""
    def sec(t):
        wide = lerps([(0.0, 0.80), (0.80, 0.80), (0.825, 0.99), (1, 1.0)], t)
        top = [(0.0, 0.0), (0.04, 0.55), (0.17, 0.82), (0.40, 1.02), (0.66, 0.86), (0.92, 0.48), (1.0, 0.0)]
        return [(w * wide, h) for w, h in top + [(w, -h) for w, h in top[-2:0:-1]]]
    ts = [0.703, 0.755, 0.80, 0.825, 0.86, 0.90, 0.935, 0.965, 0.985, 1.0]
    obs = [sweep("horn", [[at(t, w, h) for w, h in sec(t)] for t in ts], "tan", 0, 38, 0.0, 0.03)]
    obs.append(plate("hcore", 0.71, 0.82, [(0.5, 0.5), (0.90, 0.36), (0.90, -0.36), (0.5, -0.5)], "dark", 0.02))
    for q, sd in (([(0.90, 0.62), (1.02, 0.34), (1.02, 0.08), (0.90, 0.10)], 1), ([(0.90, -0.10), (1.02, -0.08), (1.02, -0.34), (0.90, -0.62)], 2)):
        obs.append(plate("outer", 0.715, 0.808, q, "tan", 0.02, jag=0.006, seed=sd))
    t = 0.718
    while t < 0.81:
        obs.append(bar(at(t, 0.76, 0.62), at(t, 0.96, 0.40), 0.035, 0.06, (0, 0, 1)))
        t += 0.016
    ob = join("Horn_R", obs, 0.01)
    pivot(ob, at(0.705, 0.45, 0))
    return ob


def dorsal():
    """The long pale plate standing off the inner edge, on short posts."""
    def sec(t):
        g = math.sin(math.pi * min(1, max(0, (t - 0.315) / 0.30))) ** 0.45
        l = 0.45 + 0.65 * g
        return [(-0.10, 0.50), (-0.13, 0.52 + 0.26 * l), (-0.04, 0.68 + 0.36 * l), (0.08, 0.72 + 0.28 * l), (0.12, 0.76), (0.05, 0.66)]
    obs = [plate("dorsal", 0.315, 0.615, sec, "tan", 0.028, step=0.04, jag=0.004, seed=41)]
    for i in range(5):
        t = 0.375 + i * 0.032
        obs.append(bar(at(t, 0.0, 0.40), at(t, -0.01, 0.75), 0.05, 0.05, (0, 1, 0), "dark"))
    ob = join("Dorsal_R", obs, 0.01)
    pivot(ob, at(0.60, 0.05, 0.66))
    return ob


def gun():
    x, y = 4.55, 0.12
    obs = [lathe("barrel", Vector((x, y - 0.95, -0.12)), (0, 1, 0), [(0, 9), (30, 9), (34, 6.5), (78, 6.5), (78, 5), (104, 5), (104, 7), (118, 7), (118, 3.5), (108, 3.5)], 10, "steel", 30)]
    obs.append(hull("cheek", [Vector((x + a, y - 0.9 + b, -0.12 + c)) for a in (-0.13, 0.13) for b in (0, 0.42) for c in (-0.1, 0.1)], "dark"))
    ob = join("Gun_R", obs, 0.012)
    pivot(ob, Vector((x, y - 0.6, -0.12)))
    return ob


def bell(name, x):
    y = -3.20
    c = Vector((x, y, -0.20))
    d = (y + 3.53) * 100
    obs = [lathe("bell", c, (0, -1, 0), [(-18, 40), (6, 40), (10, 36), (d, 33), (d, 27), (2, 20), (2, 0.4)], 14, "steel", 32),
           lathe("floor", c + Vector((0, -0.03, 0)), (0, -1, 0), [(0, 19), (1.5, 19)], 10, "glow", 30)]
    ob = join(name, obs, 0.01)
    pivot(ob, c)
    return ob


def build():
    sp.start()
    obs, works = body()
    join("Hull", obs, 0.02)
    join("Works", works, 0.01)
    # light behind the ribs and in the horns' joints, seen in a fold
    lit = [plate("lit", -0.30, 0.30, [(0.10, 0.50), (0.17, 0.60), (0.43, 0.60), (0.72, 0.27), (0.70, 0.2), (0.2, 0.3)], "glow", 0, step=0.1)]
    lit += [plate("lit", 0.690 * k, 0.702 * k, [(0.16, 0.60), (0.66, 0.60), (0.66, -0.6), (0.16, -0.6)], "glow", 0) for k in (1, -1)]
    join("VentGlow", lit, 0)
    ribs("Rib0", [0.0])
    # one pair of ribs stands six times; so do the mouths, guns and legs
    pair = ribs("RibA_R", [0.046, 0.092])
    home = pose(0.069).inverted()
    for n, t in (("RibA_L", -0.069), ("RibB_R", 0.161), ("RibB_L", -0.161), ("RibC_R", 0.253), ("RibC_L", -0.253)):
        sw.again(pair, n, pose(t) @ home)
    for o in (horn(), dorsal()):
        sp.mirror_tree(o)
    b, g, l = bell("Bell_R", 1.0), gun(), sw.leg("Leg_R", at(0.50, 0.52, -0.80), 0.75, r=0.10)
    sw.again(b, "Bell_L", Matrix.Translation((-2.0, 0, 0)))
    sw.again(b, "BellC", Matrix.Translation((-1.0, 0, 0)))
    sw.again(g, "Gun_L", Matrix.Translation((-9.1, 0, 0)))
    p = at(0.50, 0.52, -0.80)
    sw.again(l, "Leg_L", Matrix.Translation((-2 * p.x, 0, 0)))
    sw.again(l, "Leg_C", Matrix.Translation(at(0.0, 0.66, -0.86) - p))
    sp.root("Ossuren")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    if "--look" in args:
        sw.look(args[args.index("--look") + 1], SHEET)
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "ossuren.blend"))
