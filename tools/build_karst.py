# House Karst's ship, rebuilt with moving parts from its sheet (art/concept/houses/v2/04_karst.png, one painted view of
# the ship), the way the seven were (tools/ship_parts.py).
#   blender -b --factory-startup --python tools/build_karst.py -- [--look <dir>]
# writes art/ship/houses/karst/v2/karst.blend.
# The painting's camera was worked out first (CAM: a least-squares fit on 25 of its corners and their mirror images, at
# most 7 px out of 2688), so places are read off the painting: corners are (s, u, h) in hundredths of a metre: s back from
# the prow, u out from the centre line, h up. `--look` renders through that same camera, to lay over the painting
# (tools/sheet_over.py), and from four sides.
import bpy, math, os, sys
from mathutils import Matrix, Vector

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import ship_parts as sp
from ship_parts import hull, cut, join, pivot, mirror_body

ROOT = os.path.dirname(TOOLS)
ART = os.path.join(ROOT, "art", "ship", "houses", "karst", "v2")
K, S0, Z0 = 0.01, 750.0, -256.0
sp.setup(K, S0, Z0)
CAM = dict(f=2839.52, at=(658.505, 1251.098, 496.149), rot=(0.7979, 2.072, -1.6721), size=(2688, 1512), h0=256.0)


def P(s, u, h):
    return sp.P(s, u, -h)


def B(pts, mat="tan", plain=False, name="b"):
    o = hull(name, [P(*p) for p in pts], mat)
    if plain:
        o["plain"] = 1
    return o


def box(s0, s1, u0, u1, h0, h1, mat="dark", e=0.0, plain=True):
    """A block, its top drawn in by e."""
    return B([(s, u, h0) for s in (s0, s1) for u in (u0, u1)] + [(s, u, h1) for s in (s0 + e, s1 - e) for u in (u0 + e, u1 - e)], mat, plain)


def bar(outline, s0, s1, mat="tan", plain=False):
    """One cross-section (u, h) drawn out from s0 to s1."""
    return B([(s, u, h) for u, h in outline for s in (s0, s1)], mat, plain)


up_out = lambda h: 35.1 + (300.7 - h) * 0.229        # the prow slabs' leaning faces, off the painting
up_in = lambda h: 13.0 + (300.7 - h) * 0.09
lo_out = lambda h: 55.2 - (202.9 - h) * 0.421


def lining(o, d, k=0.6):
    """The faces looking along d, inside the ship: dark works, not armour (and less of the picture spent on them)."""
    o.data.materials.append(sp.role("dark"))
    for p in o.data.polygons:
        if p.normal.dot(Vector(d)) > k:
            p.material_index = len(o.data.materials) - 1
    return o


def slab(poly, out, inn, mat="tan"):
    return lining(B([(s, f(h), h) for s, h in poly for f in (out, inn)], mat), (-1, 0, 0))


def upper():
    """The prow's upper slab: five heavy plates, their feet at different heights."""
    a = slab([(0, 300), (208, 300), (214, 212), (0, 212)], up_out, up_in)
    cut(a, B([(s, u, h) for s in (-5, 13) for u in (23, 27.5) for h in (276, 306)], "black"))        # the slot in its face
    cut(a, B([(s, u, h) for s in (117, 154) for u, h in ((31.5, 306), (31.5, 290), (50, 306), (50, 290))], "dark"))   # the step in its edge
    b = slab([(210, 300), (296, 300), (314, 224), (274, 205), (216, 205)], up_out, up_in)
    c = slab([(299, 300), (378, 300), (402, 219), (317, 219)], up_out, up_in)
    d = slab([(381, 300), (499, 300), (518, 247), (398, 247)], up_out, up_in)
    d2 = slab([(398, 246), (478, 246), (485, 238), (481, 219), (405, 219)], up_out, up_in)
    e = slab([(502, 300), (640, 300), (697, 213), (540, 213), (521, 246)], up_out, up_in)
    obs = [a, b, c, d, d2, e]
    # the deckhouse on its back, its nose sloped, three fins at its foot
    dh = B([(454, 9, 299), (454, 31, 299), (424, 12, 299), (640, 9, 299), (640, 31, 299), (462, 11, 330), (462, 26, 330), (640, 11, 332), (640, 26, 332)])
    obs.append(dh)
    for s in (560, 575, 590):
        obs.append(B([(s - 2.5, 27, 300), (s + 2.5, 27, 300), (s - 2.5, 35, 300), (s + 2.5, 35, 300), (s - 2.5, 27, 313), (s + 2.5, 27, 313), (s - 2.5, 30, 313), (s + 2.5, 30, 313)], "steel", True))
    ob = join("Upper_R", obs, 0.02)
    pivot(ob, P(380, 24, 250))
    return ob


def lower():
    """The lower slab, leaning the other way, and its two loose plates."""
    ins = lambda h: 18.0
    a = slab([(0, 203), (108, 198), (118, 190), (187, 188), (187, 146), (0, 161)], lo_out, ins)
    b = slab([(190, 196), (331, 187), (331, 135), (190, 146)], lo_out, ins)
    c = slab([(334, 187), (488, 184), (440, 127), (334, 135)], lo_out, ins)
    d = slab([(556, 179), (717, 176), (653, 93), (553, 118)], lambda h: 46 - (178 - h) * 0.42, lambda h: 4)
    e = slab([(486, 150), (552, 148), (552, 112), (460, 122)], lambda h: 34 - (150 - h) * 0.42, lambda h: 4)
    ob = join("Lower_R", [a, b, c, d, e], 0.02)
    pivot(ob, P(380, 30, 180))
    return ob


# the two collars amidships: (front, back, how far out the lip goes, its top, the back's height)
COL = {"A": (650, 838, 111, 260, 339), "B": (905, 1050, 99, 250, 330)}


def cowl(k):
    """A collar's roof: one thick sloped plate with a blunt lip, standing proud of the works inside."""
    s0, s1, u, h, t = COL[k]
    roof = B([(s, a, b) for s in (s0, s1) for a, b in ((17, t), (u, h), (u, h - 19), (u - 12, h - 19), (12, t - 12), (12, t))])
    lining(roof, (0, 0, -1), 0.3)
    ob = join("Cowl%s_R" % k, [roof], 0.025)
    pivot(ob, P((s0 + s1) / 2, 14, t - 6))
    return ob


def ribs(line, s, n, wide, tall, mat="steel"):
    """Teeth along a line (u, h) on a face looking forward at s."""
    (u0, h0), (u1, h1) = line
    d = Vector((u1 - u0, h1 - h0))
    d.normalize()
    q = Vector((-d.y, d.x))
    out = []
    for i in range(n):
        k = (i + 0.5) / n
        c = Vector((u0 + (u1 - u0) * k, h0 + (h1 - h0) * k))
        t = tall * (1.0 if i % 3 else 0.6)
        pts = [c + d * a + q * b for a in (-wide / 2, wide / 2) for b in (-t / 2, t / 2)]
        out.append(B([(s - 4, p.x, p.y) for p in pts] + [(s + 2, p.x, p.y) for p in pts], mat, True))
    return out


def collar(k):
    """What the roof covers: the dark works, the furnace slot along the side, the keel half under it."""
    s0, s1, u, h, t = COL[k]
    lip = h - 60                    # the lower half's own lip
    f = s0 + 9
    obs = [bar([(0, t), (15, t), (u - 11, h - 14), (u - 14, h - 24), (0, h - 24)], f, s1 - 3, "dark", True),
           box(f + 4, s1 - 4, 0, u - 34, lip - 2, h - 20, "dark", 0)]
    # the furnace's roof and mouth, glowing (painted)
    if k == "A":
        obs.append(B([(s, a, b) for s in (s0 + 22, s1 - 20) for a, b in ((u - 34, h - 24), (u - 34, lip), (u - 22, h - 24))], "black", True))
        for s in range(int(s0) + 40, int(s1) - 30, 26):
            obs.append(B([(s + a, x, y) for a in (0, 5) for x, y in ((u - 30, h - 24), (u - 13, h - 24), (u - 30, lip))], "dark", True))
    low = [(u, lip), (u, lip - 18), (46 if k == "A" else 42, 92 if k == "A" else 104)]
    keel = [(0, low[2][1]), low[2], low[1], low[0], (0, lip)]
    kl = bar(keel, s0 - 4 if k == "A" else s0, s1, "tan")
    c = (40, 150)
    ins = [(c[0] + (a - c[0]) * 0.82, c[1] + (b - c[1]) * 0.80) for a, b in keel if a] + [(6, 104 if k == "A" else 114), (6, lip - 8)]
    cut(kl, bar(ins, s0 - 12, s0 + 9, "dark"))
    obs.append(kl)
    obs += ribs(((24, t - 14), (u - 16, h - 9)), f, 9 if k == "A" else 6, 7, 17)
    obs += ribs(((u - 12, lip - 24), (50, 106 if k == "A" else 116)), s0 + 7, 8 if k == "A" else 5, 6.5, 16)
    obs += ribs(((30, h - 14), (u - 24, h - 14)), f, 5, 7, 9)
    return obs


def stack():
    """A smokestack: four leaning faces on a flared foot, a buttress leaning on it, its mouth lit from inside."""
    foot = B([(s, u, 324) for s in (812, 918) for u in (4, 60)] + [(s, u, 352) for s in (820, 896) for u in (9, 52)])
    low = B([(s, u, 350) for s in (821, 894) for u in (10, 51)] + [(s, u, 404) for s in (825, 887) for u in (13, 49)])
    but = B([(884, 36, 372), (884, 46, 372), (908, 32, 330), (908, 50, 330), (948, 32, 318), (948, 50, 318), (948, 34, 322), (948, 48, 322), (898, 35, 374), (898, 47, 374)])
    return [foot, low, but]


def stack_top():
    a = B([(s, u, 398) for s in (826, 885) for u in (14.5, 47.5)] + [(s, u, 440) for s in (829, 879) for u in (16.5, 45)])
    b = B([(s, u, 441) for s in (827.5, 880.5) for u in (15.5, 46)] + [(s, u, 457) for s in (829, 879) for u in (16.5, 45)])
    m = lambda e: [(s, u) for s in (835 + e, 873 - e) for u in (22 + e, 39.5 - e)]
    cut(b, B([(s, u, 447) for s, u in m(2)] + [(s, u, 462) for s, u in m(0)], "black"))
    core = B([(s, u, h) for s, u in m(4) for h in (444, 448.5)], "glow", True)
    neck = B([(s, u, h) for s in (832, 880) for u in (19, 43) for h in (352, 401)], "dark", True)   # seen when it rises
    ob = join("Stack_R", [a, b, core, neck], 0.018)
    pivot(ob, P(854, 31, 400))
    return ob


def fin():
    r0, r1 = (995, 58, 150), (1096, 62, 150)
    t0, t1 = (1062, 150, 78), (1122, 156, 96)
    n = Vector((0, 0.62, 0.78))
    pts = []
    for (s, u, h), w in ((r0, 7), (r1, 7), (t0, 4), (t1, 4)):
        pts += [(s, u + n.y * k * w * 0.6, h + n.z * k * w) for k in (-1, 1)]
    ob = join("Fin_R", [B(pts)], 0.018)
    pivot(ob, P(1045, 60, 150))
    return ob


def bell():
    o = [(38, -230), (72, -230), (77, -235), (77, -258), (72, -263), (38, -263), (33, -258), (33, -235)]
    ob = sp.bell("Bell_R", o, 1462, 1494)
    return ob


def gun():
    """The great gun between the slabs: a square barrel in a collar."""
    a = B([(s, k * u, h) for s in (30, 330) for k in (1, -1) for u, h in ((7, 236), (7, 264), (3, 268), (3, 232))], "dark")
    b = B([(s, k * u, h) for s in (22, 52) for k in (1, -1) for u, h in ((9.5, 234), (9.5, 266), (5, 270), (5, 230))], "steel")
    cut(b, B([(s, u, h) for s in (10, 40) for u in (-4.5, 4.5) for h in (239, 261)], "black"))
    ob = join("Gun", [a, b], 0.012)
    pivot(ob, P(180, 0, 250))
    return ob


def leg(name, s, u, top, foot):
    st = B([(s + a, u + b, h) for h in (foot + 14, top) for a in (-9, 9) for b in (-6, 6)], "dark", True)
    pi = B([(s + a, u + b, h) for h in (foot + 5, foot + 16) for a in (-6, 6) for b in (-4, 4)], "steel", True)
    ft = B([(s + a * k, u + b * k, h) for h, k in ((foot + 7, 0.7), (foot, 1.0)) for a in (-20, 20) for b in (-12, 12)], "dark")
    o = join(name, [st, pi, ft], 0.012)
    pivot(o, P(s, u, top))
    o.location = P(s, u, top + LIFT)
    return o


LIFT = 52.0


def booms():
    """The stern: two long tapering prongs over two shorter ones, the engines between them."""
    top = B([(1042, 28, 262), (1042, 100, 251), (1042, 80, 325), (1042, 28, 325), (1500, 80, 328), (1494, 34, 328), (1500, 100, 298), (1494, 34, 288), (1500, 94, 292)])
    low = B([(1042, 24, 200), (1042, 98, 196), (1042, 92, 176), (1042, 46, 128), (1042, 24, 128), (1468, 30, 226), (1468, 98, 226), (1482, 92, 200), (1482, 34, 192), (1476, 60, 190)])
    inn = B([(s, u, h) for s in (1040, 1466) for u in (34, 84) for h in (212, 292)], "dark", True)
    lining(top, (0, 0, -1), 0.7), lining(top, (-1, 0, 0)), lining(low, (0, 0, 1), 0.7), lining(low, (-1, 0, 0))
    obs = [top, low, inn]
    for a, b, h in ((1070, 1300, 222), (1110, 1440, 236), (1200, 1455, 250), (1160, 1380, 262)):      # rails along the gap
        obs.append(box(a, b, 80, 88, h, h + 6, "steel", 1.0, True))
    for s in (1150, 1262, 1290, 1400):
        obs.append(box(s, s + 9, 80, 90, 214, 268, "dark", 0, True))
    # deckhouses at the prongs' roots
    obs.append(B([(1046, 20, 324), (1046, 72, 324), (1190, 34, 324), (1190, 72, 324), (1046, 24, 346), (1046, 62, 346), (1150, 36, 344), (1150, 62, 344)]))
    obs.append(B([(1046, 8, 324), (1046, 44, 324), (1130, 8, 324), (1130, 44, 324), (1046, 10, 362), (1046, 38, 362), (1096, 10, 360), (1096, 38, 360)]))
    return obs


def spine():
    """The ridges along the back between the stacks, and down over the prow's deckhouses."""
    obs = [B([(602, 3, 332), (602, 26, 332), (860, 3, 336), (860, 30, 336), (636, 5, 361), (636, 21, 361), (860, 5, 366), (860, 22, 366)]),
           B([(850, 0, 324), (850, 34, 324), (1050, 0, 324), (1050, 34, 324), (850, 0, 372), (850, 16, 372), (1010, 0, 370), (1010, 16, 370)]),
           B([(470, 0, 296), (470, 8, 296), (640, 0, 296), (640, 8, 296), (500, 0, 322), (500, 7, 322), (640, 0, 340), (640, 7, 340)], "dark")]
    for s in (716, 734):
        obs.append(B([(s + a, u, h) for a in (0, 6) for u, h in ((21, 356), (36, 338), (22, 338))], "steel", True))
    return obs


def core():
    """The dark works between the prow's slabs."""
    obs = [box(20, 652, 0, 11, 168, 286, "dark"),                       # the keel plate between the halves
           box(16, 385, 0, 42, 196, 216, "dark"),                       # the belt behind the long gap
           box(385, 655, 0, 37, 170, 236, "dark"),                      # deeper by the furnace
           B([(s, u, h) for s in (385, 655) for u, h in ((0, 172), (36, 172), (12, 118), (0, 118))], "dark", True)]
    # the furnace wall: a frame round a lit hearth
    obs.append(box(392, 462, 36, 42, 192, 214, "black", 1.5, True))
    obs.append(box(476, 536, 30, 45, 188, 222, "dark", 1.5, True))
    for i in range(5):                                                  # the bars in the notch
        s = 486 + i * 8
        obs.append(B([(s + a, u, h) for a in (0, 4) for u, h in ((37, 248), (44, 248), (40, 220), (48, 220))], "steel", True))
    for s in (404, 420, 436, 452):                                      # braces over the lower slab's back
        obs.append(box(s, s + 4, 36, 49, 183, 189, "steel", 0, True))
    # blocks along the gap, irregular
    x = 24
    for i, (w, g) in enumerate(((16, 8), (30, 5), (9, 6), (22, 12), (12, 4), (38, 7), (10, 5), (26, 9), (14, 6), (30, 8), (18, 7))):
        if x + w < 384:
            obs.append(box(x, x + w, 40, 45 + 3 * (i % 2), 198 - x * 0.03, 214 - 2 * (i % 3) - x * 0.02, "steel" if i % 3 else "dark", 1.0, True))
        x += w + g
    for s0, s1 in ((560, 600), (606, 616), (622, 660)):
        obs.append(box(s0, s1, 34, 44, 184, 210, "steel" if s1 - s0 < 20 else "dark", 1.5, True))
    # the front between the slabs: stepped frames round the gun, pipes up its sides
    obs.append(box(14, 30, 0, 20, 176, 226, "dark", 0, True))
    for u in (10.5, 14.5, 18.5):
        obs.append(B([(s, u + e, h) for s in (9, 16) for e in (0, 2) for h in (166 + u, 232 - u * 0.6)], "steel", True))
    # pipework and boxes along the top of the gap
    for s0, s1, h in ((40, 66, 291), (72, 108, 289), (116, 130, 292), (150, 236, 288), (244, 262, 292), (280, 372, 288), (380, 410, 291)):
        obs.append(box(s0, s1, 0, 10, 284, h, "steel" if s1 - s0 < 40 else "dark", 1.0, True))
    # keel blocks under the prow and the stern
    obs.append(B([(330, 0, 136), (330, 24, 136), (372, 0, 110), (372, 20, 110), (536, 0, 104), (536, 18, 104), (560, 0, 136), (560, 26, 136)]))
    obs.append(B([(846, 0, 120), (846, 46, 120), (905, 0, 52), (905, 24, 52), (1026, 0, 60), (1026, 26, 60), (1072, 0, 120), (1072, 46, 120)]))
    obs.append(box(846, 906, 0, 78, 150, 236, "dark"))                  # between the collars
    obs.append(bar([(0, 326), (18, 326), (84, 262), (84, 236), (0, 236)], 844, 907, "dark", True))
    for i in range(6):
        obs.append(B([(s, 24 + i * 10 + a, 325 - (i * 10 + a) * 0.95 + b) for s in (868 + 9 * (i % 2), 894) for a in (0, 6) for b in (-6, 3)], "steel", True))
    return obs


def vent():
    """The furnace seen when the prow opens: a lit wall behind each slab."""
    a = B([(s, u, h) for s in (30, 640) for u, h in ((12, 282), (12.6, 282), (36, 220), (36.6, 220))], "glow", True)
    b = B([(s, u, h) for s in (30, 470) for u, h in ((42.4, 197), (43, 197), (30, 172), (30.6, 172))], "glow", True)
    ob = join("VentGlow_R", [a, b], 0.0)
    pivot(ob, P(330, 30, 220))
    return ob


def centre():
    obs = core() + spine() + booms() + collar("A") + collar("B") + stack()
    return join("Hull", obs + [mirror_body(o) for o in obs], 0.02)


def build():
    sp.start()
    centre()
    gun()
    right = [upper(), lower(), cowl("A"), cowl("B"), stack_top(), fin(), bell(), vent(), leg("LegF_R", 250, 30, 146, 84), leg("LegB_R", 985, 30, 100, 34)]
    bpy.context.view_layer.update()
    for o in right:
        sp.mirror_tree(o)
    sp.root("Karst")


if __name__ == "__main__":
    ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "karst.blend"))
    if "--look" in ARGS:
        import sheet_look
        sheet_look.look(ARGS[ARGS.index("--look") + 1], CAM, S0, K, hide=("Leg", "VentGlow"))
