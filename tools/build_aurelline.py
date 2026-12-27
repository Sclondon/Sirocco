# House Aurelline's ship (the user, 2026-12-26: "Just do all of them"), after its approved sheet
# art/concept/houses/v4/03_aurelline.png, one painted view from behind and above: a white bird of a ship, a long beak, drooping
# crescent wings edged in gold, two shoulders with red works in their slots, a row of engines under a gold brow.
#   blender -b --factory-startup --python tools/build_aurelline.py -- [--look <dir>]
# writes art/ship/houses/aurelline/v2/aurelline.blend; then tools/bake_aurelline.py paints and exports it.
# Places are metres: x out to starboard, y ahead, z up. The plan is read off the sheet by undoing its view (the tips well aft,
# 1.4 to 4 m behind the middle); the old model's box and its six engine places are kept (the sheet's near ship has eight).
import math, os, sys
from mathutils import Matrix, Vector
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
from ship_parts import hull, join, pivot, loft, lathe, soft, cut, child
from build_veil import at
import scene_look

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art", "ship", "houses", "aurelline", "v2")
sp.setup(0.01, 750.0, 0.0)
V = lambda x, y, z: Vector((x, y, z))

# the deck: half its width along y, and the height of its gold edge
W_ = [(-7.3, 2.42), (-6.4, 2.62), (-5.4, 2.66), (0.9, 2.70), (1.22, 2.46), (1.5, 2.12), (1.9, 1.74), (2.4, 1.46), (3.1, 1.22), (3.9, 1.06), (4.7, 0.94), (5.7, 0.78), (6.6, 0.56), (7.2, 0.34), (7.5, 0.16)]
ZE_ = [(-7.3, 0.62), (-5.0, 0.52), (-1.0, 0.44), (2.0, 0.42), (4.0, 0.36), (6.0, 0.26), (7.5, 0.14)]
ZT_ = [(-7.3, 0.80), (-6.0, 0.86), (-3.0, 0.86), (0.0, 0.84), (2.0, 0.74), (4.0, 0.58), (6.0, 0.42), (7.5, 0.20)]
# the spine: half width and top
SW_ = [(-3.9, 0.02), (-3.5, 0.18), (-2.8, 0.42), (-1.6, 0.66), (0.0, 0.78), (2.0, 0.78), (4.0, 0.66), (6.0, 0.46), (7.1, 0.24), (7.5, 0.10)]
ST_ = [(-3.9, 0.88), (-3.5, 1.02), (-2.8, 1.22), (-1.6, 1.38), (0.0, 1.42), (2.0, 1.34), (4.0, 1.10), (6.0, 0.70), (7.1, 0.36), (7.5, 0.20)]
# the wing: leading and trailing edges and height along x
LE_ = [(1.55, 1.38), (2.4, 1.24), (3.4, 0.84), (4.6, 0.30), (5.7, -0.36), (6.5, -0.92), (7.05, -1.42)]
TE_ = [(1.55, -6.0), (2.4, -6.35), (2.75, -6.0), (3.2, -5.42), (3.9, -4.74), (4.8, -4.12), (5.8, -3.66), (6.6, -3.52), (7.05, -4.02)]
WZ_ = [(1.55, 0.46), (2.6, 0.44), (3.6, 0.32), (4.6, 0.09), (5.6, -0.28), (6.4, -0.70), (7.05, -1.16)]
PODX = 1.60


def zwing(x):
    return at(WZ_, x)


def deck():
    """The white plate the ship is built on, from beak to brow, a gold rail round its edge."""
    ys = [7.5, 7.2, 6.6, 5.9, 5.2, 4.5, 3.9, 3.4, 3.0, 2.6, 2.25, 1.9, 1.62, 1.4, 1.22, 1.05, 0.9, -1.0, -3.0, -5.0, -6.3, -6.92, -7.3]
    rings = []
    for y in ys:
        w, ze, zt = at(W_, y), at(ZE_, y), at(ZT_, y)
        g = min(0.26, w * 0.45)
        half = [(w - 0.02, ze - 0.17), (w, ze - 0.03), (w - 0.05, ze + 0.05), (w - g, ze + 0.13), (w * 0.52, zt)]
        rings.append([V(x, y, z) for x, z in half] + [V(-x, y, z) for x, z in reversed(half)])
    ob = loft("deck", rings, "tan", angle=33)
    # the channel down the middle of the stern
    ob = cut(ob, hull("ch", [V(x, y, z) for z, k in ((2.0, 1.12), (0.40, 0.9)) for x, y in ((0.44 * k, -3.0), (-0.44 * k, -3.0), (0.36 * k, -4.5), (-0.36 * k, -4.5))], "glass"))
    ob = cut(ob, hull("ch2", [V(x, y, z) for z, k in ((2.0, 1.12), (0.40, 0.9)) for x, y in ((0.36 * k, -4.4), (-0.36 * k, -4.4), (0.36 * k, -7.6), (-0.36 * k, -7.6))], "glass"))
    return soft(ob, 33)


def spine():
    ys = [7.5, 7.1, 6.4, 5.5, 4.4, 3.2, 2.0, 0.8, -0.4, -1.5, -2.4, -3.1, -3.6, -3.9]
    rings = []
    for y in ys:
        w, t = at(SW_, y), at(ST_, y)
        b = at(ZT_, y) - 0.30
        ring = []
        for i in range(13):
            a = math.pi * i / 12
            ca, sa = math.cos(a), math.sin(a)
            ring.append(V(w * (abs(ca) ** 0.8) * (1 if ca >= 0 else -1), y, b + (t - b) * sa ** 0.75))
        rings.append(ring)
    return loft("spine", rings, "tan", angle=33)


def beak():
    """Under the beak: raked white cheeks, then the red works set back under the rail, then the belly."""
    low = lambda y: at(ZE_, y) - 0.15
    a = hull("cheek", [V(x * k, y, z) for k in (1, -1) for x, y, z in ((0.14, 7.44, low(7.4)), (0.50, 6.6, low(6.6)), (0.88, 4.75, low(4.75)), (0.10, 6.95, -0.86), (0.34, 6.4, -0.92), (0.62, 5.0, -0.86), (0.60, 4.55, -0.60), (0.80, 4.35, low(4.4)))])
    b = hull("works", [V(x * k, y, z) for k in (1, -1) for x, y, z in ((0.62, 4.9, 0.12), (0.72, 2.0, 0.16), (0.56, 4.9, -0.66), (0.74, 2.0, -0.66))], "glass")
    f = [hull("slat_f", [V((0.60 + 0.02 * i) * k, y, z) for k in (1, -1) for y in (4.35 - i * 0.42, 4.2 - i * 0.42) for z in (0.12, -0.60)] + [V((0.74 + 0.02 * i) * k, y, z) for k in (1, -1) for y in (4.33 - i * 0.42, 4.22 - i * 0.42) for z in (0.1, -0.5)], "dark") for i in range(4)]
    c = hull("lip", [V(x * k, y, z) for k in (1, -1) for x, y, z in ((0.92, 4.9, -0.58), (0.92, 2.2, -0.58), (0.80, 5.0, -0.80), (0.95, 2.0, -0.84), (0.55, 5.0, -0.90), (0.6, 2.0, -0.96))])
    return [a, b, c] + f


def belly():
    obs = [hull("under", [V(x * k, y, z) for k in (1, -1) for x, y, z in ((2.35, 1.4, 0.2), (1.1, 2.9, 0.15), (2.45, -6.2, 0.28), (1.7, 1.0, -0.28), (0.9, 2.3, -0.62), (1.75, -5.6, -0.10))]),
           ]
    pod = hull("keel", [V(x * k, y, z) for k in (1, -1) for x, y, z in ((1.0, 2.2, -0.45), (1.62, -0.2, -0.35), (1.62, -3.4, -0.25), (1.0, -5.3, -0.10), (0.42, 1.2, -1.05), (0.86, -0.8, -1.42), (0.80, -2.8, -1.40), (0.4, -4.6, -0.78))])
    n = [(1.44, 0.0, -0.62), (1.05, -0.75, -1.22), (1.02, -1.7, -1.24), (1.50, -2.5, -0.52)]
    for k in (1, -1):
        q = [V(x * k, y, z) for x, y, z in n]
        nn = (q[1] - q[0]).cross(q[2] - q[0]).normalized()
        if nn.x * k < 0:
            nn = -nn
        c = sum(q, V(0, 0, 0)) / 4
        pod = cut(pod, hull("red", [c + (p - c) * 1.0 + nn * 0.4 for p in q] + [c + (p - c) * 0.86 - nn * 0.22 for p in q], "glass"))
    obs.append(pod)
    obs.append(hull("keel2", [V(x * k, y, z) for k in (1, -1) for x, y, z in ((0.5, 0.4, -1.1), (0.5, -3.6, -1.0), (0.24, -0.2, -1.42), (0.24, -2.9, -1.42))], "dark"))
    return obs


def shoulder(y0, y1, n):
    """Part of a shoulder: a long drop along the deck, y0 to y1."""
    prof_w = [(-5.5, 0.03), (-4.6, 0.28), (-3.2, 0.52), (-1.6, 0.66), (-0.2, 0.67), (1.0, 0.54), (1.8, 0.32), (2.25, 0.03)]
    prof_h = [(-5.5, 0.04), (-4.6, 0.17), (-3.2, 0.29), (-1.6, 0.37), (-0.2, 0.38), (1.0, 0.31), (1.8, 0.18), (2.25, 0.03)]
    rings = []
    for i in range(n + 1):
        y = y0 + (y1 - y0) * i / n
        w, h = at(prof_w, y), at(prof_h, y)
        x = PODX
        base = at(ZT_, y) - 0.16
        rings.append([V(x + w * math.cos(a) * 1.02, y, base + (h + 0.16) * math.sin(a) ** 0.8 if math.sin(a) > 0 else base) for a in (math.pi * j / 10 for j in range(11))])
    return loft("shoulder", rings, "tan", angle=33)


def body():
    obs = [deck(), spine()] + beak() + belly()
    for o in (shoulder(2.25, -1.62, 8),):
        # a window on the outer side of each shoulder, red inside
        o = cut(o, hull("win", [V(x, y, z) for x, z in ((PODX + 0.36, 1.07), (PODX + 1.0, 1.5), (PODX + 1.0, 0.88), (PODX + 0.36, 0.94)) for y in (0.45, -1.05)], "glass"))
        o = soft(o, 33)
        obs += [o, sp.mirror_body(o)]
    core = hull("slat_neck", [V(PODX + x, y, z) for x in (-0.54, 0.54) for y in (-1.5, -1.80) for z in (0.7,)] + [V(PODX + x, y, 1.09) for x in (-0.32, 0.32) for y in (-1.5, -1.80)], "glass")
    obs += [core, sp.mirror_body(core)]
    # works down the channel
    for i, y in enumerate((-4.3, -4.75, -5.2, -5.65, -6.1, -6.55)):
        h = (0.10, 0.17, 0.12, 0.2, 0.13, 0.17)[i]
        w = (0.24, 0.17, 0.26, 0.2, 0.25, 0.18)[i]
        obs.append(hull("slat_w", [V(x, y + e, z) for x in (-w, w) for e in (-0.15, 0.15) for z in (0.36, 0.40 + h)], "steel"))
    # the engines' room under the brow
    obs.append(hull("room", [V(x * k, y, z) for k in (1, -1) for x, y, z in ((2.36, -5.6, 0.50), (2.36, -5.6, 0.0), (2.30, -6.62, 0.52), (2.30, -6.62, 0.02))], "dark"))
    brow = [V(2.45, -6.2, 0.60), V(2.36, -7.28, 0.62), V(2.42, -6.2, 0.02), V(2.30, -6.95, 0.02), V(2.12, -6.2, 0.6), V(2.10, -7.25, 0.62), V(2.12, -6.2, 0.02), V(2.10, -6.95, 0.02)]
    b = hull("brow", brow, "gold")
    obs += [b, sp.mirror_body(b)]
    return join("Hull", obs, 0.03)


def wing():
    xs = [1.55, 2.4, 2.8, 3.3, 3.9, 4.5, 5.1, 5.7, 6.2, 6.6, 6.9, 7.05]
    rings = []
    for x in xs:
        a, b, z = at(LE_, x), at(TE_, x), zwing(x)
        th = 0.13 + 0.13 * (7.05 - x) / 5.5
        g0, g1 = 0.24, min(0.62, (a - b) * 0.26)
        ch = a - b
        r = [(a, 0.0), (a - 0.05, 0.30), (a - g0, 0.62), (a - ch * 0.40, 1.0), (b + g1, 0.72), (b, 0.36), (b + 0.03, 0.18), (b + 0.10, -0.55), (b + 0.02, -0.75), (b + g1, -0.95), (a - ch * 0.40, -1.0), (a - g0, -0.60)]
        rings.append([V(x, y, z + h * th) for y, h in r])
    w = loft("wing", rings, "tan", angle=33)
    # the gold tip, a spur trailing behind it
    tip = hull("tip", [V(6.98, -1.36, -1.10), V(7.05, -1.44, -1.24), V(6.98, -3.9, -1.06), V(7.05, -4.5, -1.40), V(7.0, -4.42, -1.42), V(6.99, -1.6, -1.34), V(6.98, -3.4, -1.36), V(6.93, -3.6, -1.04), V(6.93, -1.5, -1.05)], "gold")
    ob = join("Wing_R", [w, tip], 0.012)
    pivot(ob, V(2.0, -2.3, 0.44))
    # a flap let into the gold of the trailing edge
    rings = []
    for x in (3.05, 3.5, 4.0, 4.5, 5.0):
        b, z, th = at(TE_, x), zwing(x), 0.13 + 0.13 * (7.05 - x) / 5.5
        rings.append([V(x, b + 0.52, z + 0.80 * th), V(x, b - 0.05, z + 0.46 * th), V(x, b - 0.05, z + 0.24 * th), V(x, b + 0.52, z + 0.55 * th)])
    f = join("Flap_R", [soft(loft("flap", rings, "gold"), 30)], 0.001)
    p = V(4.0, at(TE_, 4.0) + 0.5, zwing(4.0) + 0.12)
    pivot(f, p)
    bpy.context.view_layer.update()
    child(f, ob)
    return ob


def bell(name, x, y):
    p = V(x, y + 0.52, 0.30)
    prof = [(-6, 24), (0, 28), (10, 29), (14, 27.5), (46, 24.5), (47, 21.5), (34, 19), (10, 17), (8, 0)]
    o = lathe("bell", p, (0, -1, 0), prof, 14, "steel", 34)
    fl = lathe("floor", p + V(0, -0.12, 0), (0, -1, 0), [(0, 16.5), (2, 16.5)], 10, "glow", 30)
    ob = join(name, [o, fl], 0.01)
    pivot(ob, p)
    return ob


def lip():
    """The red plate under half the engines."""
    o = hull("lip", [V(x, y, z) for x, y, z in ((0.10, -5.9, 0.0), (2.30, -5.9, 0.0), (0.10, -7.46, -0.04), (0.72, -7.42, -0.04), (0.86, -7.24, -0.04), (2.12, -7.16, -0.04), (0.10, -5.9, -0.13), (2.24, -5.9, -0.13), (0.10, -7.40, -0.11), (0.70, -7.38, -0.11), (0.84, -7.20, -0.11), (2.08, -7.12, -0.11))], "glass")
    ob = join("Lip_R", [o], 0.012)
    pivot(ob, V(1.2, -5.95, -0.06))
    return ob


def gun():
    p = V(0.84, 2.6, -0.30)
    ob = join("Gun_R", [lathe("barrel", p, (0, 1, 0), [(0, 9), (50, 9), (50, 6), (120, 5.5), (120, 7.5), (136, 7.5)], 8, "steel", 30)], 0.001)
    pivot(ob, p)
    return ob


def leg(name, x, y, z0):
    st = hull("strut", [V(x + dx, y + dy, z) for dx in (-0.10, 0.10) for dy in (-0.14, 0.14) for z in (z0, -1.86)], "dark")
    ft = hull("foot", [V(x + dx * k, y + dy * k, z) for dx in (-0.24, 0.24) for dy in (-0.40, 0.40) for z, k in ((-1.86, 0.7), (-2.0, 1.0))], "steel")
    ob = join(name, [st, ft], 0.015)
    pivot(ob, V(x, y, z0))
    ob.location.z += 1.2
    return ob


def build():
    sp.start()
    body()
    c = join("Cowl_R", [shoulder(-1.78, -5.5, 7)], 0.001)
    pivot(c, V(PODX, -5.0, 0.86))
    g = hull("slat_vg", [V(PODX + x, y, z) for x, z in ((-0.54, 0.75), (0.54, 0.75), (-0.33, 1.09), (0.33, 1.09)) for y in (-1.70, -2.5)] + [V(PODX + x, -4.4, 0.88) for x in (-0.1, 0.1)], "glow")
    g2 = hull("slat_vh", [V(x, y, z) for x in (-0.33, 0.33) for y in (-4.1, -6.9) for z in (0.36, 0.425)], "glow")
    vg = join("VentGlow", [g, sp.mirror_body(g), g2], 0.001)
    tops = [wing(), c, lip(), gun(), leg("LegB_R", 1.15, -3.9, -0.6)]
    leg("LegF", 0, 4.9, -0.6)
    for n, x, y in (("BellA_R", 0.34, -7.4), ("BellB_R", 1.02, -7.25), ("BellC_R", 1.70, -7.1)):
        tops.append(bell(n, x, y))
    for o in tops:
        sp.mirror_tree(o)
    sp.root("Aurelline")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "aurelline.blend"))
    if "--look" in args:
        scene_look.look(args[args.index("--look") + 1], "aurelline")
