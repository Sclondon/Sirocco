# House Lirr's ship (the user, 2026-12-26: "Just do all of them"), built from its approved sheet
# art/concept/houses/v2/10_lirr.png: a black stone hull split at bow and stern, four great crystals strapped along its back,
# copper ribs clasping its flanks, a domed swelling either side, dark fretwork in the split round its waist. The sheet is
# one painting: its camera was worked out from the hull's corners (art/ship/houses/lirr/v2/sheet_camera.txt), every corner
# below read back through it, and `--look <dir>` renders the model from there. In a fold the crystals rise out of their
# cradles and blaze, the ribs lift like gills; the ribs steer too, the domes lift off a lance each to fire.
#   blender -b --factory-startup --python tools/build_lirr.py -- [--look <dir>]
# writes art/ship/houses/lirr/v2/lirr.blend; then tools/bake_lirr.py paints and exports it.
# Places are (s, u, h) in centimetres: s from the bow, u out from the centre line, h up from the middle.
import math, os, sys
from mathutils import Vector
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
from ship_parts import cut, join, pivot, lathe, loft
from build_rhime import P, body, box, plain, other, flat

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art", "ship", "houses", "lirr", "v2")
CAM_FILE = os.path.join(ART, "sheet_camera.txt")
sp.setup(0.01, 750.0, 0.0)
BEV = 0.026


def rib(s, path, w, t, mat, w1=None):
    """A bent bar at s, its path (u, h) from the hull's back down its flank: w along the ship, t thick."""
    rings = []
    n = len(path)
    for i, (u, h) in enumerate(path):
        a, b = path[max(i - 1, 0)], path[min(i + 1, n - 1)]
        d = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        k = Vector((-d.y, d.x)) * t / 2
        ww = (w if w1 is None else w + (w1 - w) * i / (n - 1)) / 2
        rings.append([P(s - ww, u + k.x, h + k.y), P(s + ww, u + k.x, h + k.y), P(s + ww, u - k.x, h - k.y), P(s - ww, u - k.x, h - k.y)])
    return sp.soft(loft("rib", rings, mat), 24)


def crystal(name, s0, s1, h, w, t, tip0, tip1, straps, lean=0.0):
    """A six-sided crystal lying along the back from s0 (its long point) to s1, held by copper straps."""
    hexa = [(1.0, 0.0), (0.56, 1.0), (-0.56, 1.0), (-1.0, 0.0), (-0.62, -1.0), (0.62, -1.0)]
    z = lambda s: h + lean * (s - s0) / (s1 - s0)
    pts = [(s, u * w, z(s) + v * t) for s in (s0 + tip0, s1 - tip1) for u, v in hexa]
    pts += [(s0, 0, z(s0) - t * 0.35), (s0 + tip0 * 0.35, w * 0.45, z(s0) - t * 0.5), (s1, 0, z(s1) - t * 0.1), (s1 - tip1 * 0.3, -w * 0.5, z(s1) + t * 0.1)]
    obs = [plain(body("crystal", pts, "glass"))]
    for s in straps:
        for d in (-6, 6):
            k = 1.13
            obs.append(plain(body("strap", [(s + d + e, u * w * k, z(s) + v * t * k) for e in (-4.6, 4.6) for u, v in hexa], "gold")))
    ob = join(name, obs, 0.001)
    pivot(ob, P((s0 + s1) / 2, 0, h - t))
    return ob


def bow():
    a, b, c = (26, 75, 107), (3, 88, -3), (384, 89, 87)
    ob = body("slab", [a, b, c, flat(a, b, c, 384, -6), (24, 38, 113), (6, 38, -3), (225, 36, 95), (384, 27, 88), (384, 27, -6), (225, 27, -6)])
    cut(ob, box("c", -10, 14, 34, 52, -10, 58, "black"))
    top = join("Bow_R", [ob, plain(body("lip", [(5, 40, -4), (5, 80, -4), (22, 40, -4), (22, 80, -4), (8, 42, -10), (8, 76, -10), (22, 42, -10), (22, 76, -10)], "steel"))], BEV)
    pivot(top, P(330, 60, 40))
    a, b, c = (4, 90, -26), (1, 85, -86), (186, 95, -43)
    lo = [body("lower", [a, b, (4, 38, -26), (1, 38, -94), c, (271, 101, -52), (380, 139, -43), (380, 139, -52), (180, 87, -101), (361, 95, -108), (380, 94, -109), (380, 27, -43), (380, 27, -112), (180, 34, -104)])]
    lo = join("BowLo_R", lo, BEV)
    pivot(lo, P(330, 60, -70))
    return top, lo


def flank():
    """Starboard half of the hull that stands still."""
    obs = [
        body("deck", [(402, 27, 92), (402, 88, 92), (402, 97, -8), (402, 27, -8), (745, 27, 98), (745, 88, 97), (745, 104, -8), (745, 27, -8)]),
        body("deck2", [(740, 27, 98), (740, 90, 97), (745, 110, 40), (1190, 112, 40), (1190, 96, 97), (1190, 0, 98), (836, 0, 98), (740, 27, 20), (1190, 0, 20), (836, 0, 20)]),
        body("step", [(772, 86, 97), (786, 118, 96), (762, 128, 52), (762, 86, 40), (1010, 118, 98), (1010, 142, 52), (1010, 86, 97), (1010, 86, 40)]),
        # the tower
        body("tower", [(706, 28, 97), (706, 82, 97), (832, 28, 168), (832, 53, 168), (1168, 53, 157), (1168, 28, 157), (1285, 62, 88), (1285, 28, 88), (800, 106, 97), (1190, 104, 97)]),
        # the flared skirt and the side deck
        body("skirt", [(232, 94, -6), (387, 141, -14), (533, 146, -18), (533, 90, 15), (386, 90, 19), (240, 94, -13), (387, 141, -21), (533, 146, -25), (533, 90, -20), (386, 90, -16)]),
        body("shelf", [(533, 146, -18), (708, 171, -18), (722, 96, 26), (533, 90, 15), (533, 146, -25), (708, 171, -25), (722, 96, -10), (533, 90, -12)]),
        body("shelf2", [(708, 171, -18), (886, 285, 2), (958, 306, 3), (958, 110, 56), (722, 96, 30), (708, 171, -25), (886, 285, -5), (958, 306, -5), (958, 110, 20), (722, 96, -10)]),
        # below the split
        body("low1", [(383, 140, -43), (708, 172, -46), (383, 140, -52), (708, 172, -56), (383, 94, -110), (540, 80, -132), (753, 62, -160), (383, 0, -112), (753, 0, -165), (383, 0, -50), (753, 0, -50), (753, 180, -44), (753, 180, -56)]),
        body("low2", [(706, 171, -46), (886, 287, -32), (958, 314, -30), (1096, 317, -31), (886, 287, -41), (958, 314, -40), (1096, 317, -41), (1262, 104, -30), (1262, 100, -44), (753, 62, -160), (928, 48, -188), (1077, 88, -138),
                      (706, 0, -46), (1262, 0, -30), (753, 0, -165), (964, 0, -202), (985, 22, -199), (1172, 0, -152), (1172, 60, -120), (1262, 0, -110)]),
        # the stern: two halves above, two below, the slot between
        body("tailU", [(1180, 36, 99), (1180, 88, 97), (1260, 81, 95), (1499, 70, 86), (1474, 36, 94), (1486, 98, 7), (1486, 36, 7), (1180, 112, 18), (1180, 36, 18)]),
        body("tailL", [(1200, 110, -30), (1472, 90, -22), (1464, 70, -76), (1200, 92, -112), (1200, 36, -118), (1464, 36, -80), (1472, 36, -22), (1200, 36, -30)]),
        # dark guts behind the fretwork
        plain(body("guts", [(236, 86, -8), (236, 86, -44), (384, 128, -14), (384, 128, -46), (706, 160, -14), (706, 160, -50), (706, 0, -8), (236, 20, -8), (236, 20, -44), (706, 0, -50)], "dark")),
        plain(body("guts2", [(700, 156, -20), (700, 156, -48), (888, 274, -2), (888, 274, -36), (962, 304, 0), (962, 304, -36), (1090, 306, 2), (1090, 306, -36), (1240, 100, 10), (1240, 100, -36), (700, 0, 10), (1240, 0, 10), (700, 0, -48), (1240, 0, -36),
                             (1130, 128, 78), (960, 140, 66)], "dark")),
        plain(box("notch", 382, 405, 26, 82, -8, 84, "dark")),
        plain(box("chan", 60, 500, 30, 84, -30, -4, "dark")),
        plain(box("gutsT", 1236, 1452, 40, 82, -26, 12, "dark")),
    ]
    # the notch beside the wing cases, a square eye in the flank
    obs += [plain(box("fret", 385, 402, 78, 86.5, h, h + 5, "gold")) for h in (6, 18, 34, 62)]
    for s, u, h, w, d in ((330, 121, -40, 5, 4), (450, 138, -43, 6, 4), (806, 232, -38, 6, 4)):
        obs.append(plain(box("post", s, s + w, u - 20, u + d, h, h + 24, "steel")))
    # the lower dome
    obs.append(dome("under", 852, 182, -92, 88, 52, 36, False))
    # the ribs' feet, curling under the keel
    for i in range(7):
        s = 535 + 30 * i
        obs.append(rib(s, [(150 + 4 * i, -52 - 0.5 * i), (122 + 3 * i, -78 - 2 * i), (100 + i, -106 - 3 * i), (78, -137 - 4 * i), (46, -150 - 4 * i)], 9, 14, "steel"))
    return other(obs)


def dome(name, s, u, h, a, b, c, up=True):
    """A flattened ellipsoid's outer half, leaning out a little, on a rim."""
    n, m = 16, 5
    k = 1 if up else -1
    rings = []
    for j in range(m + 1):
        t = j / m * math.pi / 2
        r, z = math.cos(t), math.sin(t)
        if j == m:
            r = 0.02
        rings.append([P(s + a * r * math.cos(math.tau * i / n), u + b * r * math.sin(math.tau * i / n) * (0.97 if up else 1), h + k * (c * z - 0.26 * b * r * math.sin(math.tau * i / n))) for i in range(n)])
    foot = [p - Vector((0, 0, 0.16 * k)) for p in rings[0]]
    return loft(name, [foot] + rings, "tan", angle=50)


def spine():
    """What lies across the centre line: the cradles' floor, the hump between crystals, the crown's grille."""
    obs = [
        body("keelcore", [(60, 30, -8), (60, 30, -44), (520, 34, 84), (420, 30, 82), (232, 28, 78), (232, 28, -44), (840, 30, 96), (840, 30, -44), (520, 30, -44)], "dark", True),
        body("hump", [(446, 25, 90), (452, 21, 121), (500, 21, 133), (508, 25, 100), (440, 40, 88), (512, 40, 95), (455, 34, 112), (500, 34, 122)], "tan", True),
        body("cradle", [(508, 28, 90), (508, 27, 104), (830, 27, 110), (830, 28, 90)], "tan", True),
        body("cradle3", [(238, 27, 78), (238, 26, 88), (442, 26, 94), (442, 27, 78)], "tan", True),
        body("crown", [(836, 29, 97), (836, 29, 162), (1166, 29, 153), (1282, 29, 87), (846, 29, 166)], "tan", True),
        body("tailbed", [(1180, 37, 88), (1280, 37, 100), (1340, 37, 92), (1400, 37, 60), (1180, 37, 40), (1400, 37, 40)], "tan", True),
        body("tcore", [(1180, 37, 60), (1180, 37, -60), (1450, 37, 40), (1450, 37, -50)], "dark", True),
    ]
    obs += [plain(box("grille", 800 + 7 * i, 804 + 7 * i, 0, 27, 128 + 5 * i, 139 + 5 * i, "steel", True)) for i in range(5)]
    for s, h, w in ((90, -6, 10), (128, 8, 7), (170, 20, 12), (206, 30, 6)):
        obs.append(plain(box("strut", s, s + w, 0, 37, h, h + 6, "steel", True)))
    return obs


FORE = [(56, 100), (94, 100), (99, 62), (106, 32), (122, 8), (146, -8), (170, -16)]
AFT = [(30, 168), (57, 172), (82, 124), (112, 112), (132, 92), (188, 70)]


def ribs():
    a = []
    for i in range(7):
        s = 534 + 31 * i
        a.append(rib(s, FORE[:3], 17, 8, "gold"))
        a.append(rib(s, [(99, 66)] + FORE[3:], 12, 10, "steel", 15))
        a.append(plain(body("claw", [(s + d, u, h) for d in (-8, 8) for u, h in ((158, -4), (176, -10), (178, -46), (166, -50), (156, -22))], "steel")))
        a.append(plain(box("clip", s - 9.5, s + 9.5, 93, 106, 56, 68, "gold")))
    a = join("Ribs_R", a, 0.001)
    pivot(a, P(625, 74, 98))
    b = []
    for i in range(5):
        s = 984 + 33 * i
        k = -0.45 * i
        b.append(rib(s, [(u, h + k * (3 if j < 2 else 1)) for j, (u, h) in enumerate(AFT)], 17, 9, "gold"))
    b = join("RibsB_R", b, 0.001)
    pivot(b, P(1050, 44, 164))
    return a, b


def flap():
    ob = body("flap", [(954, 317, 5), (1094, 317, 8), (942, 142, 80), (1140, 122, 95), (954, 317, -6), (1094, 317, -4), (942, 142, 60), (1140, 122, 76)])
    ob = join("Flap_R", [ob], BEV)
    pivot(ob, P(1040, 134, 80))
    return ob


def bell(name, u, h, r):
    """An eight-sided mouth, lit within."""
    ob = lathe("mouth", (1440, u, -h), (0, -1, 0), [(0, r * 0.8), (10, r), (44, r), (48, r * 0.92), (48, r * 0.74), (26, r * 0.56), (26, 0.4)], 8, "steel", 30, math.pi / 8)
    fl = lathe("floor", (1467, u, -h), (0, -1, 0), [(0, r * 0.55), (1.5, r * 0.5)], 8, "glow", 30, math.pi / 8)
    ob = join(name, [ob, fl], 0.001)
    pivot(ob, P(1440, u, h))
    return ob


def gun():
    """A lance under each dome."""
    a, ax = (886, 184, -26), Vector((0, 1, 0))
    obs = [lathe("barrel", a, ax, [(-60, 5), (-56, 8), (20, 8), (26, 5), (92, 4), (94, 7), (108, 7), (112, 4)], 8, "steel", 35), lathe("tip", (776, 184, -26), ax, [(0, 3.4), (16, 0.3)], 6, "glass", 20)]
    ob = join("Gun_R", obs, 0.001)
    pivot(ob, P(886, 184, 26))
    return ob


def leg(name, s, u, h, down):
    obs = [box("strut", s - 13, s + 13, u - 10, u + 10, h - down + 10, h + 6, "dark"), plain(box("rod", s - 6, s + 6, u + 9, u + 14, h - down + 14, h - 8, "gold")),
           body("foot", [(s + a * d, u + b * w, z) for a in (-1, 1) for b in (-1, 1) for d, w, z in ((16, 13, h - down + 14), (32, 20, h - down + 6), (32, 20, h - down))], "steel")]
    ob = join(name, obs, 0.014)
    pivot(ob, P(s, u, h))
    ob.location = P(s, u, h + down)
    return ob


def build():
    sp.start()
    join("Hull", flank() + spine(), 0.022)
    crystal("CrysA", 233, 442, 110, 24, 17, 58, 14, (372,), 4)
    crystal("CrysB", 510, 834, 127, 25, 20, 62, 20, (782, 692), 3)
    crystal("CrysC", 874, 1152, 178, 25, 20, 56, 26, (936, 1112), -5)
    crystal("CrysD", 1192, 1330, 113, 18, 15, 30, 24, (1290,), 2)
    d = join("Dome_R", [dome("dome", 862, 187, 16, 90, 53, 57), dome("rim", 862, 187, 9, 96, 58, 13)], 0.001)
    pivot(d, P(930, 150, 40))
    parts = [*bow(), *ribs(), flap(), d, gun(), bell("Bell_R", 60, 10, 23), leg("LegF_R", 470, 62, -112, 100), leg("LegB_R", 1030, 130, -92, 124)]
    for o in parts:
        sp.mirror_tree(o)
    bell("BellC", 0, -50, 25)
    sp.root("Lirr")


VIEWS = {"top": ((0, 0, 1), (1, 0, 0), 1.0, (1540, 660), (770, 330)), "left": ((1, 0, 0), (0, 0, 1), 1.0, (1540, 440), (770, 220)),
         "bottom": ((0, 0, -1), (-1, 0, 0), 1.0, (1540, 660), (770, 330)), "front": ((0, 1, 0), (0, 0, 1), 1.0, (660, 420), (330, 210)), "back": ((0, -1, 0), (0, 0, 1), 1.0, (660, 420), (330, 210))}


def persp(out, name, v, paint=False):
    import build_vael as bv
    k = 1800 / 2330
    bv.persp(out, name, [*v[:4], v[4] * k, v[5] * k, v[6] * k], paint, (1800, 834))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "lirr.blend"))
    if "--look" in args:
        out = args[args.index("--look") + 1]
        sp.look(out, VIEWS)
        if os.path.exists(CAM_FILE):
            persp(out, "sheet", [float(x) for x in open(CAM_FILE).read().split()])
