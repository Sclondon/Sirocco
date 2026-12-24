# The Lancer (the user, 2026-12-23: "do the other ships now"), built from their turnaround sheet 04 the way the Drifter
# was (tools/build_drifter.py): two long side hulls, each a wedge with a forked nose let into a housing, riding on beams
# out of a short centre hull; a rotary gun in each side hull's dark diamond, a light gun on each wedge's inner side.
#   blender -b --factory-startup --python tools/build_lancer.py -- [--look <dir>]
# writes art/ship/fleet/twin_hull_gunship/v2/lancer.blend; then tools/bake_lancer.py paints and exports it.
# Corners are (s, u, z) in the sheet's pixels: s along from the nose, u out from the centre line, z down. The top view
# draws the ship 414 px wide, the front and back 375: the hull keeps the old model's width (375), fins at the edge.
import os, sys
from mathutils import Vector
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
from ship_parts import P, hull, both, cut, recess, slats, join, pivot, bell, scaled, child, lathe, soft

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art", "ship", "fleet", "twin_hull_gunship", "v2")
sp.setup(7.0 / 544.0, 274.0, 107.0)
SIDE, FRONT, BACK, TOP, DOWN = (1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)
VIEWS = {"front": ((0, 1, 0), (0, 0, 1), 1.0, (375, 214), (187.5, 107)), "left": ((-1, 0, 0), (0, 0, 1), 1.0, (541, 214), (273, 107)),
         "top": ((0, 0, 1), (1, 0, 0), 1.0, (548, 416), (274, 208)), "right": ((1, 0, 0), (0, 0, 1), 1.0, (542, 214), (269, 107)),
         "back": ((0, -1, 0), (0, 0, 1), 1.0, (376, 214), (188, 107))}

belt = lambda s: 102 + (s - 15) * 0.2967          # the wedge's flat side, seen from above
face = lambda s: 150 + (s - 196) * 0.206          # the dark diamond's
SLOT = [(132, belt(132), 103.5), (195, belt(195), 103.5), (195, belt(195), 125.5), (132, belt(132), 125.5)]
WELL = [(209, face(209), 103), (290, face(290), 103), (290, face(290), 126), (209, face(209), 126)]
INTAKE = [(277, 65, 49), (302, 64, 34.5), (316, 100, 42), (298, 118, 63)]
UPPER = [(122, 80), (90, 60), (68, 60), (56, 86), (60, 104), (118, 104)]          # rear view (u, z): the engine mouths
LOWER = [(118, 124), (60, 124), (56, 140), (68, 170), (82, 173), (122, 138)]
DOORS = {"A": [(247, 68, 200), (247, 94, 200), (287, 94, 200), (287, 68, 200)],
         "B": [(350, 68, 200), (350, 94, 200), (390, 94, 200), (390, 68, 200)]}


def box(name, s0, s1, u0, u1, z0, z1, mat="dark"):
    return hull(name, [(s, u, z) for s in (s0, s1) for u in (u0, u1) for z in (z0, z1)], mat)


def side_hull():
    # the wedge: a long flat-sided spear, forked at the nose, its aft end two planes meeting in the chevron at (252, 71)
    wedge = hull("wedge", [
        (2, 50, 99), (2, 87, 102), (15, 102, 101), (16, 102, 128), (12, 52, 143), (12, 84, 143),
        (197, 156, 100), (201, 157, 128), (252, 114, 71), (251, 120, 158), (232, 54, 51), (232, 106, 55.5), (222, 49, 56),
        (222, 49, 130), (228, 60, 181), (228, 95, 181)])
    cut(wedge, box("cutter", -12, 39, 62, 88, 40, 149, "black"))
    fork = [hull("plug", [(9, 61, 105), (9, 89, 105), (13, 61, 95), (13, 89, 95), (40, 61, 90), (40, 89, 90), (40, 61, 119), (40, 89, 119),
                          (9, 61, 119), (9, 89, 119)], "steel"),
            hull("sill", [(10, 61, 146), (10, 89, 146), (42, 61, 146), (42, 89, 146), (10, 61, 151), (10, 89, 151), (42, 61, 156), (42, 89, 156)], "steel")]
    fork += slats([(14, 63, 119), (14, 87, 119), (14, 87, 147), (14, 63, 147)], FRONT, 5, 0, "dark", 0.42, 5)
    recess(wedge, SLOT, SIDE, 11)
    guns = [lathe("barrel", (195, belt(195) - 6, z), (belt(132) - belt(195), 63, 0), [(2, 2.6), (22, 2.6), (22, 1.9), (56, 1.9), (56, 2.5), (62, 2.5)], 8, "steel")
            for z in (109, 119.5)]
    guns += slats(SLOT, SIDE, 3, 4.5, "dark", 0.16, 3)
    # the chin slung under it, an intake in its front
    chin = hull("chin", [(18, 60, 143), (18, 91, 143), (34, 64, 166), (34, 88, 166), (150, 62, 193), (150, 90, 193), (158, 66, 194), (158, 86, 194),
                         (178, 60, 172), (178, 92, 172), (90, 58, 150), (90, 94, 150)], "dark")
    recess(chin, [(20.5, 64, 146.7), (20.5, 87, 146.7), (31.6, 84.5, 162.6), (31.6, 67, 162.6)], (0, 1, -0.6), 6)
    chin2 = hull("chin2", [(160, 58, 170), (160, 94, 170), (172, 62, 188), (172, 90, 188), (236, 62, 194), (236, 90, 194), (236, 58, 172), (236, 94, 172)], "dark")
    # the housing: its front edge one straight line up to the belt, its aft end drawn in to the engines
    housing = hull("housing", [
        (222, 50, 49.5), (222, 50, 120), (297, 181, 97), (297, 181, 127), (230, 72, 181), (230, 49, 181),
        (297, 125, 68), (408, 181, 97), (408, 181, 127), (477, 128, 68), (520, 110, 63), (520, 50, 58),
        (300, 126, 172), (440, 126, 172), (490, 110, 161), (514, 92, 180), (514, 50, 180), (300, 95, 184), (460, 95, 184), (380, 47, 110)])
    rim = [(408, 173, 102), (408, 173, 122), (486, 106, 158), (508, 86, 176), (508, 54, 176), (515, 46, 100), (515, 53, 66), (515, 104, 69)]
    cut(housing, hull("pocket", [P(s - 26, u, z) for s, u, z in rim] + [P(s + 90, u, z) for s, u, z in rim], "black"))
    # the dark middle lying in the diamond, the rotary gun's well in it
    mid = hull("mid", [
        (196, 150, 99.5), (196, 150, 128.5), (252, 110, 75), (252, 114, 154), (293, 170, 96.5), (293, 170, 127.5),
        (306, 168, 98), (306, 168, 126), (270, 100, 78), (268, 108, 152), (200, 60, 100), (200, 60, 128)], "steel")
    recess(mid, WELL, SIDE, 11)
    mount = [box("mount", 272, 291, 150, 163, 105, 124, "steel"), box("mount2", 238, 243, 148, 158, 107, 122, "dark")]
    # the raised shoulder, its sloped front open as the louvred intake
    shoulder = hull("shoulder", [
        (262, 54, 50), (262, 47, 57), (303, 60, 31), (303, 48, 42), (322, 104, 41), (298, 127, 68), (518, 57, 42), (518, 48, 53),
        (518, 101, 51), (518, 112, 65), (477, 129, 68)])
    recess(shoulder, INTAKE, (0, 0.6, 0.8), 10)
    ins = slats(INTAKE, (0, 0.6, 0.8), 6, 3, "dark", 0.42, 5, 2.0, along=1)
    keel = hull("keel", [(228, 47, 170), (228, 108, 172), (242, 60, 200), (242, 102, 200), (395, 60, 200), (395, 102, 200),
                         (456, 48, 184), (456, 102, 182), (300, 112, 176), (440, 110, 176)])
    for q in DOORS.values():
        recess(keel, q, DOWN, 5)
    f_up = hull("fair_u", [(347, 109, 55), (358, 104, 49), (358, 115, 59), (446, 104, 49), (446, 115, 59), (453, 109, 55),
                           (358, 114, 52), (446, 114, 52), (358, 102, 56), (446, 102, 56)])
    f_lo = hull("fair_l", [(348, 121, 173), (360, 128, 169), (360, 114, 180), (444, 128, 169), (444, 114, 180), (451, 121, 173),
                           (360, 116, 166), (444, 116, 166)])
    # stern: the vent on the oblique floor, the blocks the engine mouths stand on, dark ends of the tan
    vent = hull("vent", [(s + d, u, z) for d in (0, -26) for s, u, z in [(425, 156, 100), (467, 122, 90), (467, 122, 136), (425, 156, 126)]], "steel")
    vq = [(430, 152, 103.5), (462, 126, 95.5), (462, 126, 131), (430, 152, 122.5)]
    recess(vent, vq, (1, -0.5, 0), 7)
    vsl = slats(vq, (1, -0.5, 0), 5, 2, "dark", 0.45, 4, 1.5, along=1)
    blocks = [hull("cap_u", [(508, 59, 44.5), (508, 99, 48), (508, 108, 64), (508, 51, 54), (508, 51, 70), (533, 61, 47), (533, 95, 50),
                             (533, 104, 62), (533, 54, 55), (533, 54, 70), (508, 106, 74)], "dark"),
              hull("cap_l", [(488, 106, 160), (492, 90, 184), (492, 53, 184), (517, 90, 164), (519, 84, 183), (519, 54, 183), (492, 54, 168),
                             (517, 54, 168)], "steel")]
    for outline, s0, s1 in ((UPPER, 440, 519), (LOWER, 440, 513)):
        blocks.append(hull("block", scaled(outline, 1.14, s0) + scaled(outline, 1.18, s1 - 6) + scaled(outline, 1.14, s1), "dark"))
    # the light gun's rail along the wedge's inner side
    rail = [hull("rail", [(42, 50, 104), (42, 50, 122), (46, 45, 107), (46, 45, 119), (196, 45, 107), (196, 45, 119), (200, 50, 104), (200, 50, 122)], "dark"),
            box("cradle", 108, 150, 41, 47, 105, 121, "dark")]
    return join("Pod_R", [housing, wedge, mid, shoulder, keel, f_up, f_lo, vent, chin, chin2] + fork + guns + mount + ins + blocks + vsl + rail)


def rotary():
    """The rotary gun: four barrels, a ring and the ribbed drum, turning about its own axis."""
    at = (240, 160, 114.5)
    obs = [lathe("drum", at, FRONT, [(-32, 6.5), (-32, 8.6), (-24, 8.6), (-24, 7), (-21, 7), (-21, 8.8), (-13, 8.8), (-13, 7), (-10, 7), (-10, 8.8), (-2, 8.8),
                                     (0, 6), (2, 6)], 10, "steel", 30),
           lathe("ring", at, FRONT, [(19, 5.6), (22, 5.6)], 8, "dark", 30)]
    for du, dz in ((3.2, 0), (-3.2, 0), (0, 3.2), (0, -3.2)):
        obs.append(lathe("barrel", (240, 160 + du, 114.5 + dz), FRONT, [(0, 1.5), (28, 1.5)], 6, "steel", 30))
    ob = join("Barrel_R", obs, 0.008)
    pivot(ob, P(*at))
    return ob


def light_gun():
    obs = [hull("body", [(108, 34, 109), (108, 34, 118), (112, 33, 107), (112, 42, 106), (112, 42, 121), (140, 33, 107), (140, 42, 106), (140, 42, 121),
                         (112, 33, 120), (140, 33, 120), (146, 36, 109), (146, 41, 119)], "steel"),
           lathe("barrel", (110, 37.5, 113.5), FRONT, [(0, 2.6), (12, 2.6), (12, 1.7), (31, 1.7), (31, 2.7), (38, 2.7)], 8, "steel", 30),
           box("clip", 120, 132, 35, 41, 100, 107, "dark")]
    ob = join("Gun_R", obs, 0.008)
    pivot(ob, P(128, 42, 113.5))
    return ob


def fin(name, root, tip, thick):
    a, b = P(*root[0]), P(*root[1])
    c, d = P(*tip[1]), P(*tip[0])
    n = (b - a).cross(d - a).normalized()
    pts = []
    for e0, e1, t in ((a, b, thick), (d, c, thick * 0.62)):
        for f, h in ((0.0, 0.3), (0.16, 1.0), (0.9, 1.0), (1.0, 0.35)):
            p = e0.lerp(e1, f)
            pts += [p + n * t * h / 2, p - n * t * h / 2]
    ob = join(name, [hull(name, pts)], 0.01)
    pivot(ob, a.lerp(b, 0.55))
    return ob


def door(name, quad):
    q = [P(*p) for p in quad]
    n = sp.quad_frame(q, Vector(DOWN))
    c = sum(q, Vector()) / 4
    q = [c + (p - c) * 0.95 for p in q]
    ob = join(name, [hull(name, [p - n * 0.004 for p in q] + [p - n * 0.034 for p in q])], 0.008)
    pivot(ob, (q[1] + q[2]) / 2)      # hinged on the outer edge
    return ob


def leg(name, s, u, z, h=46):
    """A strut and foot drawn standing under (s, u, z), stowed h px up inside the hull; the rig slides it down."""
    st = hull("strut", [(s + ds, u + du, zz) for zz, r in ((z - 6, 4.2), (z + h - 12, 4.2)) for ds in (-r, r) for du in (-r, r)], "dark")
    pi = hull("piston", [(s + ds, u + du, zz) for zz, r in ((z + h - 14, 2.6), (z + h - 3, 2.6)) for ds in (-r, r) for du in (-r, r)], "steel")
    br = hull("brace", [(s + 14 + ds, u + du, z - 4) for ds in (-2, 2) for du in (-2, 2)] +
              [(s + 3 + ds, u + du, z + h - 16) for ds in (-2, 2) for du in (-2, 2)], "steel")
    ft = hull("foot", [(s + ds, u + du, zz) for zz, a, b in ((z + h - 4, 7, 5), (z + h, 11, 8)) for ds in (-a, a) for du in (-b, b)], "dark")
    ob = join(name, [st, pi, br, ft], 0.008)
    pivot(ob, P(s, u, z))
    ob.location = P(s, u, z - h)
    return ob


def centre():
    nose = hull("nose", both([
        (167, 14, 97), (167, 14, 129), (170, 14.5, 93), (187, 20, 58), (187, 26, 68), (200, 28, 86), (200, 28, 130),
        (232, 24, 43), (232, 37, 60), (232, 32, 130), (212, 22, 48)]))
    recess(nose, [(171, -11.5, 91), (171, 11.5, 91), (186, 17, 60.2), (186, -17, 60.2)], (0, 0.8, 0.5), 3, "glass", 0.92)
    for k in (1, -1):
        recess(nose, [(173, 17.5 * k, 91), (188, 23 * k, 62), (198, 27 * k, 78), (190, 24 * k, 91)], (k, 0.6, 0.3), 2.5, "glass", 0.88)
    back = hull("back", both([
        (232, 24, 43), (232, 37, 60), (232, 32, 130), (272, 25, 36), (272, 40, 56), (392, 46, 57), (392, 27, 36), (392, 32, 104),
        (392, 32, 130), (272, 32, 104)]))
    top = hull("top", both([(248, 21, 43), (299, 20, 24.5), (334, 20, 25.5), (380, 22, 30), (393, 24, 34), (290, 28, 40), (393, 30, 44), (248, 25, 47)]))
    recess(top, [(255, -13, 40.5), (255, 13, 40.5), (295, 13, 26), (295, -13, 26)], (0, 0.4, 0.9), 5, "glass", 0.94)
    under = hull("under", both([(171, 14, 129), (178, 20, 152), (190, 26, 164), (470, 28, 165), (470, 30, 118), (200, 29, 118)]), "dark")
    recess(under, [(172.4, -9, 133.5), (172.4, 9, 133.5), (176.6, 11, 147.5), (176.6, -11, 147.5)], (0, 1, -0.3), 4, "black")
    feet = [hull("foot%d" % k, [(186, 13 * k, 160), (186, 18 * k, 160), (190, 13 * k, 170), (190, 18 * k, 170), (330, 13 * k, 170), (330, 18 * k, 170),
                                (338, 13 * k, 162), (338, 18 * k, 162)], "steel") for k in (1, -1)]
    deck = hull("deck", both([
        (386, 44, 59), (386, 28, 37), (386, 44, 112), (463, 35, 63), (466, 22, 48), (484, 20, 51), (484, 23, 62), (484, 29, 80), (484, 24, 120),
        (463, 33, 120)]), "dark")
    z = lambda s: 37 + (s - 386) * 0.1375
    recess(deck, [(393, -16.5, z(393)), (393, 16.5, z(393)), (463, 16, z(463)), (463, -16, z(463))], TOP, 8)
    dsl = slats([(394, -16, z(394)), (394, 16, z(394)), (446, 16, z(446)), (446, -16, z(446))], TOP, 9, 2, "steel", 0.5, 5, along=1)
    lid = hull("lid", both([(446, 14, z(446) + 2), (461, 14, z(461) + 2), (446, 14, z(446) + 8), (461, 14, z(461) + 8)]), "steel")
    # stern column, two framed plates (back view)
    low = hull("low", both([(430, 31, 116), (482, 28, 118), (486, 30, 140), (480, 29, 166), (430, 29, 166)]), "dark")
    p1 = hull("p1", both([(478, 25, 68), (478, 25, 120), (490, 21, 71), (490, 21, 117), (490, 18, 121), (478, 22, 124)]), "steel")
    recess(p1, [(490, -14, 79), (490, 14, 79), (490, 14, 108), (490, -14, 108)], BACK, 3, "dark")
    p2 = hull("p2", both([(478, 21, 127), (488, 18, 128), (490, 21, 155), (478, 24, 160), (488, 20, 161)]), "dark")
    recess(p2, [(489, -13, 133), (489, 13, 133), (489.6, 15, 153), (489.6, -15, 153)], BACK, 3, "black")
    # the beams the side hulls ride on: they run on into them, so there is beam to see when they part
    beams = [box("beam", 199, 229, -66, 66, 85, 154, "dark"), box("beam", 228, 263, -66, 66, 79, 148, "tan"),
             box("beam", 262, 323, -66, 66, 87, 150, "dark"), box("beam", 322, 391, -66, 66, 79, 146, "tan"),
             box("beam", 390, 458, -62, 62, 62, 142, "dark"),
             hull("lug", [(330, u, z_) for u in (36, 50) for z_ in (100, 124)] + [(462, u, z_) for u in (36, 46) for z_ in (94, 128)], "steel"),
             hull("lug", [(330, -u, z_) for u in (36, 50) for z_ in (100, 124)] + [(462, -u, z_) for u in (36, 46) for z_ in (94, 128)], "steel")]
    return join("Hull", [back, nose, top, under, deck, low, p1, p2, lid] + feet + dsl + beams)


def glow():
    """Light on the beams, inside the side hulls until a fold parts them."""
    obs = []
    for s0, s1, z in ((203, 225, 84), (266, 318, 86), (394, 440, 61)):
        for k in (1, -1):
            obs.append(hull("slat_g", [(s, u * k, zz) for s in (s0, s1) for u in (49.5, 64) for zz in (z, z + 1)], "glow"))
    ob = join("VentGlow", obs, 0.001)
    return ob


def build():
    sp.start()
    centre()
    glow()
    pod = side_hull()
    pivot(pod, P(300, 50, 113))
    kids = [fin("FinUp_R", [(357, 108, 54), (456, 108, 54)], [(431, 146, 1.5), (472, 146, 1.5)], 0.13),
            fin("FinLo_R", [(357, 120, 172), (446, 120, 172)], [(430, 186, 211), (468, 186, 211)], 0.13),
            bell("BellUp_R", UPPER, 512, 546), bell("BellLo_R", LOWER, 506, 539),
            door("DoorA_R", DOORS["A"]), door("DoorB_R", DOORS["B"]), leg("LegA_R", 266, 81, 194), leg("LegB_R", 368, 81, 194),
            rotary(), light_gun()]
    bpy.context.view_layer.update()
    for o in kids:
        child(o, pod)
    sp.mirror_tree(pod)
    sp.root("Lancer")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    if "--look" in args:
        sp.look(args[args.index("--look") + 1], VIEWS)
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "lancer.blend"))
