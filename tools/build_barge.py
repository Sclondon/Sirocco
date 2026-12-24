# The Barge, rebuilt with moving parts from the user's turnaround sheet 01, the way the Drifter and the Mantle were
# (tools/ship_parts.py). It flies STANDING, fin up, as drawn (the user's call).
#   blender -b --factory-startup --python tools/build_barge.py -- [--look <dir>]
# writes art/ship/fleet/monolith_cruiser/v2/barge.blend.
# Corners are (s, u, z) in sheet pixels: s from the visor face to the engines and z down off the side view, u out from
# the centre line off the front and back views. The sheet's middle view is an oblique one: used for shapes, not places.
import bpy, math, os, sys
from mathutils import Vector

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import ship_parts as sp
from ship_parts import hull, both, cut, recess, slats, join, pivot, on, prism, octagon, mirror_body

ROOT = os.path.dirname(TOOLS)
ART = os.path.join(ROOT, "art", "ship", "fleet", "monolith_cruiser", "v2")
VIEWS = os.path.join(ROOT, "art", "ship", "fleet", "monolith_cruiser", "views")
K = 14.0 / 1294.0
S0, Z0 = 245.0, 649.0
sp.setup(K, S0, Z0)
P = sp.P
SIDE, FRONT, BACK, TOP, DOWN = (1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)


def line(*pts):
    """A value along z, straight between (z, value) pairs."""
    def f(z):
        for (z0, v0), (z1, v1) in zip(pts[:-1], pts[1:]):
            if z <= z1:
                break
        t = max(0.0, min(1.0, (z - z0) / (z1 - z0)))
        return v0 + (v1 - v0) * t
    return f


def plate(name, poly, uo, thick, ch=5.0, mat="tan"):
    """A slab on the starboard side with the side view's outline poly (s, z), its outer face at uo(z), edges chamfered."""
    cs, cz = sum(s for s, z in poly) / len(poly), sum(z for s, z in poly) / len(poly)
    pts = []
    for s, z in poly:
        d = math.hypot(s - cs, z - cz)
        k = 1 - ch * 1.3 / d
        a, b = cs + (s - cs) * k, cz + (z - cz) * k
        pts += [(s, uo(z) - ch, z), (s, uo(z) - thick, z), (a, uo(b), b)]
    return hull(name, pts, mat)


FL_U = line((188, 64), (504, 119), (553, 110))
FL_L = line((517, 110), (548, 108), (1270, 73))


def flank():
    """The big side slab: a raised upper plate in three pieces and the long lower one."""
    a = plate("fa", [(229, 189), (326, 189), (332, 196), (332, 328), (222, 328), (225, 195)], FL_U, 26)
    b = plate("fb", [(222, 327), (332, 327), (332, 448), (171, 448), (192, 356)], FL_U, 30)
    c = plate("fc", [(173, 443), (332, 443), (332, 512), (235, 553), (107, 519)], FL_U, 34)
    d = plate("fd", [(106, 522), (238, 540), (243, 662), (272, 1020), (272, 1264), (266, 1270), (158, 1270), (142, 1256)], FL_L, 34)
    # the step let into the upper plate's aft edge
    recess(c, on(c, [(312, 480), (334, 480), (334, 520), (322, 492)], "side"), SIDE, 4, "tan")
    ob = join("Flank_R", [a, b, c, d], 0.02)
    pivot(ob, P(230, 80, 700))
    return ob


def pod():
    base = [(235, 663), (397, 663), (404, 672), (402, 1016), (397, 1024), (235, 1024), (221, 1002), (219, 682)]
    flat = [(264, 727), (373, 727), (373, 956), (264, 956)]
    p = hull("pod", [(s, 93, z) for s, z in base] + [(s, 97, z) for s, z in base] + [(s, 143.5, z) for s, z in flat] + [(s, 80, z) for s, z in ((240, 680), (398, 680), (398, 1010), (240, 1010))])
    q = on(p, [(97, 706), (120, 742), (120, 942), (97, 978)], "front")
    bars = slats(on(p, [(97, 704), (120, 704), (120, 980), (97, 980)], "front"), FRONT, 16, 3, "steel", 0.45, 5, 1.0, along=1)
    recess(p, q, FRONT, 10, "black")
    for z0, z1 in ((712, 812), (866, 962)):
        top = z0 < 800
        q = [(97, z0 + (0 if top else 2)), (124, z0 + (26 if top else 2)), (124, z1 - (2 if top else 26)), (97, z1)]
        q = on(p, q, "back")
        bars += slats(on(p, [(97, z0), (124, z0), (124, z1), (97, z1)], "back"), BACK, 8, 3, "steel", 0.45, 5, 1.0, along=1)
        recess(p, q, BACK, 10, "black")
    lamp = hull("lamp", [(s, u, z) for s, e in ((384, 0), (401, -3)) for u in (98 - e, 119 + e) for z in (828 - e, 851 + e)], "steel")
    # the hatch raised on its outer face
    hat = hull("hat", [(s, u, z) for u, e in ((142, 0), (145.5, 3)) for s, z in ((282 + e, 746 + e), (355 - e, 746 + e), (360 - e, 754 + e), (360 - e, 932 - e), (352 - e, 940 - e), (286 + e, 940 - e), (279 + e, 932 - e), (279 + e, 754 + e))])
    ob = join("Pod_R", [p, lamp, hat] + bars, 0.022)
    pivot(ob, P(312, 95, 843))
    return ob


def clamps():
    out = []
    for z0, z1 in ((762, 797), (879, 915)):
        out.append(hull("cl", [(s, u, z) for s, e in ((198, 5), (206, 0), (262, 0)) for u in (84 + e, 112 - e) for z in (z0 + e, z1 - e)], "dark"))
    for z0, z1 in ((752, 818), (870, 935)):
        out.append(hull("cl", [(s, u, z) for s, e in ((370, 0), (404, 0), (415, 8)) for u in (72 + e, 100 - e) for z in (z0 + e, z1 - e)], "dark"))
    for z0, z1 in ((556, 581), (598, 623)):
        out.append(hull("cl", [(s, u, z) for s, e in ((318, 0), (362, 0), (369, 4)) for u in (62, 88 - e) for z in (z0 + e, z1 - e)], "dark"))
    for z in (365, 398):
        out.append(hull("peg", [(s, u, zz) for s, e in ((330, 0), (366, 2)) for u in (60, 77 - e) for zz in (z - 5 + e, z + 5 - e)], "dark"))
    return out


def fin():
    f = hull("fin", both([(338, 6, 3), (417, 6, 3), (332, 9, 8), (326, 4, 12), (424, 9, 8), (427, 5, 12), (276, 6, 176), (283, 15, 176), (276, 6, 200), (283, 15, 200), (430, 6, 200), (424, 15, 176), (425, 15, 385), (434, 6, 396), (420, 6, 398), (330, 15, 385), (284, 12, 240)]))
    ob = join("Fin", [f], 0.02)
    pivot(ob, P(385, 0, 210))
    return ob


def grille(z0, z1, s0, s1, half, name):
    """A dark cowl over the back with a louvred mouth in it (back view)."""
    zc, h = (z0 + z1) / 2, (z1 - z0) / 2
    c = hull(name, both([(s0 - 14, half[0], z0), (s0 - 18, half[1], z1), (s0, half[0] - 4, z0 + 4), (s1 - 12, half[1] - 4, z1 - 6),
                         (s0 + 16, 30, z0 + 16), (s1, 32, z1 - 20)]), "dark")
    q = on(c, [(-21, z0 + 26), (21, z0 + 26), (24, z1 - 24), (-24, z1 - 24)], "back")
    r = sp.rim(q, (0, -1, 0.2), 6, 2.5)
    r.data.materials[0] = sp.role("steel")
    bars = slats(q, (0, -1, 0.2), 9, 2, "steel", 0.45, 5, 1.0, along=1)
    recess(c, q, (0, -1, 0.2), 9, "black")
    return [c, r] + bars


def housing(z0, z1):
    o = octagon(-78, 78, z0, z1, 20)
    h = prism("house", o, 372, 455, "tan", 0.96, 1.0, 14)
    inn = octagon(-60, 60, z0 + 14, z1 - 10, 14)
    cut(h, prism("c", inn, 436, 480, "dark"))
    # the notch on its aft edge
    for k in (1, -1):
        cut(h, hull("n", [(s, k * u, z) for s, z in ((443, (z0 + z1) / 2 - 8), (460, (z0 + z1) / 2 - 14), (460, (z0 + z1) / 2 + 14), (443, (z0 + z1) / 2 + 8)) for u in (70, 90)], "dark"))
    return h


def ring(o, k, s, dz=0.0, lean=0.0):
    cu, cz = sum(u for u, z in o) / len(o), sum(z for u, z in o) / len(o)
    return [P(s + lean * (z - cz), cu + (u - cu) * k, cz + (z - cz) * k + dz) for u, z in o]


def bell(name, o, s0, s1, lean=0.0):
    """An engine mouth: two stepped collars, a deep ribbed throat, its floor the glow."""
    m = (s0 + s1) / 2 + 2
    ob = hull(name, ring(o, 1.0, s0, 0, lean) + ring(o, 1.0, m - 3, 0, lean) + ring(o, 0.97, m, 0, lean), "dark")
    b2 = hull("b2", ring(o, 0.90, m - 4, 0, lean) + ring(o, 0.90, s1 - 3, 0, lean) + ring(o, 0.85, s1, 0, lean), "steel")
    cut(b2, hull("c1", ring(o, 0.74, s1 - 6, 0, lean) + ring(o, 0.78, s1 + 8, 0, lean), "dark"))
    cut(b2, hull("c2", ring(o, 0.54, s1 - 24, 0, lean) + ring(o, 0.60, s1 + 8, 0, lean), "black"))
    cut(ob, hull("c3", ring(o, 0.54, s1 - 26, 0, lean) + ring(o, 0.60, s1 + 8, 0, lean), "black"))
    fl = hull("slat_floor", ring(o, 0.56, s1 - 25, 0, lean) + ring(o, 0.56, s1 - 28, 0, lean), "glow")
    cz = sum(z for u, z in o) / len(o)
    ob = join(name, [ob, b2, fl], 0.018)
    pivot(ob, P(s0, 0, cz))
    return ob


O1 = octagon(-49, 49, 703, 826, 15)
O2 = octagon(-49, 49, 857, 976, 15)
O3 = [(-46, 1006), (46, 1006), (53, 1014), (43, 1084), (34, 1093), (-34, 1093), (-43, 1084), (-53, 1014)]


def gun():
    g = hull("gun", both([(30, 14, 556), (28, 18, 566), (27, 18, 640), (44, 18, 688), (70, 20, 556), (70, 20, 688)]), "steel")
    q = on(g, [(-10, 632), (10, 632), (10, 676), (-10, 676)], "front")
    b = slats(q, FRONT, 7, 1.5, "steel", 0.45, 4, 0.5, along=1)
    recess(g, q, FRONT, 6, "black")
    rail = [hull("rail", [(s, k * u, z) for s, z in ((25.5, 572), (25, 638), (42, 684), (52, 684), (52, 572)) for u in (12.5, 18.5)], "dark") for k in (1, -1)]
    ob = join("Gun", [g] + b + rail, 0.014)
    pivot(ob, P(62, 0, 600))
    return ob


def hatch():
    """The grey door over the hold under the prow: the fighters' way out."""
    h = hull("hatch", both([(74, 32, 1080), (80, 43, 1088), (79, 41, 1198), (82, 32, 1205), (105, 49, 1090), (105, 48, 1186), (96, 44, 1203), (100, 44, 1080), (112, 40, 1086), (112, 40, 1198)]), "steel")
    ob = join("Hatch", [h], 0.02)
    pivot(ob, P(92, 0, 1080))
    return ob


def leg(name, s, u):
    z, h = 1286, 50
    st = hull("strut", [(s + a, u + b, zz) for zz in (z - 10, z + h - 14) for a in (-8, 8) for b in (-6, 6)], "dark")
    pi = hull("piston", [(s + a, u + b, zz) for zz in (z + h - 16, z + h - 5) for a in (-5, 5) for b in (-4, 4)], "steel")
    ft = hull("foot", [(s + a, u + b, zz) for zz, a0, b0 in ((z + h - 6, 12, 9), (z + h, 17, 12)) for a in (-a0, a0) for b in (-b0, b0)], "dark")
    o = join(name, [st, pi, ft], 0.012)
    pivot(o, P(s, u, z))
    o.location = P(s, u, z - h + 6)
    return o


def centre():
    obs = [hull("core", both([(236, 52, 215), (330, 52, 215), (120, 60, 420), (400, 60, 420), (120, 62, 1000), (400, 62, 1000), (140, 46, 1270), (300, 46, 1270), (300, 46, 1100)]), "dark")]
    # the hood joining the two slabs over the head, the fin's foot
    obs.append(hull("hood", both([(227, 60, 190), (330, 60, 190), (224, 64, 198), (332, 64, 198), (224, 66, 212), (332, 66, 212)])))
    obs.append(hull("foot_f", both([(256, 18, 180), (265, 14, 174), (350, 14, 174), (362, 22, 188), (254, 26, 189), (372, 26, 212), (254, 26, 212)])))
    # the head: a narrow face swept back to the slabs, the raised block on its slope
    head = hull("head", both([(222, 40, 204), (222, 52, 210), (20, 31, 328), (4, 31, 402), (30, 47, 330), (14, 47, 402), (120, 66, 402), (222, 70, 402), (222, 68, 330), (120, 62, 310), (222, 58, 224)]))
    obs.append(head)
    obs.append(hull("block", both([(112, 20, 209), (118, 27, 212), (70, 24, 286), (74, 29, 282), (222, 22, 203), (222, 30, 208), (222, 28, 300), (100, 28, 300)])))
    # visor: glass between brow and sill
    obs.append(hull("visor", both([(13, 33, 400), (15, 33, 430), (24, 45, 400), (26, 45, 430), (100, 58, 400), (84, 57, 430), (100, 40, 400), (84, 40, 430)]), "glass"))
    for k in (1, -1):
        for s, u in ((17, 38), (52, 50.5)):
            obs.append(hull("post", [(s + a + b, k * (u + e), z) for z, b in ((401, 3), (429, -2)) for a in (0, 5) for e in (-4, 3 + a * 0.35)], "steel"))
    sill = hull("sill", both([(12, 33, 425), (3, 32, 433), (22, 46, 425), (14, 47, 433), (80, 60, 425), (102, 64, 420), (140, 67, 420), (185, 68, 404), (185, 68, 440), (60, 58, 440)]))
    obs.append(sill)
    obs.append(hull("behind", both([(97, 52, 399), (97, 50, 430), (190, 66, 399), (190, 64, 430)])))
    chest = hull("chest", both([(3, 32, 433), (9, 34, 540), (14, 33, 549), (14, 47, 433), (20, 48, 545), (110, 66, 436), (110, 66, 640), (112, 40, 640), (125, 66, 640), (176, 67, 436), (132, 66, 540)]))
    cut(chest, hull("arch", both([(-10, 34, 549), (108, 40, 556), (-10, 56, 670), (108, 60, 670)]), "dark"))
    obs.append(chest)
    # the belly in two pieces with a stepped cut between them
    obs.append(hull("belly1", both([(42, 37, 584), (54, 37, 878), (55, 22, 901), (56, 45, 878), (46, 47, 584), (118, 62, 584), (118, 62, 838), (62, 48, 876), (130, 50, 584), (130, 40, 880)])))
    b2 = hull("belly2", both([(56, 22, 912), (57, 42, 893), (58, 46, 890), (132, 62, 852), (64, 36, 1072), (66, 45, 1066), (133, 60, 1127), (150, 58, 1127), (150, 62, 852), (140, 40, 1072), (140, 40, 905)]))
    cut(b2, hull("arch2", both([(40, 40, 1077), (126, 40, 1077), (40, 52, 1140), (126, 56, 1140)]), "dark"))
    obs.append(b2)
    # chin and foot
    obs.append(hull("chin_in", both([(106, 44, 1078), (106, 46, 1212), (114, 55, 1078), (114, 54, 1212), (152, 55, 1072), (152, 55, 1212)])))
    obs.append(hull("chin", both([(79, 40, 1206), (84, 38, 1258), (82, 46, 1207), (87, 46, 1256), (100, 52, 1204), (150, 56, 1204), (150, 56, 1266), (92, 50, 1262), (92, 44, 1266), (128, 44, 1287), (150, 44, 1290)])))
    obs.append(hull("keel", both([(140, 44, 1268), (158, 43, 1297), (270, 43, 1297), (272, 56, 1268), (140, 56, 1268), (158, 50, 1290), (272, 50, 1290)])))
    for k in (1, -1):
        obs.append(hull("skid", [(s, k * u, z) for s, z in ((80, 1240), (96, 1264), (124, 1284), (124, 1290), (92, 1270), (77, 1242)) for u in (20, 27)], "tan"))
    # aft plates (u from the back view)
    pl = [plate("ra", [(330, 212), (368, 212), (378, 220), (427, 503), (334, 547)], line((212, 57), (503, 79)), 16, 4),
          plate("rb", [(330, 552), (390, 527), (431, 543), (447, 640), (402, 680), (330, 680)], line((527, 76), (680, 76)), 16, 4),
          hull("rc", [(s, u, z) for u in (30, 64) for s, z in ((300, 1020), (362, 1020), (362, 1088), (394, 1124), (347, 1256), (330, 1276), (285, 1276), (286, 1180), (315, 1100))])]
    pl.append(hull("rd", [(s, u, z) for s, z in ((347, 1256), (394, 1124), (386, 1112), (330, 1276)) for u in (20, 58)]))
    pl[0]["plain"] = pl[1]["plain"] = 1
    obs += pl + [mirror_body(o) for o in pl]
    # the back's lower door between the aft plates
    obs.append(hull("back_door", both([(340, 34, 1118), (394, 34, 1124), (350, 30, 1255), (330, 30, 1270), (300, 34, 1118), (300, 30, 1270)])))
    obs += grille(383, 505, 420, 452, (42, 53), "cowl1")
    obs += grille(526, 652, 436, 463, (48, 47), "cowl2")
    for z0, z1, s in ((500, 535, 430), (645, 690, 436)):
        obs.append(hull("tie", [(s0, u, z) for s0 in (330, s) for u in (-40, 40) for z in (z0, z1)], "steel"))
        obs += [hull("tie2", [(s0, u, z) for s0 in (s - 6, s + 4) for u in (u0, u0 + 13) for z in (z0, z1)], "dark") for u0 in (-34, -7, 21)]
    # inside the open back under the fin
    for k in (1, -1):
        obs += [hull("box", [(s, k * u, z) for s in (360, sm) for u in (17, 34) for z in (z0, z1)], "steel") for z0, z1, sm in ((232, 250, 384), (262, 288, 390), (298, 322, 396), (336, 372, 404))]
    obs += [housing(678, 838), housing(843, 992)]
    h3 = hull("house3", both([(362, 62, 994), (433, 62, 996), (428, 67, 1008), (362, 68, 1008), (406, 57, 1092), (362, 58, 1092), (410, 46, 1106), (378, 46, 1110), (362, 46, 1106)]))
    cut(h3, hull("c", ring(O3, 1.05, 396, 0, -0.24) + ring(O3, 1.05, 470, 0, -0.24), "dark"))
    obs.append(h3)
    obs.append(hull("grate", [(s, u, z) for s in (380, 398) for u in (-40, 40) for z in (1100, 1118)], "steel"))
    # the dark works between the big slab and the aft plates
    wk = []
    for s0, s1, z0, z1, u in ((250, 290, 530, 556, 78), (252, 272, 566, 634, 84), (281, 304, 585, 624, 86), (308, 318, 520, 668, 82), (250, 306, 638, 670, 78), (274, 300, 1036, 1056, 60), (274, 306, 1064, 1090, 62),
                          (274, 296, 1096, 1136, 60), (274, 292, 1144, 1166, 58), (334, 346, 430, 470, 63), (334, 346, 478, 512, 66)):
        wk.append(hull("wk", [(s, x, z) for x, e in ((40, 0), (u - 2, 0), (u, 2)) for s in (s0 + e, s1 - e) for z in (z0 + e, z1 - e)], "steel"))
    wk += clamps() + fillers(0, "fill", "dark")
    wk.append(hull("wback", [(s, u, z) for s in (238, 340) for u in (40, 70) for z in (515, 672)], "dark"))
    wk.append(hull("wback2", [(s, u, z) for s in (262, 330) for u in (30, 52) for z in (1018, 1280)], "dark"))
    obs += wk + [mirror_body(o) for o in wk]
    return join("Hull", obs, 0.024)


def fillers(e, name, mat):
    """The dark flank behind each big slab (e px prouder for the light on it)."""
    hi = line((215, 60 + e), (500, 98 + e), (545, 90 + e))
    lo = line((560, 87 + e), (1255, 53 + e))
    up = [(228, 215), (322, 215), (212, 330), (322, 500), (200, 500), (212, 545), (322, 510)]
    dn = [(128, 560), (232, 560), (236, 690), (262, 1020), (262, 1250), (160, 1250)]
    d = 30 if e == 0 else -1.2
    return [hull(name, [(s, w, z) for s, z in pts for w in (f(z), f(z) - abs(d))], mat) for pts, f in ((up, hi), (dn, lo))]


def vent_glow():
    o = join("VentGlow_R", fillers(1.2, "vg", "glow"), 0.002)
    pivot(o, P(230, 61, 700))
    return o


def build():
    sp.start()
    centre()
    fin()
    gun()
    hatch()
    bell("BellA", O1, 440, 490)
    bell("BellB", O2, 440, 490)
    bell("BellC", O3, 416, 467, -0.24)
    right = [flank(), pod(), vent_glow(), leg("LegF_R", 176, 26), leg("LegB_R", 250, 26)]
    bpy.context.view_layer.update()
    for o in right:
        sp.mirror_tree(o)
    sp.root("Barge")


LOOK = {"front": ((0, 1, 0), (0, 0, 1), 1.0, (293, 1297), (146.5, 649)), "left": ((-1, 0, 0), (0, 0, 1), 1.0, (491, 1298), (245, 649)),
        "right": ((1, 0, 0), (0, 0, 1), 1.0, (491, 1298), (246, 649)), "back": ((0, -1, 0), (0, 0, 1), 1.0, (294, 1298), (147, 649))}

if __name__ == "__main__":
    ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    if "--look" in ARGS:
        for o in bpy.data.objects:
            if o.name.startswith("VentGlow"):
                o.hide_render = True
        sp.look(ARGS[ARGS.index("--look") + 1], LOOK)
        for o in bpy.data.objects:
            o.hide_render = False
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "barge.blend"))
