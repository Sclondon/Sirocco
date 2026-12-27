# House Rusk's ship (the user, 2026-12-26: "Just do all of them"), from its approved sheet art/concept/houses/v3/09_rusk.png: a
# scrapped-together hauler. A barrel hull in shells with a round hatch in its face, a furnace amidships, eight ball
# tanks with vents and two long tanks held round it by a pair of great hoops and side girders. The near ship runs off
# the picture, so the front comes from the far copy.
#   blender -b --factory-startup --python tools/build_rusk.py -- [--look <dir>]
# writes art/ship/houses/rusk/v2/rusk.blend; then tools/bake_rusk.py paints and exports it. Metres, nose +Y, up +Z.
import math, os, sys
from mathutils import Matrix, Vector
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
import ship_sweep as sw
from ship_parts import hull, cut, join, pivot, lathe, loft
from ship_sweep import sweep, bar, tube

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art", "ship", "houses", "rusk", "v2")
sp.setup(0.01, 0.0, 0.0)
FWD, AFT = Vector((0, 1, 0)), Vector((0, -1, 0))
SHEET = {"sheet": ((-15.5, 5.5, -1.2), (0.0, -1.6, 0.05), (0, 0, 1), 47, (1344, 756)), "far": ((-17.0, 24.0, 2.0), (0, 0, 0), (0, 0, 1), 21, (1344, 1064))}
# the ball tanks: name, centre (starboard), radius, which way the vent looks
TANKS = {"TankA_R": ((2.08, 0.72, 1.62), 1.28, (0.55, -0.62, 0.56)), "TankB_R": ((2.08, 0.72, -1.62), 1.28, (0.55, -0.62, -0.56)),
         "TankC_R": ((2.05, -3.45, 1.60), 1.16, (0.55, -0.62, 0.56)), "TankD_R": ((2.05, -3.45, -1.60), 1.16, (0.55, -0.62, -0.56))}
HOOPS = (-1.02, -1.98)


def rad(r, a, y):
    a = math.radians(a)
    return Vector((r * math.cos(a), y, r * math.sin(a)))


def shell(name, sec, a0, a1, mat="tan", step=14.0, cham=0.03, slant=0.0):
    """A curved plate about the ship's axis: sec corners (y, r) swept from angle a0 to a1; slant: how far its front corners
    draw back toward the plate's edges (metres)."""
    n = max(1, round(abs(a1 - a0) / step))
    ymax = max(y for y, r in sec)
    loops = []
    for i in range(n + 1):
        f = i / n
        b = slant * (2 * f - 1) ** 2
        loops.append([rad(r, a0 + (a1 - a0) * f, y - (b if y > ymax - 0.7 else 0)) for y, r in sec])
    return sweep(name, loops, mat, cham, 32.0)


def ball(name, c, r, d):
    """A ball tank: girdled, its vent a stepped collar round a dark throat."""
    c, d = Vector(c), Vector(d).normalized()
    n = 8
    prof = [(-100 * r * math.cos(math.pi * i / n), 100 * r * math.sin(math.pi * i / n)) for i in range(n)]
    top = math.radians(157)
    prof = [p for p in prof if p[0] < -100 * r * math.cos(top) - 2] + [(-100 * r * math.cos(top), 100 * r * math.sin(top))]
    prof[0] = (prof[0][0], 0.02)
    z = 100 * r * math.cos(math.radians(23))
    obs = [lathe("ball", c, d, prof, 20, "tan", 50),
           lathe("vent", c, d, [(z - 5, 100 * r * 0.40), (z + 11, 100 * r * 0.38), (z + 11, 100 * r * 0.24), (z - 1, 100 * r * 0.17), (z - 1, 0.02)], 10, "steel", 30),
           lathe("girdle", c, d, [(-13, 100 * r * 0.97), (-5, 100 * r * 1.05), (3, 100 * r * 0.97), (-13, 100 * r * 0.97)], 20, "steel", 30)]
    ob = join(name, obs, 0.01)
    pivot(ob, c)
    return ob


def girder(pts, drop, deep, out):
    """A box girder through plan places pts [(x, y)], its rails drop apart, deep wide; bars zigzag on its outer face."""
    obs = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        d = Vector((x1 - x0, y1 - y0, 0)).normalized()
        o = d.cross(Vector((0, 0, 1))).normalized()
        if o.x < 0:
            o = -o
        a, b = Vector((x0, y0, 0)), Vector((x1, y1, 0))
        for z in (drop / 2, -drop / 2):
            obs.append(bar(a + Vector((0, 0, z)) - o * deep / 2 - d * 0.03, b + Vector((0, 0, z)) - o * deep / 2 + d * 0.03, deep, 0.13, (0, 0, 1)))
        n = max(1, round((b - a).length / 0.62))
        for i in range(n):
            p, q = a.lerp(b, i / n), a.lerp(b, (i + 1) / n)
            s = 1 if i % 2 else -1
            obs.append(bar(p + Vector((0, 0, s * drop / 2)) - o * 0.05, q - Vector((0, 0, s * drop / 2)) - o * 0.05, 0.06, 0.07, o))
            if i % 2 == 0:
                obs.append(bar(p + Vector((0, 0, drop / 2)) - o * 0.05, p - Vector((0, 0, drop / 2)) - o * 0.05, 0.05, 0.07, o))
    return obs


def body():
    """The hull; the small works that the one-mesh version leaves out; and what stands on its top and, turned over, under its keel."""
    obs, works, top = [], [], []
    # the two drums' inner bodies, with the front face stepped round its hatch, and the furnace shaft between
    front = lathe("drumF", Vector((0, 2.3, 0)), FWD, [(0, 168), (438, 168), (438, 150), (452, 146), (452, 118), (444, 114), (444, 92), (456, 88), (456, 0.02)], 24, "dark", 30)
    cut(front, lathe("cutter", Vector((0, 5.2, 0)), FWD, [(0, 78), (260, 78)], 20, "black", 40))
    obs.append(front)
    obs.append(lathe("drumB", Vector((0, -4.55, 0)), AFT, [(0, 168), (265, 168), (265, 0.02)], 18, "dark", 30))
    obs.append(lathe("shaft", Vector((0, -4.7, 0)), FWD, [(0, 122), (720, 122)], 14, "dark", 30))
    for a in range(0, 360, 45):          # bars of the furnace's cage
        obs.append(bar(rad(1.56, a, -2.55), rad(1.56, a, -0.45), 0.13, 0.10, rad(1, a, 0)))
    for y in (-2.6, -0.4):
        obs.append(shellring("cage", y, 1.30, 1.66, 0.22, 12))
    # the rear drum's shells, their skirts run out past it
    for a0, a1 in ((17, 163),):
        top.append(shell("aft", [(-4.7, 1.96), (-6.6, 1.97), (-7.42, 1.84), (-7.42, 1.72), (-4.7, 1.72)], a0, a1, step=14.6))
    # collars: a heavy ring with fins where the front drum meets the works, a plain one behind
    obs.append(shellring("collar", 2.42, 1.6, 2.24, 0.42, 24))
    obs.append(shellring("collar", -4.62, 1.6, 2.12, 0.26, 20))
    for a in (28, 58, 122, 152, 212, 238, 302, 328):
        works.append(bar(rad(1.99, a, 2.55), rad(2.06, a, 3.15), 0.05, 0.30, rad(1, a + 90, 0), "steel", True))
    # the hoops, plated, tied by crossed bars
    for y in HOOPS:
        obs.append(shellring("hoop", y, 3.30, 3.72, 0.26, 36))
        for k in (1, -1):
            obs.append(hull("clamp", [Vector((k * x, y + b, z)) for x, zz in ((3.24, 0.62), (3.76, 0.50)) for z in (zz, -zz) for b in (-0.19, 0.19)], "steel"))
    ya, yb = HOOPS[1] + 0.12, HOOPS[0] - 0.12
    for i in range(12):
        a = 30 * i + 15
        if i in (0, 5, 6, 11):          # (behind the side girders)
            continue
        works.append(bar(rad(3.52, a - 12, ya), rad(3.52, a + 12, yb), 0.08, 0.06, rad(1, a, 0)))
        works.append(bar(rad(3.52, a + 12, ya), rad(3.52, a - 12, yb), 0.08, 0.06, rad(1, a, 0)))
        if i % 3 != 2:
            obs.append(bar(rad(3.5, a + 15, ya), rad(3.5, a + 15, yb), 0.13, 0.13, rad(1, a + 15, 0)))
    for a in (62, 118, 242, 298):              # spokes from the shaft to the hoops
        for y in HOOPS[:1]:
            obs.append(bar(rad(1.2, a, y), rad(3.35, a, y), 0.15, 0.15, (0, 1, 0)))
    # the long tanks over and under, in their straps, with a ladder brace down to the collar
    for k in (1,):
        c = Vector((0, -4.05, 2.94 * k))
        cap = [(0, 0.02), (10, 45), (36, 72), (70, 82), (560, 82), (594, 72), (620, 45), (630, 0.02)]
        top.append(lathe("long", c, FWD, cap, 16, "tan", 40))
        for y in (-3.0, 0.0, 1.2):
            top.append(lathe("strap", Vector((0, y, 2.94 * k)), FWD, [(-9, 78), (0, 90), (9, 78), (-9, 78)], 16, "steel", 30))
        top.append(hull("strapbox", [Vector((x, y, (3.72 + z) * k)) for x in (-0.4, 0.4) for y in (-2.35, -0.65) for z in (-0.1, 0.1)], "steel"))
        for x in (-0.42, 0.42):
            top.append(bar(Vector((x, 2.62, 2.0 * k)), Vector((x, 1.72, 3.55 * k)), 0.12, 0.26, (0, 1, 0)))
            top.append(bar(Vector((x, 1.70, 1.2 * k)), Vector((x, 1.70, 3.5 * k)), 0.12, 0.14, (0, 1, 0)))
        for i in range(5):
            f = 0.12 + i * 0.19
            p = Vector((0, 2.62 - 0.9 * f, (2.0 + 1.55 * f) * k))
            top.append(bar(p - Vector((0.42, 0, 0)), p + Vector((0.42, 0, 0)), 0.08, 0.10, (0, 1, 0)))
        # the works along the front drum's top and keel
        top.append(hull("spine", [Vector((x, y, z * k)) for x, z in ((-0.42, 1.7), (0.42, 1.7), (-0.34, 2.13), (0.34, 2.13)) for y in (2.9, 6.55)], "dark"))
        for i in range(5):
            y = 3.2 + i * 0.75
            top.append(bar(Vector((-0.40, y, 2.10 * k)), Vector((0.40, y, 2.10 * k)), 0.12, 0.12, (0, 0, 1)))
    for k in (1, -1):
        # side girders from the front drum round the tanks to the rear drum, through the hoops
        obs += girder([(2.05 * k, 3.85), (3.42 * k, 1.05), (3.42 * k, -0.86)], 0.62, 0.42, k)
        obs += girder([(3.42 * k, -2.15), (3.42 * k, -4.1), (2.1 * k, -5.2)], 0.62, 0.42, k)
        for y0, y1 in ((3.65, 4.25), (-5.45, -4.95)):
            obs.append(hull("block", [Vector((x * k, y, z)) for x in (1.55, 2.22) for y in (y0, y1) for z in (-0.50, 0.50)], "steel"))
        # pipes and boxes in the drums' open sides
        for z, x in ((0.36, 1.68), (0.20, 1.76), (-0.34, 1.70)):
            works.append(tube("pipe", [Vector((x * k, y, z + dz)) for y, dz in ((4.2, 0), (5.0, 0), (5.15, 0.12 if z > 0 else -0.06), (6.3, 0.12 if z > 0 else -0.06))], 0.05, 4))
        for y, z, a, b, h in ((4.65, -0.08, 0.26, 0.17, 0.16), (5.35, -0.05, 0.30, 0.26, 0.12), (6.05, -0.14, 0.24, 0.20, 0.18), (6.45, 0.05, 0.10, 0.34, 0.22), (-6.0, 0.10, 0.34, 0.24, 0.12), (-6.75, -0.08, 0.26, 0.28, 0.14)):
            b_ = hull("box", [Vector((x * k, y + sy * a, z + sz * b)) for x in (1.5, 1.68 + h) for sy in (-1, 1) for sz in (-1, 1)], "steel")
            b_["plain"] = 1
            works.append(b_)
        # arms holding the ball tanks
        for z in (1, -1):
            works.append(bar(rad(2.15, 40 * z if k > 0 else 180 - 40 * z, 2.35), Vector((2.3 * k, 1.7, 1.7 * z)), 0.16, 0.12, (0, 0, 1)))
    for o in obs + top:
        if o.name.startswith(("clamp", "block", "strapbox", "spine")):
            o["plain"] = 1        # (their edges are painted worn: the corners go to the tanks' roundness)
    return obs, works, top


def shellring(name, y, r0, r1, w, seg, c=Vector((0, 0, 0))):
    """A plated ring about the ship's axis (or about c): r0 to r1, w along."""
    rings = [[c + rad(r, 360 * (i + 0.5) / seg, y + b) for r, b in ((r0, -w / 2), (r1, -w / 2), (r1, w / 2), (r0, w / 2))] for i in range(seg)]
    return loft(name, rings, "steel", False, 12)


def bell(name, x, z):
    c = Vector((x, -7.16, z))
    obs = [lathe("bell", c, AFT, [(-4, 46), (8, 48), (30, 44), (33, 44), (33, 36), (6, 27), (6, 0.02)], 12, "steel", 32), lathe("floor", c + Vector((0, -0.065, 0)), AFT, [(0, 26), (1.5, 26)], 10, "glow", 30)]
    ob = join(name, obs, 0.01)
    pivot(ob, c)
    return ob


def gun():
    """The rotary gun behind the hatch."""
    obs = [lathe("drum", Vector((0, 5.35, 0)), FWD, [(0, 60), (50, 60), (58, 50), (58, 0.02)], 10, "steel", 30)]
    for a in (90, 210, 330):
        obs.append(lathe("barrel", rad(0.30, a, 5.65), FWD, [(0, 14), (72, 11), (72, 15), (88, 15), (88, 7), (80, 0.02)], 6, "steel", 40))
    ob = join("Barrel", obs, 0.01)
    pivot(ob, Vector((0, 5.35, 0)))
    return ob


def door():
    n = 8
    arc = [(0.02, 0.76)] + [(0.76 * math.sin(math.pi * i / n), 0.76 * math.cos(math.pi * i / n)) for i in range(1, n)] + [(0.02, -0.76)]
    ob = join("Door_R", [sweep("door", [[Vector((x, y, z)) for x, z in arc] for y in (6.60, 6.72)], "steel", 0, 30, 0.03)], 0.01)
    pivot(ob, Vector((0.38, 6.66, 0)))
    return ob


def build():
    sp.start()
    over = Matrix.Rotation(math.pi, 4, "Y")
    obs, works, top = body()
    join("Hull", obs, 0.02)
    join("Works", works, 0.01)
    sw.again(join("Top", top, 0.02), "Keel", over)
    # the front drum's two shells, a bright band of yellow round their aft edge
    ob = join("ShellU", [shell("shell", [(7.42, 1.62), (7.42, 1.76), (6.6, 1.93), (5.2, 2.0), (2.70, 2.0), (2.70, 1.74), (6.3, 1.74)], 17, 163, step=12.2, slant=0.32)], 0.02)
    pivot(ob, Vector((0, 3.0, 1.9)))
    sw.again(ob, "ShellD", over)
    core = lathe("core", Vector((0, -2.5, 0)), FWD, [(0, 138), (200, 138)], 16, "glow", 40)
    join("Core", [core], 0)
    join("VentGlow", [lathe("lit", Vector((0, 2.8, 0)), FWD, [(0, 171), (360, 171)], 18, "glow", 40), lathe("lit", Vector((0, 5.18, 0)), FWD, [(0, 74), (6, 74)], 14, "glow", 40)], 0)
    gun()
    # one engine mouth, one tank, one door and one leg, each standing where it is needed (painted once, one mesh in the file)
    b = bell("Bell_R", 1.0, 0)
    for n, x, z in (("Bell_L", -1.0, 0), ("BellU", 0, 1.2), ("BellD", 0, -1.2)):
        sw.again(b, n, Matrix.Translation((x - 1.0, 0, z)))
    c0, r0, d0 = TANKS["TankA_R"]
    src = ball("TankA_R", c0, r0, d0)

    def stand(c, r, d, turn):
        z = Vector(d).normalized()
        x = z.cross(Vector((0, 1, 0))).normalized()
        return Matrix.Translation(c) @ (Matrix((x, z.cross(x), z)).transposed() @ Matrix.Rotation(math.radians(turn), 3, "Z") * r).to_4x4()
    home, i = stand(c0, r0, d0, 0).inverted(), 0
    for n, (c, r, d) in TANKS.items():
        for k, side in ((1, "R"), (-1, "L")):
            if n[:-1] + side != "TankA_R":
                i += 1      # (each turned about its vent, so no two show the same patches)
                sw.again(src, n[:-1] + side, stand((c[0] * k, c[1], c[2]), r, (d[0] * k, d[1], d[2]), 100 * i) @ home)
    sw.again(door(), "Door_L", over)
    l = sw.leg("LegF_R", Vector((0.95, 5.0, -1.62)), 2.45, r=0.17)
    for n, x, y in (("LegF_L", -0.95, 5.0), ("LegB_R", 0.95, -6.1), ("LegB_L", -0.95, -6.1)):
        sw.again(l, n, Matrix.Translation((x - 0.95, y - 5.0, 0)))
    sp.root("Rusk")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    if "--look" in args:
        sw.look(args[args.index("--look") + 1], SHEET)
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "rusk.blend"))
