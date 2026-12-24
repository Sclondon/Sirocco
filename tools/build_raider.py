# The pirates' ship (the user, 2026-12-23: "do the other ships now"), built from their turnaround sheet 05 the way the
# Drifter was: a humpbacked beast, its ribbed carapace kept round, a brow over a jaw, cheeks with vents, wing pods with
# slanted intakes, four round engines. In a fight it opens: the jaw drops on a lit maw with two guns, a hatch on each pod
# lifts off a pair more, the turret on its back rises.
#   blender -b --factory-startup --python tools/build_raider.py -- [--look <dir>]
# writes art/ship/fleet/harkonnen/v2/raider.blend; then tools/bake_raider.py paints and exports it.
# Corners are (s, u, z) in the sheet's pixels: s along from the nose, u out from the centre line, z down.
import math, os, sys
from mathutils import Vector
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
from ship_parts import P, hull, both, cut, recess, slats, join, pivot, child, lathe, loft, soft

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art", "ship", "fleet", "harkonnen", "v2")
sp.setup(8.0 / 529.0, 264.5, 134.0)
for n, c in (("rib", (0.36, 0.37, 0.38)), ("edge_rib", (0.5, 0.5, 0.5)), ("ember", (0.6, 0.3, 0.15))):
    if n not in sp.ROLES:
        sp.ROLES.append(n)
        sp.COL[n] = c
SIDE, FRONT, BACK, TOP, DOWN = (1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)
VIEWS = {"front": ((0, 1, 0), (0, 0, 1), 1.0, (415, 270), (207, 134)), "left": ((-1, 0, 0), (0, 0, 1), 1.0, (529, 266), (264, 133)),
         "top": ((0, 0, 1), (1, 0, 0), 1.0, (531, 412), (264, 206)), "right": ((1, 0, 0), (0, 0, 1), 1.0, (528, 266), (264, 133)),
         "back": ((0, -1, 0), (0, 0, 1), 1.0, (414, 269), (206, 134))}

# the carapace along the ship: its crest, its lower edge, its half width; and its section, crest to edge, of (width, height)
CREST = [(3, 109), (8, 100), (20, 88), (43, 63), (78, 40), (113, 27), (143, 18), (187, 14.5), (240, 14), (343, 17)]
EDGE = [(3, 113), (20, 113), (45, 112), (62, 106), (80, 97), (107, 86), (138, 71), (180, 62), (343, 60)]
WIDE = [(3, 24), (8, 32), (20, 43), (40, 52), (55, 58), (80, 63), (140, 68), (343, 70)]
SECTION = [(0.0, 0.0), (0.36, 0.0), (0.62, 0.07), (0.82, 0.25), (0.95, 0.55), (1.0, 1.0)]
INTAKE = [(120, 120, 114), (172, 187, 137), (172, 187, 173), (120, 120, 202)]
ENGINES = {"Up": (80, 89), "Lo": (80, 187)}         # (u, z)


def at(curve, x):
    if x <= curve[0][0]:
        return curve[0][1]
    for (x0, y0), (x1, y1) in zip(curve, curve[1:]):
        if x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return curve[-1][1]


def shell(s, t, lift=0.0):
    """A place on the carapace: s along, t from the crest (0) to its edge (1), lifted off it."""
    f = t * (len(SECTION) - 1)
    i = min(int(f), len(SECTION) - 2)
    a, b = SECTION[i], SECTION[i + 1]
    w, h = a[0] + (b[0] - a[0]) * (f - i), a[1] + (b[1] - a[1]) * (f - i)
    W, z0, z1 = at(WIDE, s), at(CREST, s), at(EDGE, s)
    n = Vector((w, 1.15 - h)).normalized()
    return (s, W * w + n.x * lift, z0 + (z1 - z0) * h - n.y * lift)


def box(name, s0, s1, u0, u1, z0, z1, mat="tan"):
    return hull(name, [(s, u, z) for s in (s0, s1) for u in (u0, u1) for z in (z0, z1)], mat)


def octo(s, cu, cz, hu, hz, c=0.4):
    return [(s, cu + a * hu, cz + b * hz) for a, b in ((-1, -1 + c), (-1 + c, -1), (1 - c, -1), (1, -1 + c), (1, 1 - c), (1 - c, 1), (-1 + c, 1), (-1, 1 - c))]


def band(name, path, wide, thick, mat="rib"):
    """A bar laid along a path on the hull: path of ((s, u, z), (nu, nz) out of the hull), its width along the ship."""
    rings = []
    for (s, u, z), (nu, nz) in path:
        rings.append([(s - wide / 2, u - nu, z - nz), (s - wide / 2 + 0.8, u + nu * thick, z + nz * thick),
                      (s + wide / 2 - 0.8, u + nu * thick, z + nz * thick), (s + wide / 2, u - nu, z - nz)])
    return soft(loft(name, rings, mat), 25)


def rib(s_top, s_low, side, t1=1.0, wide=8):
    """A rib over the carapace from the spine plate to its edge, leaning when s_low is not s_top."""
    path = []
    for i in range(7):
        t = 0.2 + (t1 - 0.2) * i / 6
        s = s_top + (s_low - s_top) * (t - 0.2) / 0.8
        a, b = shell(s, min(t, 1.0)), shell(s, min(t, 1.0), 1.0)
        n = (b[1] - a[1], b[2] - a[2])
        path.append(((s, a[1] * side, a[2]), (n[0] * side, n[1])))
    if t1 >= 1.0 and s_top == s_low:      # (the straight ones run on over the shoulder below)
        path.append(((s_top, 82 * side, 70), (0.45 * side, -0.9)))
    return band("rib", path, wide, 3.0)


def head():
    obs = []
    rings = []
    for s in (3, 8, 20, 43, 60, 78, 96, 113, 143, 187, 265, 343):
        right = [shell(s, i / 5) for i in range(1, 6)]
        rings.append([(a, -u, z) for a, u, z in reversed(right)] + right)
    obs.append(loft("carapace", rings, "tan", angle=38))
    for side in (1, -1):
        for a, b in ((45, 78), (80, 105), (121, 138)):
            obs.append(rib(a, b, side))
        for s in (190, 222, 254, 285, 317):
            obs.append(rib(s, s, side))
    # the spine: plates of two widths one after another
    for a, b, w in ((9, 42, 24), (44, 63, 20), (65, 78, 24), (80, 102, 20), (104, 118, 24), (120, 139, 20), (141, 184, 24), (186, 208, 20),
                    (210, 217, 24), (219, 250, 20)):
        obs.append(hull("spine", both([(s, w, at(CREST, s) - 2.4) for s in (a, b)] + [(s, w, at(CREST, s) + 5) for s in (a, b)]), "tan"))
    obs.append(box("knob", 147, 174, -11, 11, at(CREST, 160) - 5, 20, "rib"))
    return obs


def body():
    obs = head()
    core = hull("core", both([
        (62, 62, 104), (62, 58, 200), (110, 94, 85), (140, 99, 80), (340, 101, 80), (340, 104, 110), (110, 100, 120), (110, 98, 205),
        (340, 100, 205), (110, 64, 246), (80, 50, 243), (213, 62, 250), (333, 60, 250), (380, 50, 232), (440, 50, 225), (440, 50, 64),
        (140, 66, 60), (343, 68, 58)]))
    tail = hull("tail", both([(340, 24, 17), (340, 50, 26), (340, 69, 60), (340, 66, 104), (473, 29, 43), (473, 42, 53), (500, 27, 55), (502, 40, 62),
                              (502, 43, 92), (467, 46, 82)]))
    z = lambda s: 17 + (s - 340) * 0.1955
    grille = [(384, -26, z(384)), (384, 26, z(384)), (472, 26, z(472)), (472, -26, z(472))]
    frame = hull("frame", both([(s, 33, z(s) + dz) for s in (376, 481) for dz in (-3, 6)]))
    recess(frame, [(a, b, c - 3) for a, b, c in grille], TOP, 8)
    obs += [core, tail, frame] + slats([(a, b, c - 3) for a, b, c in grille], TOP, 10, 1.5, "rib", 0.42, 4, along=1)
    # the back wall between the engines: three vents, the middle one in a six-sided frame
    wall = hull("wall", both([(470, 46, 60), (503, 41, 66), (505, 44, 80), (505, 47, 214), (470, 46, 240), (498, 38, 234), (380, 58, 232), (380, 58, 70)]), "dark")
    for z0, z1 in ((84, 116), (173, 206)):
        q = [(505, -31, z0), (505, 31, z0), (505, 31, z1), (505, -31, z1)]
        recess(wall, q, BACK, 7)
        obs += slats(q, BACK, 7, 1, "rib", 0.4, 4)
    hexa = hull("hexa", both([(502, 48, 131), (502, 48, 154), (502, 37, 121), (502, 37, 164), (513, 45, 132), (513, 45, 153), (513, 36, 124), (513, 36, 161)]))
    q = [(513, -36, 130), (513, 36, 130), (513, 36, 155), (513, -36, 155)]
    recess(hexa, q, BACK, 5)
    obs += [wall, hexa] + slats(q, BACK, 5, 1, "rib", 0.5, 3, along=1)
    # belly
    obs.append(hull("belly", both([(34, 34, 238), (78, 41, 250), (138, 41, 265), (213, 41, 265), (236, 45, 250), (60, 46, 230), (138, 60, 249), (213, 60, 249)])))
    obs.append(box("keelplate", 143, 206, -30, 30, 262, 267.5, "rib"))
    for side in (1, -1):
        k = side
        # the cheek: a stepped front plate with an ember vent in its nose
        cheek = hull("cheek", [(28, 50 * k, 148), (28, 66 * k, 152), (28, 50 * k, 204), (28, 66 * k, 200), (36, 56 * k, 132), (60, 84 * k, 113),
                               (100, 99 * k, 108), (100, 99 * k, 212), (60, 84 * k, 216), (40, 70 * k, 213), (112, 60 * k, 100), (112, 60 * k, 216)])
        vq = [(28, 53 * k, 159), (28, 63.5 * k, 159), (28, 63.5 * k, 197), (28, 53 * k, 197)]
        recess(cheek, vq, FRONT, 5)
        obs += [cheek] + slats(vq, FRONT, 7, 1, "ember", 0.5, 3, along=1)
        obs.append(hull("cheekplate", [(58, 83 * k, 158), (60, 85 * k, 186), (98, 99 * k, 136), (112, 101 * k, 187), (112, 101 * k, 136),
                                       (56, 86 * k, 158), (58, 88 * k, 184), (98, 103 * k, 138), (110, 104 * k, 185), (110, 104 * k, 138)]))
        # the temple: what closes the head between carapace, cheek and jaw
        obs.append(hull("temple", [(38, 47 * k, 117), (62, 58 * k, 106), (80, 63 * k, 97), (107, 68 * k, 86), (112, 95 * k, 86), (62, 80 * k, 118), (42, 57 * k, 140),
                                   (60, 60 * k, 152), (112, 60 * k, 130)]))
        # the mandible: stepped plates running down to the belly
        obs.append(hull("mandible", [(14, 34 * k, 160), (14, 50 * k, 162), (12, 33 * k, 192), (13, 50 * k, 196), (24, 40 * k, 226), (27, 60 * k, 224), (58, 60 * k, 150),
                                     (58, 34 * k, 150), (48, 66 * k, 206), (60, 40 * k, 226)]))
        obs.append(hull("mandible2", [(24, 40 * k, 222), (26, 62 * k, 218), (32, 44 * k, 246), (34, 64 * k, 244), (80, 66 * k, 250), (80, 44 * k, 252), (80, 70 * k, 216),
                                      (60, 40 * k, 214)]))
        # strut to the wing pod and on along the engines
        obs.append(hull("strut", [(338, 98 * k, 84), (338, 131 * k, 92), (338, 131 * k, 206), (338, 98 * k, 212), (467, 98 * k, 108), (467, 120 * k, 114), (467, 120 * k, 180),
                                  (467, 98 * k, 186), (400, 60 * k, 120), (467, 60 * k, 130), (467, 60 * k, 200),
                                  (345, 60 * k, 232), (440, 62 * k, 222), (380, 94 * k, 214)]))
        obs.append(lathe("pipe", (455, 131 * k, 151), BACK, [(0, 15), (22, 15), (38, 12.5), (38, 9), (30, 7), (30, 0)], 12, "rib", 30))
        # the engines' bodies: a pointed cowl, a collar
        for cu, cz in ENGINES.values():
            obs.append(lathe("engine", (362, cu * k, cz), BACK, [(0, 1), (7, 11), (20, 23.5), (41, 33), (105, 33.5), (105, 36), (131, 36), (133, 31), (137, 31)], 18, "tan", 40))
        obs.append(hull("cap", [(s, (80 + du) * k, zz) for s in (413, 452) for du in (-13, 13) for zz in (52.5, 62)]))
        obs.append(hull("cap2", [(s, (80 + du) * k, zz) for s, d in ((404, 0), (464, 0)) for du, zz in ((-20, 212), (20, 212), (-18, 226), (18, 226))]))
        for s in (248, 276, 304):
            obs.append(band("rib", [((s, 100 * k, 204), (k, 0.0)), ((s, 97 * k, 212), (0.8 * k, 0.6)), ((s, 62 * k, 252), (0.6 * k, 0.8))], 8, 3.5))
    # the maw's black back, the tongue under the jaw
    obs.append(hull("throat", both([(44, 47, 113), (44, 40, 250), (62, 47, 113), (62, 40, 250)]), "black"))
    obs.append(hull("tongue", both([(37, 12, 184), (27, 15, 244), (29, 15, 253), (70, 15, 184), (70, 15, 253)]), "rib"))
    obs.append(hull("tonguelamp", both([(32.5, 9, 198), (30.4, 9, 211), (40, 9, 198), (40, 9, 211)])))
    obs.append(hull("brow", both([(6, 27, 112), (12, 34, 112), (44, 47, 110), (9, 27, 119), (44, 44, 118)]), "dark"))
    return join("Hull", obs, 0.022)


def jaw():
    obs = [hull("jaw", both([(5, 27, 132), (11, 30, 127), (44, 41, 121), (58, 47, 123), (12, 20, 168), (13, 28, 164), (18, 30, 178), (58, 47, 160), (56, 28, 180)])),
           hull("lip", both([(2.5, 26, 128), (3, 26, 136), (14, 31, 126), (14, 31, 135)]), "rib"),
           hull("chinplate", both([(8.5, 13, 142), (9.5, 11, 162), (14, 13, 142), (16, 11, 162)]), "rib")]
    for k in (1, -1):
        obs.append(hull("tusk", [(3.5, 31 * k, 127), (10, 38 * k, 124), (12, 31 * k, 128), (7, 33 * k, 116), (9, 35 * k, 116)], "rib"))
    ob = join("Jaw", obs, 0.022)
    pivot(ob, P(56, 0, 124))
    return ob


def maw():
    """The light in its throat, and two guns that run out of it."""
    g = join("Maw", [hull("slat_m", both([(41, 38, 114), (41, 34, 156), (43, 38, 114), (43, 34, 156)]), "glow")], 0.001)
    obs = []
    for u in (-15, 15):
        obs.append(lathe("barrel", (74, u, 124), FRONT, [(0, 7.5), (16, 7.5), (16, 5), (40, 5), (40, 7), (50, 7), (50, 4), (46, 3.6)], 10, "rib", 30))
        obs.append(lathe("hot", (74, u, 124), FRONT, [(46.2, 3.7), (47, 3.7)], 10, "ember"))
    mg = join("MawGun", obs, 0.008)
    return g, mg


def pod():
    main = hull("pod", [
        (127, 100, 84), (127, 100, 214), (118, 117, 88), (118, 117, 217), (183, 200, 129), (183, 200, 181), (187, 203, 132), (187, 203, 178),
        (320, 203, 129), (320, 203, 180), (150, 112, 78), (150, 112, 220), (222, 147, 79), (320, 147, 80), (222, 143, 219), (320, 143, 218),
        (350, 104, 81), (350, 104, 217), (367, 131, 98), (367, 131, 207)])
    recess(main, INTAKE, (0.6, 0.8, 0), 20, "black", 0.92)
    obs = [main] + slats(INTAKE, (0.6, 0.8, 0), 8, 7, "dark", 0.42, 5)
    well = [(243, 203, 140), (299, 203, 140), (299, 203, 170), (243, 203, 170)]
    recess(main, well, SIDE, 18)
    # the small engine on its outer side: a dark neck with ember bars, a collar, a tapering cowl, a vent for its back
    neck = hull("neck", octo(325, 150, 153, 20, 38) + octo(368, 150, 153, 22, 40), "dark")
    collar = hull("collar", octo(366, 150, 153, 27, 47) + octo(402, 150, 153, 27, 47))
    cowl = hull("cowl", octo(401, 150, 153, 25, 43) + octo(466, 147, 153, 20, 36))
    vq = [(466, 149, 126), (466, 163, 132), (466, 163, 174), (466, 149, 180)]
    recess(cowl, vq, BACK, 6)
    obs += [neck, collar, cowl] + slats(vq, BACK, 6, 1, "rib", 0.45, 3, along=1)
    for z in (134, 144, 154, 164, 174):
        obs.append(hull("slat_e", [(s, u, zz) for s in (332, 361) for u in (166, 174) for zz in (z - 1.6, z + 1.6)], "ember"))
    obs.append(hull("side", [(405, 174, 140), (405, 174, 168), (449, 170, 145), (449, 170, 163), (405, 177, 141), (405, 177, 167), (448, 172.5, 146), (448, 172.5, 162)]))
    for s in (236, 260, 285, 309):
        obs.append(band("rib", [((s, 98, 80), (0.0, -1.0)), ((s, 147, 80), (0.35, -0.94)), ((s, 181, 109), (0.68, -0.73))], 8, 3.6))
        obs.append(band("rib", [((s, 184, 194), (0.6, 0.8)), ((s, 143, 219), (0.3, 0.95)), ((s, 108, 219), (0.0, 1.0))], 8, 3.6))
    for z in (147, 164):
        obs.append(hull("rod", [(s, u, zz) for s in (225, 242) for u in (201, 206) for zz in (z - 3, z + 3)], "rib"))
    ob = join("Pod_R", obs, 0.022)
    pivot(ob, P(250, 104, 149))
    # the hatch, hinged along its top, and the guns behind it
    h = join("Hatch_R", [hull("hatch", [(240, 202, 137.5), (302, 202, 137.5), (302, 202, 172.5), (240, 202, 172.5), (242, 206.5, 139), (300, 206.5, 139), (300, 206.5, 171), (242, 206.5, 171)])], 0.022)
    pivot(h, P(271, 203, 138))
    gun = [hull("block", [(s, u, z) for s in (264, 297) for u in (188, 199) for z in (144, 166)], "rib")]
    for z in (149.5, 160.5):
        gun.append(lathe("barrel", (266, 194, z), FRONT, [(0, 4.6), (10, 4.6), (10, 3.2), (21, 3.2), (21, 2.0), (19, 1.8)], 8, "rib", 30))
        gun.append(lathe("hot", (266, 194, z), FRONT, [(19.2, 1.9), (19.8, 1.9)], 8, "ember"))
    g = join("Gun_R", gun, 0.01)
    pivot(g, P(280, 194, 155))
    return ob, h, g


def bell(name, cu, cz):
    ob = lathe(name, (497, cu, cz), BACK, [(0, 29.5), (3, 31.5), (31, 26.5), (31, 22.5), (8, 18), (0, 18), (0, 29.5)], 18, "tan", 35)
    floor = lathe("floor", (497, cu, cz), BACK, [(4, 18.6), (7, 18.6)], 18, "glow", 35)
    ob = join(name, [ob, floor], 0.001)
    pivot(ob, P(497, cu, cz))
    return ob


def turret():
    base = [hull("ring", both([(258, 16, 14), (276, 30, 14), (332, 30, 14), (350, 18, 17), (258, 16, 8), (276, 28, 7), (332, 28, 8), (350, 18, 11)])),
            hull("house", both([(247, 13, 12), (262, 13, 5), (290, 22, 3), (334, 22, 3.5), (340, 18, 8), (247, 13, 14), (290, 24, 9), (334, 24, 9)])),
            box("neck", 282, 326, -15, 15, 9, 36, "dark"),
            hull("lid", both([(302, 15, 4), (328, 15, 4), (302, 14, 1.2), (328, 14, 1.4)]), "rib")]
    t = join("Turret", base, 0.022)
    pivot(t, P(300, 0, 12))
    obs = [lathe("barrel", (290, u, 9.5), FRONT, [(0, 3.4), (24, 3.4), (24, 2.5), (40, 2.5), (40, 3.3), (46, 3.3)], 8, "rib", 30) for u in (-6.5, 6.5)]
    g = join("TurretGun", obs, 0.008)
    child(g, t)
    return t


def build():
    sp.start()
    body()
    jaw()
    maw()
    turret()
    p, h, g = pod()
    child(h, p)
    child(g, p)
    sp.mirror_tree(p)
    for n, (cu, cz) in ENGINES.items():
        sp.mirror_tree(bell("Bell%s_R" % n, cu, cz))
    sp.root("Raider")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    if "--look" in args:
        sp.look(args[args.index("--look") + 1], VIEWS)
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "raider.blend"))
