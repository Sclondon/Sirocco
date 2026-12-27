# House Rhime's ship (the user, 2026-12-26: "Just do all of them"), built from its approved sheet
# art/concept/houses/v2/07_rhime.png: an icebreaker of frosted stone slabs, split down its back and round its waist, dark
# machinery and ice-blue light in the splits. The sheet is one painting: the camera it was painted from was worked out from
# its corners (kept in art/ship/houses/rhime/v2/sheet_camera.txt), every corner below read back through it, and `--look <dir>`
# renders the model from there. A fold parts the four bow slabs like breaking ice; the bridge is a turret that looks where
# the ship turns and its two prongs are the guns.
#   blender -b --factory-startup --python tools/build_rhime.py -- [--look <dir>]
# writes art/ship/houses/rhime/v2/rhime.blend; then tools/bake_rhime.py paints and exports it.
# Places are (s, u, h) in centimetres: s from the bow, u out from the centre line, h up from the middle.
import math, os, sys
from mathutils import Matrix, Vector
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
from ship_parts import cut, join, pivot, lathe, child

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art", "ship", "houses", "rhime", "v2")
CAM_FILE = os.path.join(ART, "sheet_camera.txt")
sp.setup(0.01, 750.0, 0.0)
BEV = 0.028


def P(s, u, h):
    return sp.P(s, u, -h)


def body(name, pts, mat="tan", sym=False):
    """A closed slab from its corners (s, u, h); sym: across the centre line."""
    q = [P(*p) for p in pts]
    return sp.hull(name, q + [P(s, -u, h) for s, u, h in pts] if sym else q, mat)


def box(name, s0, s1, u0, u1, h0, h1, mat="dark", sym=False):
    return body(name, [(s, u, h) for s in (s0, s1) for u in (u0, u1) for h in (h0, h1)], mat, sym)


def plain(o):
    o["plain"] = 1      # (too small for bevels)
    return o


def other(obs):
    """The same bodies on the port side."""
    return obs + [mirror(o) for o in obs]


def mirror(o):
    c = sp.mirror_body(o)
    for k in ("plain", "soft"):
        if k in o:
            c[k] = o[k]
    return c


def ice(s, u, h, long, w=3.2):
    """An icicle hanging from (s, u, h)."""
    return plain(body("ice", [(s - w, u, h + 2), (s + w, u, h + 2), (s, u - w, h + 2), (s, u + w, h + 2), (s, u, h - long)], "gold"))


def row(seed, a, b, n, long):
    """Icicles in a ragged row from a to b."""
    out = []
    for i in range(n):
        r = [math.modf(abs(math.sin((seed + i * 7.3) * k)) * 437.5)[0] for k in (12.9, 78.2, 37.7)]
        t = (i + 0.2 + 0.6 * r[0]) / n
        out.append(ice(*(a[j] + (b[j] - a[j]) * t for j in range(3)), long * (0.35 + 0.65 * r[1] ** 2), 1.8 + 1.8 * r[2]))
    return out


def flat(a, b, c, s, h):
    """The corner at (s, h) on the flat face through three others, so one great slab face stays one face."""
    a, b, c = Vector(a), Vector(b), Vector(c)
    n = (b - a).cross(c - a)
    return s, a.y - (n.x * (s - a.x) + n.z * (h - a.z)) / n.y, h


# ---- the four slabs of the bow

def bow_top():
    a, b, c = (15, 45, 88), (1, 57, 15), (231, 71, 97)      # the side: a face for the bow, one for the rest
    d = flat(a, b, c, 231, 11)
    f = (672, 105, 86)
    e = flat(c, d, f, 531, 1)
    ob = body("slab", [a, b, c, d, e, f, (13, 9, 100), (3, 9, 15), (231, 9, 108), (672, 9, 98), (531, 9, 1)])
    cut(ob, box("c", 398, 482, 84, 140, -20, 19, "black"))      # the vent let into its lower edge
    cut(ob, body("c", [(p, u, h) for p, h in ((392, -10), (488, -10), (408, 19), (472, 19)) for u in (96, 140)], "black"))
    cut(ob, box("c", -20, 9, -2, 24, 0, 58, "dark"))            # the step in its front face
    obs = [ob] + [plain(box("tooth", s, s + 7, 84, 99, 6, 19, "steel")) for s in (412, 430, 448, 466)]
    obs += row(3, (40, 61, 15), (330, 97, 9), 7, 26)
    ob = join("Top_R", obs, BEV)
    pivot(ob, P(600, 60, 50))
    return ob


def bow_keel():
    a, b, c = (1, 57, -10), (3, 8, -149), (512, 116, -28)
    ob = body("keel", [a, b, c, flat(a, b, c, 561, -90), flat(a, b, c, 583, -118), (3, 5, -10), (3, 5, -149), (512, 9, -28), (561, 9, -90), (583, 9, -118)])
    cut(ob, box("c", -20, 34, -5, 27, -72, 10, "dark"))         # the lit channel down the prow
    cut(ob, box("c", -20, 12, -5, 15, -112, 10, "dark"))
    cut(ob, body("c", [(s, u, h) for s, h in ((205, -160), (425, -160), (228, -119), (400, -112)) for u in (-9, 90)], "black"))      # and the notch under it
    obs = [ob] + [plain(box("rib", s, s + 12, 4, 50, -122, -108, "steel")) for s in (246, 282, 318, 354)]
    obs += [plain(box("lip", 402, 478, 98, 118, -40, -33, "steel"))]
    obs += row(8, (50, 69, -11), (120, 82, -12), 3, 30) + row(9, (240, 46, -118), (390, 60, -113), 4, 20) + row(5, (440, 60, -125), (570, 74, -118), 3, 18)
    ob = join("Keel_R", obs, BEV)
    pivot(ob, P(560, 60, -60))
    return ob


# ---- the middle

def middle():
    """Starboard half of all that stands still, but what lies across the centre line."""
    obs = [
        # the terraces, split down the middle by the slot
        body("deckA", [(560, 10, 60), (676, 10, 91), (676, 104, 86), (1125, 10, 96), (1125, 96, 92), (690, 118, 52), (650, 110, 40), (1150, 100, 40), (1150, 10, 40), (560, 10, 30), (600, 90, 30)]),
        body("deckB", [(539, 10, 100), (539, 84, 98), (594, 10, 131), (594, 72, 131), (1090, 10, 131), (1075, 72, 131), (1140, 86, 88), (1140, 10, 88), (680, 88, 88)]),
        body("deckC", [(668, 10, 126), (668, 62, 126), (720, 10, 163), (720, 50, 163), (985, 50, 163), (985, 10, 163), (1050, 64, 126), (1050, 10, 126)]),
        body("step", [(985, 60, 80), (985, 124, 72), (1000, 60, 111), (1000, 100, 110), (1095, 60, 111), (1095, 98, 110), (1130, 60, 80), (1130, 116, 70)]),
        # the block on the side deck
        body("block", [(806, 80, 116), (812, 112, 115), (980, 80, 110), (975, 110, 108), (817, 162, 46), (947, 162, 42), (817, 150, 22), (947, 150, 18), (800, 80, 22), (985, 80, 18)]),
        # the flank under the side deck and the sill below it
        body("sill", [(652, 206, -33), (1020, 206, -31), (650, 206, -42), (1022, 206, -41), (1252, 97, -24), (1252, 97, -40), (558, 118, -76), (558, 118, -90), (660, 6, -30), (1252, 6, -24), (690, 48, -137), (1000, 50, -137), (690, 6, -139),
                      (1000, 6, -139), (1230, 60, -72), (1230, 6, -74), (558, 6, -90)]),
        # the tail's lower half
        body("tailL", [(1235, 98, -26), (1426, 78, 3), (1476, 58, 0), (1476, 10, 0), (1235, 10, -26), (1181, 90, -61), (1430, 52, -34), (1476, 20, -42), (1476, 6, -42), (1181, 6, -72)]),
        # wedges in the diamond mouth ahead of the side deck
        body("jawU", [(562, 84, 38), (562, 122, 30), (640, 84, 38), (640, 158, 26), (566, 120, 24), (640, 156, 20), (562, 84, 20), (640, 84, 20)]),
        body("jawL", [(556, 84, -20), (560, 126, -20), (640, 84, -20), (640, 164, -20), (572, 116, -44), (640, 134, -56), (562, 84, -44), (640, 84, -56)]),
        body("gallery", [(560, 6, -40), (560, 84, -40), (644, 176, -40), (1060, 186, -36), (1240, 84, -30), (1240, 6, -30), (560, 6, 40), (560, 84, 40), (644, 160, 36), (1060, 150, 40), (1240, 80, 46), (1240, 6, 46)], "dark"),
    ]
    obs += [plain(body("fin", [(s, u, h) for s in (d, d + 7) for u, h in ((84, 91), (106, 86), (84, 116))])) for d in (640, 688, 736)]
    obs += [plain(box("post", s, s + 9, 150, 190, -33, 14, "steel")) for s in (656, 740, 830, 920, 1008)]
    obs += [plain(box("post", s, s + 8, 70, 92, -28, 40, "steel")) for s in (1140, 1215)]
    obs += [plain(box("pipe", 600, 1050, 176, 183, h, h + 5, "steel")) for h in (-22,)]
    obs += [box("mach", 646, 654, 118, 172, h0, h1, "steel") for h0, h1 in ((-14, -2), (4, 18))]
    obs += row(21, (700, 40, -136), (960, 44, -136), 5, 26) + row(14, (660, 206, -40), (1000, 206, -40), 4, 16)
    return other(obs)


def machinery():
    """The dark heart in the splits, with its posts and pipes."""
    c = body("core", [(22, 30, 40), (22, 40, 4), (22, 40, -30), (22, 20, -60), (300, 74, 40), (300, 82, -40), (560, 92, 60), (560, 98, -60), (22, 0, 70), (560, 0, 80), (300, 20, -110), (560, 40, -110)], "dark", True)
    slot = box("slot", 30, 560, 0, 8.4, 40, 86, "dark", True)
    ramp = body("ramp", [(530, 9.5, 60), (530, 9.5, 92), (560, 9.5, 97), (604, 9.5, 119), (664, 9.5, 119), (718, 9.5, 150), (780, 9.5, 150), (780, 9.5, 60)], "dark", True)
    tail = body("tcore", [(1100, 80, -34), (1100, 80, 50), (1446, 60, 46), (1446, 60, -6), (1446, 0, 62), (1100, 0, 80)], "dark", True)
    obs = [c, slot, ramp, tail, box("slot2", 780, 1150, 0, 9.9, 50, 126, "dark", True)]
    half = []
    for s, w in ((58, 6), (112, 5), (150, 9), (210, 5), (236, 5), (300, 9), (352, 5), (384, 9), (500, 6)):
        u = 40 + (s - 22) * 0.138
        half.append(plain(body("post", [(s + a * w / 2, u + b, h) for a in (-1, 1) for b, h in ((-8, 22), (8, 15), (12, 8), (12, -14), (6, -26), (-8, -26))], "steel")))
    for h, r in ((9, 2.4), (-9, 2.0)):
        half.append(plain(body("pipe", [(s, (45 if s < 100 else 100) + du, h + dh) for s in (40, 520) for du in (-r, r) for dh in (-r, r)], "steel")))
    # frames across the floor of the slot
    for s in (90, 170, 250, 330, 410, 490):
        obs.append(plain(box("bar", s, s + 6, 0, 8.8, 80, 90, "steel", True)))
    for s, h in ((575, 107), (640, 121), (690, 137), (740, 152)):
        obs.append(plain(box("bar", s, s + 6, 0, 9.8, h - 8, h + 1, "steel", True)))
    obs += other(half)
    # the wedge under its belly and the ramp between the tail's slabs
    obs.append(body("belly", [(668, 44, -134), (1010, 46, -134), (739, 24, -178), (739, 34, -166), (831, 26, -186), (984, 24, -180), (984, 38, -166), (1056, 22, -136), (668, 0, -138), (739, 0, -182), (831, 0, -187), (984, 0, -182)], "tan", True))
    obs += [ice(s, u, -182, l) for s, u, l in ((800, 12, 13), (846, -9, 11), (930, 14, 12), (765, -14, 10))]
    obs.append(body("humptail", [(1118, 12, 80), (1118, 12, 118), (1150, 12, 104), (1205, 12, 98), (1215, 12, 80)], "tan", True))
    # what the bridge stands on
    obs.append(body("neck", [(790, 34, 158), (960, 34, 158), (800, 40, 174), (950, 40, 174)], "dark", True))
    return obs


def bridge():
    ob = body("bridge", [(812, 34, 160), (962, 34, 160), (836, 64, 154), (986, 64, 158), (828, 60, 187), (946, 58, 193), (840, 0, 193), (946, 0, 193), (812, 0, 160), (962, 0, 160)], "tan", True)
    cut(ob, box("c", 700, 1100, -7, 7, 183, 220, "dark"))       # the slot goes on over its roof
    ob = join("Bridge", [ob, plain(box("in", 800, 836, 0, 52, 168, 188, "dark", True))], 0.022)
    pivot(ob, P(890, 0, 165))
    g = join("Prongs", other([body("up", [(762, 10, 183), (762, 52, 181), (770, 10, 192), (770, 48, 191), (850, 10, 192), (850, 48, 191), (850, 10, 183), (850, 54, 181)]),
                              body("lo", [(757, 10, 176), (757, 53, 174), (757, 10, 168), (766, 50, 164), (850, 10, 176), (850, 55, 174), (850, 10, 164), (850, 52, 164)]),
                              plain(box("lit", 768, 850, 12, 48, 175, 184, "dark"))]), 0.018)
    pivot(g, P(850, 0, 178))
    bpy.context.view_layer.update()
    child(g, ob)
    return ob


def wing():
    """The sloping side deck, hung with ice."""
    ob = body("deck", [(604, 104, 57), (1118, 104, 63), (649, 212, 8), (1016, 212, 6), (649, 212, -4), (1016, 212, -6), (612, 104, 42), (1110, 104, 46)])
    ob = join("Wing_R", [ob] + row(31, (655, 210, -3), (1008, 210, -5), 10, 30), BEV)
    pivot(ob, P(860, 108, 52))
    return ob


def tail_top():
    ob = body("tailU", [(1500, 14, 86), (1500, 56, 83), (1490, 72, 55), (1490, 14, 55), (1301, 82, 30), (1301, 14, 32), (1128, 98, 28), (1128, 14, 34), (1128, 14, 96), (1128, 80, 94)])
    ob = join("TailU_R", [ob] + row(41, (1320, 80, 33), (1480, 72, 54), 3, 16), BEV)
    pivot(ob, P(1140, 60, 60))
    return ob


def leg(name, s, u, h, down):
    obs = [box("strut", s - 13, s + 13, u - 9, u + 9, h - down + 10, h + 4, "dark"), plain(box("rod", s - 7, s + 7, u + 8, u + 13, h - down + 14, h - 8, "steel")),
           body("foot", [(s + a * d, u + b * w, z) for a in (-1, 1) for b in (-1, 1) for d, w, z in ((16, 12, h - down + 14), (30, 19, h - down + 6), (30, 19, h - down))], "steel")]
    ob = join(name, obs, 0.014)
    pivot(ob, P(s, u, h))
    ob.location = P(s, u, h + down)
    return ob


def build():
    sp.start()
    hull = join("Hull", middle() + machinery(), 0.024)
    parts = [bow_top(), bow_keel(), wing(), tail_top()]
    # the light in the splits, seen when the slabs part
    join("VentGlow", [plain(box("slat_g", 40, 552, 0, 44, 17, 24, "glow", True)), plain(body("slat_h", [(60, 38, -20), (60, 8, -100), (552, 60, -36), (552, 60, -84), (552, 0, -84), (60, 0, -20)], "glow", True))], 0.001)
    b = sp.bell("Bell_R", [(u, -h) for u, h in sp.octagon(43, 77, 13, 47, 10)], 1440, 1486)
    bridge()
    for o in parts + [b, leg("LegF_R", 470, 34, -106, 106), leg("LegB_R", 940, 110, -72, 142)]:
        sp.mirror_tree(o)
    sp.root("Rhime")
    return hull


VIEWS = {"top": ((0, 0, 1), (1, 0, 0), 1.0, (1540, 460), (770, 230)), "left": ((1, 0, 0), (0, 0, 1), 1.0, (1540, 440), (770, 220)),
         "bottom": ((0, 0, -1), (-1, 0, 0), 1.0, (1540, 460), (770, 230)), "front": ((0, 1, 0), (0, 0, 1), 1.0, (460, 420), (230, 210)), "back": ((0, -1, 0), (0, 0, 1), 1.0, (460, 420), (230, 210))}


def persp(out, name, v, paint=False):
    import build_vael as bv
    k = 1800 / 2106
    bv.persp(out, name, [*v[:4], v[4] * k, v[5] * k, v[6] * k], paint, (1800, 932))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "rhime.blend"))
    if "--look" in args:
        out = args[args.index("--look") + 1]
        for o in bpy.context.scene.objects:
            o.hide_render = o.name.startswith("VentGlow")
        sp.look(out, VIEWS)
        if os.path.exists(CAM_FILE):
            persp(out, "sheet", [float(x) for x in open(CAM_FILE).read().split()])
