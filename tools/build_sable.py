# House Sable's ship, rebuilt with moving parts from its sheet (art/concept/houses/v2/06_sable.png, one painted view), the
# way Karst's was (build_karst.py): the painting's camera fitted on 18 corners (at most 5 px out of 2688), the rest read
# off it. A windowless tower that flies standing: four pillars with a cross of slots between them.
#   blender -b --factory-startup --python tools/build_sable.py -- [--look <dir>]
# writes art/ship/houses/sable/v2/sable.blend.
# Corners are (y, u, h) in hundredths of a metre: y ahead of the middle, u to starboard, h up from the feet. The corner
# toward the viewer in the painting is taken as the starboard bow, so the lit slot is the one ahead (and astern).
import bpy, math, os, random, sys
from mathutils import Vector

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import ship_parts as sp
from ship_parts import hull, cut, join, pivot

ROOT = os.path.dirname(TOOLS)
ART = os.path.join(ROOT, "art", "ship", "houses", "sable", "v2")
K, S0, Z0 = 0.01, 0.0, -700.0
sp.setup(K, S0, Z0)
CAM = dict(f=2473.0727, at=(1627.5681, 2181.5052, 512.4162), rot=(0.7117, 1.7203, -1.8043), size=(2688, 1512), h0=700.0)
# the tower's half width at each height, off the painting
LEVELS = [(0, 103), (292, 133), (353, 152), (863, 134), (902, 119), (1207, 98)]
SLOT = 23.0                                 # half a slot


def child(o, parent):
    bpy.context.view_layer.update()
    sp.child(o, parent)


def P(y, u, h):
    return sp.P(-y, u, -h)


def half(h):
    for (h0, w0), (h1, w1) in zip(LEVELS[:-1], LEVELS[1:]):
        if h <= h1:
            break
    return w0 + (w1 - w0) * (h - h0) / (h1 - h0)


def B(pts, mat="tan", plain=False):
    o = hull("b", [P(*p) for p in pts], mat)
    if plain:
        o["plain"] = 1
    return o


def lining(o):
    """The faces toward the core: dark works."""
    o.data.materials.append(sp.role("dark"))
    for p in o.data.polygons:
        c = p.center
        if abs(p.normal.z) < 0.3 and p.normal.x * c.x * 1.0 < 0.01 and (abs(p.normal.x) > 0.6 and p.normal.x < 0 or abs(p.normal.y) > 0.6 and p.normal.y * c.y < 0):
            p.material_index = len(o.data.materials) - 1
    return o


def block(f, levels, mat="tan", a=SLOT, grow=0.0):
    """A quarter of the tower between these heights; f 1 the bow pillar, -1 the stern one."""
    pts = []
    for h in levels:
        w = half(h) + grow
        pts += [(f * y, u, h) for y in (a, w) for u in (a, w)]
    return B(pts, mat)


def notch(o, f):
    """The long chevron-topped panel let into the pillar's corner, the ridge standing back in it."""
    e, d = 34.0, 8.0
    for swap in (False, True):
        pts = []
        for back, h in ((e, 640), (e, 446), (-9, 431), (-9, 680)):
            w = half(h)
            for x in (w - d, w + 12):
                a, b = (w - back, x) if not swap else (x, w - back)
                pts.append((f * a, b, h))
        cut(o, B(pts, "tan"))
    return o


def pillar(f, n):
    up = block(f, (903, 1207))
    mid = notch(block(f, (293.5, 353, 863, 901)), f)
    obs = [lining(up), lining(mid)]
    # the crown's platform, stepped in
    w = half(1207)
    obs.append(B([(f * y, u, h) for h, e in ((1206, 7), (1213, 9)) for y in (SLOT + e, w - e) for u in (SLOT + e, w - e)], "steel"))
    # rails up the slot's walls, both sides of the corner
    for h0, h1 in ((300, 860), (905, 1190)):
        for a in (0, 1):
            pts = []
            for h in (h0, h1):
                w = half(h) - 16
                for x in (w - 6, w):
                    for y in (SLOT - 5, SLOT + 2):
                        pts.append((f * x, y, h) if a else (f * y, x, h))
            obs.append(B(pts, "dark", True))
    ob = join("Pil%s_R" % n, obs, 0.028)
    pivot(ob, P(f * 70, 70, 700))
    return ob


def foot(f, n, parent):
    o = lining(block(f, (0, 291)))
    lip = B([(f * y, u, h) for h in (284, 291.5) for w in (half(h) + 1.8,) for y in (SLOT, w) for u in (SLOT, w)])
    ob = join("Foot%s_R" % n, [o, lining(lip)], 0.026)
    pivot(ob, P(f * 108, 108, 292))
    child(ob, parent)
    return ob


# the crown: (across, back, height, foot half width) on the pillar's top, 0..1 across it from the slot
SPIRES = {"F": [(0.62, 0.62, 193, 4.6), (0.80, 0.40, 92, 3.2), (0.42, 0.85, 78, 2.6), (0.88, 0.80, 66, 3.0), (0.30, 0.48, 52, 2.4), (0.55, 0.28, 38, 2.6), (0.74, 0.90, 44, 2.4), (0.93, 0.18, 30, 2.4), (0.16, 0.80, 34, 2.2)],
          "B": [(0.58, 0.55, 138, 4.4), (0.84, 0.70, 84, 3.0), (0.28, 0.80, 70, 2.6), (0.76, 0.24, 48, 2.6), (0.38, 0.30, 40, 2.4), (0.92, 0.42, 34, 2.4), (0.55, 0.92, 52, 2.6), (0.14, 0.50, 30, 2.2)]}


def spires(f, n, parent):
    rnd = random.Random(7 if f > 0 else 11)
    w = half(1207)
    a, b = SLOT + 8, w - 8
    obs = []

    def spike(y, u, h, r, base=1212.0):
        k = r * 0.42
        obs.append(B([(f * (y + i), u + j, z) for z, q in ((base - 3, r), (base + h * 0.30, r * 0.72)) for i in (-q, q) for j in (-q, q)], "dark", True))
        obs.append(B([(f * (y + i), u + j, base + h * 0.28) for i in (-k * 1.5, k * 1.5) for j in (-k * 1.5, k * 1.5)] + [(f * y, u, base + h)], "steel", True))
        if h > 60:                      # a thinner mast beside it, joined at the shoulder
            obs.append(B([(f * (y + r + i), u + j, z) for z in (base + h * 0.10, base + h * 0.46) for i in (-1, 1) for j in (-1, 1)], "dark", True))
    for x, y, h, r in SPIRES[n]:
        spike(a + (b - a) * y, a + (b - a) * x, h - 5.5, r)
    for i in range(9):                  # the clutter at their feet
        y, u, h, r = a + (b - a) * rnd.random(), a + (b - a) * rnd.random(), rnd.uniform(7, 24), rnd.uniform(3, 6)
        obs.append(B([(f * (y + p * r * q), u + s * r * q, z) for z, q in ((1210, 1), (1212 + h, 0.55)) for p in (-1, 1) for s in (-1, 1)], "dark", True))
    ob = join("Spire%s_R" % n, obs, 0.01)
    pivot(ob, P(f * 60, 60, 1210))
    child(ob, parent)
    return ob


def lance(parent):
    """The bow pillars' guns: a blade standing in the corner panel."""
    w = half(540) - 8
    o = B([(w + a, w + b, h) for h in (466, 612) for a, b in ((-22, -22), (4, -5), (-5, 4), (5.5, 5.5))] + [(w - 10, w - 10, 634), (w - 10, w - 10, 448)], "steel")
    m = B([(w + a, w + a + b, h) for h in (520, 560) for a in (-8, 9) for b in (-3, 3)], "dark", True)
    ob = join("Lance_R", [o, m], 0.012)
    pivot(ob, P(w - 10, w - 10, 540))
    child(ob, parent)
    return ob


def bell(parent):
    o = [(60, -72), (96, -72), (102, -78), (102, -122), (96, -128), (60, -128), (54, -122), (54, -78)]
    ob = sp.bell("Bell_R", o, 106, 146)
    child(ob, parent)
    return ob


def core():
    """The cross of dark works in the slots, its ends the lit strips."""
    obs = []
    for h0, h1 in ((14, 290), (290, 353), (353, 863), (863, 902), (902, 1192)):
        a = []
        b = []
        for h in (h0, h1):
            w = half(h) - 17
            a += [(y, u, h) for y in (-w, w) for u in (-15, 15)]
            b += [(y, u, h) for y in (-15, 15) for u in (-w, w)]
        obs += [B(a, "dark", True), B(b, "dark", True)]
    for h0, h1 in ((20, 284), (360, 610), (616, 858), (908, 1180)):        # ribs standing in the slots beside the strips
        for q in (1, -1):
            for k in (1, -1):
                for swap in (False, True):
                    pts = []
                    for h in (h0, h1):
                        w = half(h) - 13
                        for x in (w - 14, w):
                            for y in (11, 15):
                                pts.append((q * x, k * y, h) if not swap else (k * y, q * x, h))
                    obs.append(B(pts, "steel", True))
    obs.append(B([(y, u, h) for h in (1185, 1200) for y in (-52, 52) for u in (-52, 52)], "dark", True))
    return join("Hull", obs, 0.0)


def heart():
    """What the pillars hide: a long violet crystal, seen when they part."""
    o = B([(30 * math.sin(a) * q, 30 * math.cos(a) * q, h) for h, q in ((90, 0.15), (330, 1.0), (840, 1.15), (1190, 0.1)) for a in (math.tau * i / 6 for i in range(6))], "glow")
    ob = join("Heart", [o], 0.02)
    pivot(ob, P(0, 0, 620))
    return ob


def vent():
    """The side slots' light: thin lit strips over the dark ones, starboard."""
    obs = []
    for h0, h1 in ((20, 288), (295, 351), (356, 860), (866, 900), (905, 1188)):
        pts = []
        for h in (h0, h1):
            w = half(h) - 17
            pts += [(y, x, h) for y in (-8, 8) for x in (w - 3, w + 1)]
        obs.append(B(pts, "glow", True))
    ob = join("VentGlow_R", obs, 0.0)
    pivot(ob, P(0, 100, 600))
    return ob


def build():
    sp.start()
    core()
    heart()
    f, b = pillar(1, "F"), pillar(-1, "B")
    foot(1, "F", f)
    fb = foot(-1, "B", b)
    spires(1, "F", f)
    spires(-1, "B", b)
    lance(f)
    bell(fb)
    v = vent()
    bpy.context.view_layer.update()
    for o in (f, b, v):
        sp.mirror_tree(o)
    sp.root("Sable")


if __name__ == "__main__":
    ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "sable.blend"))
    if "--look" in ARGS:
        import sheet_look
        sheet_look.look(ARGS[ARGS.index("--look") + 1], CAM, S0, K, hide=("Leg", "VentGlow"))
