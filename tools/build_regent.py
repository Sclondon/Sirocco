# The Regent, a new ship (the user, 2026-12-23: "the regent needs a totally new model"), after art/concept/regent/
# regent_turn.png, built the way the Drifter and the Mantle were (tools/ship_parts.py).
#   blender -b --factory-startup --python tools/build_regent.py -- [--look <dir>]
# writes art/ship/fleet/imperial/v2/regent.blend.
# Corners are (s, u, z) in the picture's pixels (its views cut into v2/views/): s along from the nose and z down off the
# side view, u out from the centre line off the front view. Changed from the picture (the coordinator, so it doesn't
# read as a battleship on water; the user said yes): the bridge a third lower and sunk into a collar, two more slabs
# under the hull, fewer steps, and the sun in a slot cut right through the hull so it can turn. It keeps the row's 9 m.
import bpy, math, os, sys
from mathutils import Vector

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import ship_parts as sp
from ship_parts import hull, both, cut, recess, slats, join, pivot, on, prism, twin, octagon, lathe, mirror_body, soft

ROOT = os.path.dirname(TOOLS)
ART = os.path.join(ROOT, "art", "ship", "fleet", "imperial", "v2")
K = 9.0 / 575.0
S0, Z0 = 297.5, 193.0
sp.setup(K, S0, Z0)
P = sp.P
SIDE, FRONT, BACK, TOP, DOWN = (1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)

MODS = [(137, 192), (197, 251), (256, 310), (315, 374)]        # the four bay modules a side
SPINE = [(30, 168), (36, 171), (57, 193), (57, 291), (41, 314), (35, 319)]
WEDGE = [(50, 194), (60, 194), (116, 219), (116, 262), (60, 289), (50, 289)]
INNER = [(49, 194.4), (60, 194.4), (74, 200.6), (74, 281.8), (60, 288.6), (49, 288.6)]
SUNK = [(50, 198), (60, 198), (112.5, 221.5), (112.5, 259.5), (60, 285), (50, 285)]
SUN = (446, 0, 119)
SLOT = (433, 459)


def bays(i):
    a, b = MODS[i]
    top = [(u, max(z, 174)) for u, z in SPINE] if i == 0 else SPINE
    out = [prism("spine", twin(top), a, b)]
    body = prism("bay", SUNK, a + (7 if i == 0 else 1), b - 1)
    # the opening: a dark hold behind the doors, notched at its ends
    cut(body, hull("hold", [(s, u, z) for s in (a + 9.5, b - 9.5) for u in (84, 130) for z in (228, 253)], "black"))
    rib = [prism("rib", WEDGE, a, a + 8.5), prism("rib", WEDGE, b - 8.5, b), prism("inner", INNER, a + (7 if i == 0 else 0.6), b - 0.6)]
    if i == 0:       # the first one's front: a sunk panel with two bars
        q = on(rib[0], [(64, 208), (108, 226), (108, 256), (64, 275)], "front")
        recess(rib[0], q, FRONT, 5, "dark")
        rib += [prism("bar", [(70, z), (100, z), (100, z + 3.5), (70, z + 3.5)], 139.5, 143.2, "gold") for z in (229, 249)]
    out += [body] + rib + [mirror_body(o) for o in [body] + rib]
    return out


def slot(ob):
    return cut(ob, hull("slot", [(s, u, z) for s in SLOT for u in (-95, 95) for z in (60, 241)], "dark"))


def octcut(ob, o, k, s0, s1, mat):
    return cut(ob, prism("c", [(sum(u for u, z in o) / 8 + (u - sum(u for u, z in o) / 8) * k, sum(z for u, z in o) / 8 + (z - sum(z for u, z in o) / 8) * k) for u, z in o], s0, s1, mat))


def pods():
    out = []
    for z0, z1 in ((163, 233), (248, 318)):
        o = octagon(50, 120, z0, z1, 13)
        p = prism("pod", o, 463, 562, "tan", 0.74, 1.0, 15)
        octcut(p, o, 0.86, 553, 580, "dark")
        octcut(p, o, 0.60, 455, 468, "dark")
        out.append(p)
        zc = (z0 + z1) / 2
        out.append(prism("collar", octagon(48.5, 121.5, z0 - 1.5, z1 + 1.5, 13.5), 505, 521))
        k = 1 if z0 < 200 else -1
        out.append(hull("plate", [(s, u, zc + k * z) for s, z in ((538, -9), (573, -9), (573, 9), (538, 9)) for u in (112, 123.5)]))
    out.append(prism("link", [(20, 208), (100, 208), (110, 216), (110, 268), (100, 276), (20, 276)], 474, 546, "dark"))
    out += [prism("strut", [(60, z), (103, z), (103, z + 5), (60, z + 5)], 540, 549, "steel") for z in (234.5, 242)]
    return out


def bell(name, z0, z1):
    zc = (z0 + z1) / 2
    o = octagon(57, 113, z0, z1, 11)
    b = prism(name, o, 550, 585, "steel", 1.0, 0.95, 0, 16)
    octcut(b, o, 0.80, 578, 600, "dark")
    cut(b, prism("hole", octagon(68, 102, zc - 17, zc + 17, 7), 566, 600, "black"))
    ring = lathe("ring", (569, 85, zc), (0, -1, 0), [(-4, 11.5), (4, 11.5), (4, 16), (-4, 16), (-4, 11.5)], 16, "steel")
    fl = lathe("floor", (569, 85, zc), (0, -1, 0), [(-3, 12.5), (0, 12.5)], 16, "glow")
    b = join(name, [b, ring, fl], 0.02)
    pivot(b, P(552, 85, zc))
    return b


def sun():
    c = P(*SUN)
    hub = lathe("hub", c, (0, -1, 0), [(-11, 0), (-10.6, 9), (-8.6, 20), (-5.5, 28), (-4.2, 30), (-4.2, 36), (4.2, 36), (4.2, 30), (5.5, 28), (8.6, 20), (10.6, 9), (11, 0)], 24, "gold")
    disc = lathe("disc", c, (0, -1, 0), [(-1.6, 30), (-1.6, 60), (1.6, 60), (1.6, 30), (-1.6, 30)], 24, "gold")
    s = join("Sun", [hub, disc], 0.012)
    pivot(s, c)

    def blade(a, r0, r1, w0, w1, t0, t1):
        a = math.radians(a)
        d, n = Vector((math.sin(a), 0, math.cos(a))), Vector((math.cos(a), 0, -math.sin(a)))
        return hull("blade", [c + (d * r + n * w * e + Vector((0, f * t, 0))) * K for r, w, t in ((r0, w0, t0), (r1, w1, t1)) for e in (1, -1) for f in (1, -1)], "gold")
    a = [blade(i * 45, 33, 98, 3.6, 8.0, 4.0, 3.0) for i in range(8)] + [blade(i * 45, 33, 70, 1.7, 1.7, 5.4, 4.6) for i in range(8)]
    b = [blade(i * 45 + 15 * j, 33, 89, 2.6, 6.0, 3.4, 2.6) for i in range(8) for j in (1, 2)]
    out = [s]
    for nm, x in (("SunA", a), ("SunB", b)):
        o = join(nm, x, 0.012)
        pivot(o, c)
        out.append(o)
    return out


def doors():
    out = []
    for nm, z0, z1, h in (("DoorU_R", 228.6, 240.2, 228.6), ("DoorD_R", 240.8, 252.4, 252.4)):
        x = []
        for a, b in MODS:
            x.append(hull("leaf", [(s, u, z) for s in (a + 10, b - 10) for u in (109, 113.6) for z in (z0, z1)]))
        o = join(nm, x, 0.02)
        pivot(o, P(255, 113, h))
        out.append(o)
    return out


def leg(name, s, u):
    z, h = 334, 44
    st = hull("strut", [(s + a, u + b, zz) for zz in (z - 8, z + h - 14) for a in (-6, 6) for b in (-4, 4)], "dark")
    pi = hull("piston", [(s + a, u + b, zz) for zz in (z + h - 16, z + h - 4) for a in (-3.5, 3.5) for b in (-2.5, 2.5)], "steel")
    ft = hull("foot", [(s + a, u + b, zz) for zz, a0, b0 in ((z + h - 5, 9, 5), (z + h, 14, 7)) for a in (-a0, a0) for b in (-b0, b0)], "dark")
    o = join(name, [st, pi, ft], 0.012)
    pivot(o, P(s, u, z))
    o.location = P(s, u, z - h + 1)
    return o


def rail():
    r = hull("rail", [(10, 14.5, 170), (10, 21, 170), (10, 14.5, 312), (10, 21, 312), (33, 31, 169), (33, 36, 174), (33, 36, 308), (33, 31, 313),
                      (152, 31, 169), (152, 36, 174), (152, 36, 308), (152, 31, 313), (152, 14.5, 169), (152, 14.5, 313), (13, 14.5, 169), (13, 14.5, 313)])
    o = join("Rail_R", [r], 0.02)
    pivot(o, P(90, 20, 241))
    return o


def centre():
    obs = []
    # prow: the core the two rails ride on, its slots
    prow = hull("prow", [(s, u, z) for s in (15, 200) for u in (-14, 14) for z in (175, 309)])
    recess(prow, on(prow, [(-6, 179), (6, 179), (6, 212), (-6, 212)], "front"), FRONT, 5, "dark")
    recess(prow, on(prow, [(-4.5, 250), (4.5, 250), (4.5, 305), (-4.5, 305)], "front"), FRONT, 5, "dark")
    obs.append(prow)
    obs.append(prism("chan", twin([(30, 180), (30, 304)]), 24, 150, "dark"))      # what shows when the rails part
    # second slab, both sides
    obs.append(prism("step", twin([(34, 186), (50, 194), (50, 287), (34, 295)]), 85, 142, "tan", 0.985, 1.0, 3))
    for i in range(4):
        obs += bays(i)
    # the big shoulder with its vents, the slot for the sun through it
    sh = hull("shoulder", both([(372, 57, 190), (372, 57, 292), (378, 107, 206), (378, 107, 277), (400, 148, 221), (400, 148, 261), (497, 148, 221), (497, 148, 261),
                                (512, 122, 212), (512, 122, 270), (500, 57, 190), (500, 57, 292)]))
    sh0 = sh.copy()
    sh0.data = sh.data.copy()
    sp.link(sh0)
    vs = []
    for k in (1, -1):
        for v, view, o in (([(119, 219), (141, 226), (141, 256), (119, 263)], "front", (0.9, 0.5, 0)), ([(127, 220), (142, 226), (142, 256), (127, 263)], "back", (0.9, -0.5, 0))):
            q = [(s, u * k, z) for s, u, z in on(sh0, v, view)]
            out = (o[0] * k, o[1], 0)
            vs += slats(q, out, 5, 1.5, "steel", 0.42, 4, 1.0, along=1)
            recess(sh, q, out, 7, "black")
    bpy.data.objects.remove(sh0)
    slot(sh)
    # raised plates either side of the slot (top view)
    deck = [hull("deck", [(s, u, z) for s, u, z in ((380, 60, 187.5), (429, 60, 187.5), (429, 98, 198.5), (384, 98, 198.5), (380, 60, 194), (429, 60, 194), (429, 98, 206), (384, 98, 206))])]
    deck += [mirror_body(o) for o in deck]
    spine = slot(prism("spine2", twin([(u * 0.995, 241 + (z - 241) * 0.995) for u, z in SPINE]), 372, 482))
    stern = slot(hull("stern", both([(440, 36, 169), (440, 48, 194), (440, 48, 290), (440, 38, 318), (488, 33, 170), (488, 48, 194), (488, 48, 290), (488, 34, 318), (552, 23, 199), (552, 30, 240), (552, 23, 283),
                                (520, 26, 313)])))
    q = on(stern, [(-18, 208), (18, 208), (22.5, 240), (18, 275), (-18, 275), (-22.5, 240)], "back")
    recess(stern, q, BACK, 4, "dark")
    ins = [hull("ins", [(s, u, z) for s in (547, 551) for u, z in twin([(12.5, z0), (12.5, z1)])]) for z0, z1 in ((211, 229), (233, 249), (253, 272))]
    q = on(stern, [(500, -17), (500, 17), (532, 14), (532, -14)], "top")
    recess(stern, q, TOP, 4, "dark")
    lid = slats([q[1], q[2], q[3], q[0]], TOP, 1, 1.2, "tan", 0.66, 3)
    obs += [sh] + vs + deck + [spine, stern] + ins + lid
    # weight underneath: two more slabs and the keel
    under = prism("under", twin([(52, 314), (52, 324), (42, 335)]), 150, 505, "tan", 0.80, 0.80, 16, 22)
    keel = prism("keel", twin([(33, 330), (33, 341), (24, 350)]), 232, 470, "tan", 0.72, 0.72, 20, 24)
    q = on(keel, [(290, -14), (290, 14), (410, 14), (410, -14)], "bottom")
    recess(keel, q, DOWN, 4, "dark")
    obs += [under, keel] + slats([q[1], q[2], q[3], q[0]], DOWN, 3, 1.0, "tan", 0.86, 3, 0, along=1)
    # the bridge: a collar, the neck, two heavy slabs with the lit slit between them
    obs.append(hull("collar", both([(338, 36, 172), (350, 31, 163), (431, 31, 163), (431, 38, 172)])))
    obs.append(hull("neck", both([(356, 24, 166), (365, 18, 149), (431, 18, 149), (431, 27, 166)])))
    head = [(358, 14), (372, 30), (431, 30)]
    obs.append(hull("head_u", both([(s, u, 137) for s, u in head] + [(s, u, 131) for s, u in head] + [(368, 18, 127.5), (431, 23, 127.5)])))
    obs.append(hull("head_l", both([(s, u, 142) for s, u in head] + [(s, u, 148) for s, u in head] + [(366, 15, 152), (431, 25, 152)])))
    obs.append(hull("slit", both([(s + 2.5 * (s < 400), u - 2.2, z) for s, u in head for z in (136, 143)]), "glass"))
    obs.append(hull("yoke", both([(408, 9, 129), (421, 9, 108), (424, 10, 106), (431, 10, 106), (431, 16, 130), (408, 14, 130)])))
    # the tower behind the sun, its grille
    tw = hull("tower", both([(461, 13, 105), (471, 12.5, 105), (461, 20, 150), (461, 28, 172), (488, 19, 168), (488, 24, 172)]))
    q = on(tw, [(-7, 119), (7, 119), (12, 160), (-12, 160)], "back")
    recess(tw, q, (0, -1, 0.3), 5, "dark")
    obs += [tw] + slats([q[0], q[1], q[2], q[3]], (0, -1, 0.3), 9, 2.4, "steel", 0.45, 3, 0.8, along=1)
    obs.append(lathe("axle", P(*SUN), (0, -1, 0), [(9, 6), (18, 6)], 12, "steel"))
    obs.append(lathe("axle2", P(*SUN), (0, -1, 0), [(-18, 5), (-9, 5)], 12, "steel"))
    # pods, both sides
    pp = pods()
    obs += pp + [mirror_body(o) for o in pp]
    return join("Hull", obs, 0.024)


def core():
    """Thin plates in the three gaps between the modules: they light up in a fold."""
    x = []
    for a, _ in MODS[1:]:
        x.append(prism("gap", twin([(28, 173), (35, 175.5), (53.5, 196), (53.5, 287), (38, 311), (33, 315)]), a - 7, a + 3, "black"))
        w = prism("gapw", [(48, 199), (60, 199), (110, 222), (110, 259), (60, 284), (48, 284)], a - 7, a + 3, "black")
        x += [w, mirror_body(w)]
    o = join("Core", x, 0.012)
    pivot(o, P(255, 0, 241))
    return o


def build():
    sp.start()
    centre()
    core()
    s = sun()
    right = [rail(), bell("BellU_R", 170, 226), bell("BellD_R", 255, 311), leg("LegF_R", 205, 43), leg("LegB_R", 440, 43)] + doors()
    bpy.context.view_layer.update()
    sp.child(s[1], s[0])
    sp.child(s[2], s[0])
    for o in right:
        sp.mirror_tree(o)
    sp.root("Regent")


LOOK = {"front": ((0, 1, 0), (0, 0, 1), 1.0, (316, 340), (158, 193)), "left": ((-1, 0, 0), (0, 0, 1), 1.0, (595, 340), (297.5, 193)),
        "top": ((0, 0, 1), (1, 0, 0), 0.965, (576, 295), (287.5, 148.5)), "right": ((1, 0, 0), (0, 0, 1), 1.0, (595, 340), (297.5, 193)),
        "back": ((0, -1, 0), (0, 0, 1), 1.0, (319, 340), (159.5, 193))}

if __name__ == "__main__":
    ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    if "--look" in ARGS:
        sp.look(ARGS[ARGS.index("--look") + 1], LOOK)
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "regent.blend"))
