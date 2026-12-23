# The capital station, v2 (the user, 2026-12-22: "the space stations also need to be smaller, and have better proper
# models redone"; the ships' direction, 2026-12-21: "jodorowsky and villeneuve dune aesthetic, a more brutalist,
# otherworldly vibe"). Replaces station() in build_stations.py (v1, a stepped pagoda hub with a flat ring of box arms,
# retired in art/stations/retired_v1/).
#
# Shape: a harbour. A thick battered crescent wall (260 degrees) round a docking basin, open toward the game's forward
# (-Z), with ten deep hangar slots in its inner face; one plain monolith rising from the back of the wall and leaning
# over the basin, a hanging keel under it; blunt prows at the horns with beacon masts; a floating dock hub in the
# basin on bridges, with a berthing fork; dense small things (radiator fins under the wall, vents, pipes, masts, rows
# of lit windows) against huge plain masses.
#
# Colour, two layers:
# - UV1 (UVMap): the house role palette (build_stations.py: assets/models/stations/palettes/<house>.png, 4x4 swatches,
#   256 px). Every part samples ONE texel of its role's swatch, so a house's palette sets the flat colours and
#   Lanes._house_mat keeps working as before (it swaps the palette pair on a copy of this material).
# - UV2: station_detail.png, one greyscale map shared by every house (AO, panel seams, sand streaks, worn edges),
#   multiplied over the palette by the material's detail layer (assets/models/stations/station_mat.tres, set as the
#   glb's external material in station.glb.import). Baked here with Cycles from the model itself.
#
# Size kept from v1: 44 m across (the game keeps ships outside a 22.5 m rim, x STATION_SCALE). Centred on its origin,
# the flight plane through the middle of the wall. Exported Y-up; the basin opens toward Godot -Z.
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P tools/build_capital_station.py
import bpy, bmesh, math, os, random, struct, sys, zlib, json
import numpy as np
from mathutils import Vector, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "stations")
PAL = os.path.join(OUT, "palettes")
ART = os.path.join(ROOT, "art", "stations")
NAME = "station"
DETAIL = 1024  # px, the shared detail map
TEX, GRID = 256, 4
SW = TEX // GRID
ROLES = ["base", "base2", "accent", "trim", "dark", "glow", "window", "ground", "special"]
PLATE_TEXEL = (40, 30)  # inside every swatch, clear of v1's painted panel lines (x % 16, y % 21)

rnd = random.Random(11)
_parts = []  # (object, role, closed, wanted normal or None)


# ---------------------------------------------------------------- palette texels

def find_window_texel():
    """A window-swatch texel lit in every house's _emit.png (and its four neighbours), so window parts glow."""
    idx = ROLES.index("window")
    sx, sy = idx % GRID, idx // GRID
    ok = np.ones((SW, SW), bool)
    for f in sorted(os.listdir(PAL)):
        if not f.endswith("_emit.png"):
            continue
        im = bpy.data.images.load(os.path.join(PAL, f))
        px = np.array(im.pixels[:], np.float32).reshape(TEX, TEX, 4)[::-1]  # rows top to bottom
        sw = px[sy * SW:(sy + 1) * SW, sx * SW:(sx + 1) * SW, :3].sum(axis=2) > 0.6
        lit = sw.copy()
        lit[1:, :] &= sw[:-1, :]
        lit[:-1, :] &= sw[1:, :]
        lit[:, 1:] &= sw[:, :-1]
        lit[:, :-1] &= sw[:, 1:]
        ok &= lit
        bpy.data.images.remove(im)
    ys, xs = np.nonzero(ok)
    assert len(xs), "no window texel lit in every palette"
    k = int(np.argmin((xs - 32) ** 2 + (ys - 32) ** 2))
    return int(xs[k]), int(ys[k])


WINDOW_TEXEL = None


def role_uv(role):
    idx = ROLES.index(role)
    sx, sy = idx % GRID, idx // GRID
    x, y = WINDOW_TEXEL if role == "window" else PLATE_TEXEL
    return ((sx * SW + x + 0.5) / TEX, 1.0 - (sy * SW + y + 0.5) / TEX)


# ---------------------------------------------------------------- geometry

def obj(name, bm, role, closed=True, normal=None):
    me = bpy.data.meshes.new(name)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    _parts.append((ob, role, closed, normal))
    return ob


def loft(role, sections, name="loft", cap=True):
    """Closed solid through point rings (same count each, in order), capped at both ends."""
    bm = bmesh.new()
    rings = [[bm.verts.new(p) for p in s] for s in sections]
    n = len(sections[0])
    for a, b in zip(rings, rings[1:]):
        for j in range(n):
            k = (j + 1) % n
            bm.faces.new((a[j], a[k], b[k], b[j]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return obj(name, bm, role)


def P(r, z, a):
    return Vector((r * math.cos(a), r * math.sin(a), z))


def arc(role, sec, a0, a1, steps, name="arc"):
    """Section [(r, z)...] swept from angle a0 to a1 in straight facets."""
    secs = []
    for i in range(steps + 1):
        a = a0 + (a1 - a0) * i / steps
        secs.append([P(r, z, a) for r, z in sec])
    return loft(role, secs, name)


def obox(role, c, ax, ay, az, name="box"):
    """Box round centre c with half-axis vectors ax, ay, az."""
    c, ax, ay, az = Vector(c), Vector(ax), Vector(ay), Vector(az)
    lo = [c - ax - ay - az, c + ax - ay - az, c + ax + ay - az, c - ax + ay - az]
    return loft(role, [lo, [p + 2 * az for p in lo]], name)


def rbox(role, a, r, z, dr, dt, dz, name="rbox"):
    """Box at angle a, radius r, height z (centre), sized radially dr, tangentially dt, vertically dz."""
    rd = Vector((math.cos(a), math.sin(a), 0))
    td = Vector((-math.sin(a), math.cos(a), 0))
    return obox(role, P(r, z, a), rd * dr / 2, td * dt / 2, Vector((0, 0, dz / 2)), name)


def prism(role, c, r, z0, z1, seg=8, r1=None, phase=0.0, name="prism"):
    r1 = r if r1 is None else r1
    s0 = [Vector((c[0] + r * math.cos(2 * math.pi * i / seg + phase), c[1] + r * math.sin(2 * math.pi * i / seg + phase), z0)) for i in range(seg)]
    s1 = [Vector((c[0] + r1 * math.cos(2 * math.pi * i / seg + phase), c[1] + r1 * math.sin(2 * math.pi * i / seg + phase), z1)) for i in range(seg)]
    return loft(role, [s0, s1], name)


def rod(role, a, b, w, name="rod"):
    """Square rod w thick from a to b."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-3:
        side = d.cross(Vector((1, 0, 0)))
    side.normalize()
    up = side.cross(d).normalized()
    s0 = [a + (side * x + up * y) * w / 2 for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    return loft(role, [s0, [p + (b - a) for p in s0]], name)


def quad(role, c, u, v, n, name="quad"):
    """One face round c with half-axes u, v, facing n (a decal: windows, lights)."""
    c, u, v, n = Vector(c), Vector(u), Vector(v), Vector(n).normalized()
    if u.cross(v).dot(n) < 0:
        u = -u
    bm = bmesh.new()
    vs = [bm.verts.new(c + n * 0.03 + p) for p in (-u - v, u - v, u + v, -u + v)]
    bm.faces.new(vs)
    return obj(name, bm, role, closed=False, normal=n)


# ---------------------------------------------------------------- the station

DEG = math.pi / 180
OPEN = 100 * DEG               # the basin's mouth, centred on +Y (game forward)
A0 = math.pi / 2 + OPEN / 2    # wall runs from A0 round the back to A1
A1 = A0 + 2 * math.pi - OPEN
BACK = 1.5 * math.pi           # the monolith's place (-Y)
R_IN, R_MID, R_OUT = 13.0, 17.5, 22.0
# the wall's section: a battered lower mass, a deep recessed gallery (the row of lit windows) and a sloped upper mass
GAL_R = 20.9
WALL = [(R_MID, -7.0), (20.6, -7.0), (R_OUT, -4.0), (R_OUT, -1.6), (GAL_R, -1.6), (GAL_R, -0.4), (R_OUT, -0.4),
        (R_OUT, 0.6), (19.0, 5.5), (R_MID, 5.5)]


def wall():
    arc("base", WALL, A0, A1, 26, "wall")
    # house stripe round the lower face
    arc("accent", [(R_OUT - 0.05, -3.3), (R_OUT + 0.08, -3.3), (R_OUT + 0.08, -2.7), (R_OUT - 0.05, -2.7)], A0 + 1 * DEG, A1 - 1 * DEG, 26, "stripe")
    # windows: a dense row in the gallery's back, in runs with gaps
    n = 26
    for row, (z, R_W) in enumerate(((-1.0, GAL_R),)):
        a = A0 + 2 * DEG
        while a < A1 - 2 * DEG:
            run = rnd.randint(4, 14)
            for _ in range(run):
                if a > A1 - 2 * DEG:
                    break
                # sit on the facet (chord) between two of the wall's 26 steps
                k = int((a - A0) / (A1 - A0) * n)
                fa = A0 + (A1 - A0) * k / n
                fb = A0 + (A1 - A0) * (k + 1) / n
                t = (a - fa) / (fb - fa)
                p0, p1 = P(R_W, z, fa), P(R_W, z, fb)
                c = p0.lerp(p1, t)
                tang = (p1 - p0).normalized()
                nrm = tang.cross(Vector((0, 0, 1))) * -1
                if nrm.dot(c) < 0:
                    nrm = -nrm
                if rnd.random() > 0.15:
                    quad("window", c, tang * 0.22, Vector((0, 0, 0.16)), nrm, "win")
                a += 0.7 / R_W
            a += rnd.uniform(1.5, 4.0) / R_W
    # radiator fins hung under the wall, in banks
    a = A0 + 6 * DEG
    while a < A1 - 6 * DEG:
        if abs(((a - BACK + math.pi) % (2 * math.pi)) - math.pi) > 14 * DEG:  # not under the monolith
            for i in range(9):
                rbox("dark", a + i * 0.11 / 1.0 * DEG * 9, 19.0, -8.0, 2.8, 0.16, 2.2, "fin")
            a += 26 * DEG
        else:
            a += 6 * DEG
    # a vent strip and pipes along the top's inner edge
    arc("trim", [(R_MID + 0.35, 5.45), (R_MID + 0.85, 5.45), (R_MID + 0.85, 5.95), (R_MID + 0.35, 5.95)], A0 + 2 * DEG, A1 - 2 * DEG, 26, "pipe")
    arc("dark", [(R_MID + 1.2, 5.45), (R_MID + 1.5, 5.45), (R_MID + 1.5, 5.75), (R_MID + 1.2, 5.75)], A0 + 2 * DEG, A1 - 2 * DEG, 26, "pipe2")
    # small dense things on the plain top: vent housings, hatches, a few equipment blocks
    a = A0 + 5 * DEG
    while a < A1 - 5 * DEG:
        if abs(((a - BACK + math.pi) % (2 * math.pi)) - math.pi) > 12 * DEG:
            kind = rnd.random()
            r = rnd.uniform(19.3, 20.6)
            top = 5.5 - (r - 19.0) * (5.0 / 3.0) if r > 19.0 else 5.5  # on the battered slope's edge: keep to the flat
            r = min(r, 19.2)
            if kind < 0.45:
                for j in range(rnd.randint(2, 4)):
                    rbox("dark", a + j * 0.55 / r, r - 0.4, 5.75, 1.1, 0.3, 0.5, "vent")
            elif kind < 0.8:
                rbox(rnd.choice(["base2", "trim"]), a, r - 0.6, 5.5 + 0.25, rnd.uniform(0.9, 1.4), rnd.uniform(1.0, 2.4), 0.5, "block")
            else:
                rbox("dark", a, r - 0.5, 5.6, 1.2, 1.2, 0.3, "hatch")
                rbox("base2", a, r - 0.5, 5.85, 0.8, 0.8, 0.3, "hatch2")
        a += rnd.uniform(6.0, 10.0) * DEG


def hangars():
    """Inner blocks with ten deep slots between them, a lintel over each, a floor and a dark back."""
    unit = (A1 - A0) / 10.0
    blk = 10 * DEG
    gap = unit - blk
    BLK = [(R_IN, -3.5), (R_MID + 0.1, -3.5), (R_MID + 0.1, 2.5), (R_IN + 0.8, 2.5), (R_IN, 1.7)]
    for i in range(11):
        a = A0 + i * unit
        b0 = a - blk / 2 if i else a
        b1 = a + blk / 2 if i < 10 else a
        arc("base2", BLK, b0, b1, 2, "block")
        # windows on the block's basin face, one short row
        if 0 < i < 10 or True:
            for j in range(3):
                t = (j + 1) / 4.0
                aa = b0 + (b1 - b0) * t
                quad("window", P(R_IN, 0.2, aa), Vector((-math.sin(aa), math.cos(aa), 0)) * 0.22,
                     Vector((0, 0, 0.14)), -P(1, 0, aa), "bwin")
        if i == 10:
            break
        g0, g1 = a + blk / 2, a + unit - blk / 2
        arc("base2", [(R_IN + 0.3, 1.8), (R_MID + 0.1, 1.8), (R_MID + 0.1, 2.9), (R_IN + 0.3, 2.9)], g0 - 0.5 * DEG, g1 + 0.5 * DEG, 2, "lintel")
        arc("dark", [(R_IN + 0.2, -3.95), (R_MID + 0.1, -3.95), (R_MID + 0.1, -3.4), (R_IN + 0.2, -3.4)], g0 - 0.5 * DEG, g1 + 0.5 * DEG, 2, "floor")
        arc("dark", [(R_MID - 0.25, -3.45), (R_MID + 0.05, -3.45), (R_MID + 0.05, 1.85), (R_MID - 0.25, 1.85)], g0, g1, 2, "back")
        # lamps under the lintel's lip, a lit door at the back, some cargo on the floor
        mid = (g0 + g1) / 2
        quad("glow", P(R_IN + 0.32, 1.75, mid), Vector((-math.sin(mid), math.cos(mid), 0)) * (R_IN * (g1 - g0) * 0.4),
             P(0.04, 0, mid), Vector((0, 0, -1)), "lamp")
        quad("window", P(R_MID - 0.27, -1.2, mid), Vector((-math.sin(mid), math.cos(mid), 0)) * 0.6,
             Vector((0, 0, 1.0)), -P(1, 0, mid), "door")
        for j in range(rnd.randint(1, 3)):
            aa = g0 + (g1 - g0) * rnd.uniform(0.2, 0.8)
            rbox(rnd.choice(["trim", "base2", "accent"]), aa, rnd.uniform(15.2, 16.8), -3.4 + 0.35, 0.9, 0.7, 0.7, "crate")
        # windows on the wall's inner face above the lintel
        for z in (3.6, 4.6):
            m = int((g1 - g0 + blk) * R_MID / 0.9)
            for j in range(m):
                aa = g0 - blk / 2 + (j + 0.5) / m * (g1 - g0 + blk)
                if rnd.random() < 0.78:
                    quad("window", P(R_MID, z, aa), Vector((-math.sin(aa), math.cos(aa), 0)) * 0.2,
                         Vector((0, 0, 0.13)), -P(1, 0, aa), "iwin")


def prows():
    for end, sgn in ((A0, -1), (A1, 1)):
        # the horn: a sheer pylon closing the wall's end, taller and deeper than the wall, tapering to a cut top
        tang = Vector((-math.sin(end), math.cos(end), 0)) * sgn   # out of the wall's end, into the mouth
        rd = P(1, 0, end)
        c = P(19.6, 0, end) + tang * 1.2

        def rect(w, d, z, back=0.0):
            cc = c - tang * back
            return [cc + rd * x * d / 2 + tang * y * w / 2 + Vector((0, 0, z)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]

        loft("base", [rect(5.4, 6.4, -10.5, 0.0), rect(5.4, 6.4, 6.0), rect(4.2, 5.4, 11.0, 0.6)], "pylon")
        loft("dark", [rect(3.6, 4.6, 10.9, 0.6), rect(3.2, 4.0, 12.0, 0.8)], "pylontop")
        # the face to the mouth: a tall dark slot with a lamp line, the house stripe wrapped round
        f = c + tang * 2.7
        quad("dark", f + Vector((0, 0, 1.5)), rd * 0.55, Vector((0, 0, 7.0)), tang, "slot")
        quad("glow", f + Vector((0, 0, 1.5)) + tang * 0.01, rd * 0.12, Vector((0, 0, 6.4)), tang, "slotlamp")
        loft("accent", [rect(5.56, 6.56, -3.3), rect(5.56, 6.56, -2.7)], "pband")
        for z in np.arange(-8.0, 5.0, 1.1):  # window column on the outer face
            if rnd.random() < 0.7:
                quad("window", c + rd * 3.2 + Vector((0, 0, z)), tang * 0.22, Vector((0, 0, 0.16)), rd, "pwin")
        # beacon mast
        base = c - tang * 0.8 + Vector((0, 0, 11.5))
        rod("trim", base, base + Vector((0, 0, 7.5)), 0.32, "mast")
        rod("trim", base + Vector((0, 0, 2.0)), base + Vector((0, 0, 2.0)) + tang * 1.6, 0.14, "spar")
        rod("trim", base + Vector((0, 0, 4.2)), base + Vector((0, 0, 4.2)) - tang * 1.2, 0.14, "spar")
        bm = bmesh.new()  # a small octahedron lamp on the tip
        tipc = base + Vector((0, 0, 7.9))
        vs = [bm.verts.new(tipc + d * 0.4) for d in (Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((-1, 0, 0)), Vector((0, -1, 0)))]
        top = bm.verts.new(tipc + Vector((0, 0, 0.5)))
        bot = bm.verts.new(tipc - Vector((0, 0, 0.5)))
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((vs[i], vs[j], top))
            bm.faces.new((vs[j], vs[i], bot))
        obj("beacon", bm, "glow")
        # under-hung tanks
        for k in range(2):
            pc = P(18.8 + k * 1.6, -10.2, end - sgn * (2 + k * 2.5) * DEG)
            prism("dark", pc, 0.6, -10.2 - 2.4, -9.0, seg=6)


def monolith():
    """The plain slab rising from the back of the wall, leaning over the basin, and its keel below."""
    rd = Vector((math.cos(BACK), math.sin(BACK), 0))   # outward at the back
    td = Vector((-math.sin(BACK), math.cos(BACK), 0))
    c0 = rd * 19.2

    def rect(c, w, d, z):
        return [c + td * x * w / 2 + rd * y * d / 2 + Vector((0, 0, z)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]

    lean = -rd * 3.0
    KEYS = [(-7.0, 0.0, 12.5, 5.2), (5.5, 0.0, 12.5, 5.2), (14.0, 0.55, 10.8, 4.4), (21.0, 1.0, 9.2, 3.6)]

    def frame(z):
        for (z0, l0, w0, d0), (z1, l1, w1, d1) in zip(KEYS, KEYS[1:]):
            if z <= z1:
                t = (z - z0) / (z1 - z0)
                return c0 + lean * (l0 + (l1 - l0) * t), w0 + (w1 - w0) * t, d0 + (d1 - d0) * t
        return c0 + lean, 9.2, 3.6

    def sl(z, x0=-0.5, x1=0.5):
        """The slab's section at z, from x0 to x1 of its width (-0.5..0.5)."""
        c, w, d = frame(z)
        return [c + td * x * w + rd * y * d / 2 + Vector((0, 0, z)) for x, y in ((x0, -1), (x1, -1), (x1, 1), (x0, 1))]

    # solid below, two piers round a square void through the slab, a lintel block on top
    LO, HI = 12.0, 16.2
    loft("base", [sl(-7.0), sl(5.5), sl(LO)], "monolith")
    for x0, x1 in ((-0.5, -0.19), (0.19, 0.5)):
        loft("base", [sl(LO - 0.1, x0, x1), sl(14.0, x0, x1), sl(HI + 0.1, x0, x1)], "pier")
    loft("base", [sl(HI), sl(21.0)], "lintelblock")
    cv, wv, dv = frame(HI)
    quad("glow", cv + Vector((0, 0, HI - 0.03)), td * wv * 0.17, rd * dv * 0.3, Vector((0, 0, -1)), "voidlamp")
    top = c0 + lean
    # crown: a dark slab set back on the top, three needles
    loft("dark", [rect(top + rd * 0.5, 7.0, 2.2, 20.9), rect(top + rd * 0.5, 6.4, 1.8, 22.6)], "crown")
    for x in (-2.2, 0.0, 2.2):
        p = top + rd * 0.5 + td * x + Vector((0, 0, 22.6))
        rod("trim", p, p + Vector((0, 0, 4.5 if x == 0 else 2.6)), 0.18, "needle")
    # house band near the top, wrapped round it
    zb = 18.4
    c1, w1, d1 = frame(zb)
    c2, w2, d2 = frame(zb + 0.7)
    loft("accent", [rect(c1, w1 + 0.16, d1 + 0.16, zb), rect(c2, w2 + 0.16, d2 + 0.16, zb + 0.7)], "band")
    # the basin face: a deep vertical slit of windows
    inner = -rd
    for z in np.arange(6.6, 11.5, 0.75):
        cf, wf, df = frame(z)
        cz = cf + inner * (df / 2 + 0.06)
        quad("dark", cz + Vector((0, 0, z)), td * 0.75, Vector((0, 0, 0.36)), inner, "slit")
        for x in (-0.38, 0.0, 0.38):
            if rnd.random() < 0.75:
                quad("window", cz + Vector((0, 0, z)) + td * x + inner * 0.01, td * 0.13, Vector((0, 0, 0.12)), inner, "swin")
    # the keel hung under it
    loft("base2", [rect(c0, 10.0, 4.6, -6.5), rect(c0 - lean * 0.2, 6.0, 3.2, -11.5), rect(c0 - lean * 0.3, 2.2, 1.6, -16.0)], "keel")
    for y in (-1, 1):
        rod("dark", c0 + td * y * 2.4 + Vector((0, 0, -11.0)), c0 + td * y * 1.0 + Vector((0, 0, -15.2)), 0.25, "keelrib")
    # outer face: a rack of vertical fins either side of the slab, low down
    for s in (-1, 1):
        for i in range(6):
            p = c0 + td * s * (6.6 + i * 0.5) + rd * 0.6
            obox("dark", p + Vector((0, 0, 1.0)), td * 0.07, rd * 1.6, Vector((0, 0, 3.4)), "rfin")


def hub():
    """The dock hub floating in the basin, its bridges to the wall and the berthing fork toward the mouth."""
    prism("base", (0, 0), 4.6, -2.0, 2.2, seg=8, phase=math.pi / 8, name="hub")
    prism("base2", (0, 0), 4.6, 2.2, 3.0, seg=8, r1=3.4, phase=math.pi / 8, name="hubtop")
    prism("dark", (0, 0), 3.6, -2.0, -4.4, seg=8, r1=3.0, phase=math.pi / 8, name="hubunder")
    prism("dark", (0, 0), 3.0, -4.4, -8.0, seg=8, r1=0.5, phase=math.pi / 8, name="hubcone")
    prism("glow", (0, 0), 3.0, 3.0, 3.12, seg=8, r1=2.9, phase=math.pi / 8, name="pad")
    prism("dark", (0, 0), 2.6, 3.0, 3.18, seg=8, r1=2.6, phase=math.pi / 8, name="padin")
    for i in range(8):  # windows round the hub
        a = math.pi / 8 + i * math.pi / 4 + math.pi / 8
        for z in (0.2, 1.0):
            quad("window", P(4.6 * math.cos(math.pi / 8), z, a), Vector((-math.sin(a), math.cos(a), 0)) * 0.9,
                 Vector((0, 0, 0.12)), P(1, 0, a), "hwin")
    # bridges to the wall's inner face
    for a in (BACK, BACK - 68 * DEG, BACK + 68 * DEG):
        p0, p1 = P(4.0, 0.3, a), P(R_IN + 0.3, 0.3, a)
        rod("base2", p0, p1, 1.3, "bridge")
        rod("dark", p0 + Vector((0, 0, -1.1)), p1 + Vector((0, 0, -1.1)), 0.35, "truss")
        n = 6
        for k in range(n):
            q0 = p0.lerp(p1, k / n) + Vector((0, 0, -1.1))
            q1 = p0.lerp(p1, (k + 1) / n) + Vector((0, 0, -0.5))
            rod("dark", q0, q1, 0.16, "brace")
    # berthing fork toward the mouth (+Y), lit tips and cradle bars
    for x in (-2.4, 2.4):
        rod("base2", (x, 3.6, -0.6), (x, 11.5, -0.6), 0.9, "arm")
        quad("glow", (x, 11.5 + 0.45, -0.6), Vector((0.32, 0, 0)), Vector((0, 0, 0.32)), Vector((0, 1, 0)), "armlamp")
        for y in (6.0, 8.5, 11.0):
            rod("dark", (x, y, -1.05), (x * 0.4, y, -1.05), 0.3, "cradle")
    rod("dark", (-2.4, 7.2, -0.6), (2.4, 7.2, -0.6), 0.45, "crossbar")


def build_all():
    wall()
    hangars()
    prows()
    monolith()
    hub()


# ---------------------------------------------------------------- checks

def signed_volume(me):
    vol = 0.0
    for poly in me.polygons:
        vs = [me.vertices[i].co for i in poly.vertices]
        for i in range(1, len(vs) - 1):
            vol += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
    return vol


def fix_part(ob, closed, normal):
    """Closed parts: consistent, outward (positive signed volume, no open edges). Decals: face their wanted normal.
    Returns the number of problems left."""
    me = ob.data
    if not closed:
        bad = 0
        for p in me.polygons:
            if p.normal.dot(normal) < 0.5:
                bad += 1
        return bad
    bm = bmesh.new()
    bm.from_mesh(me)
    open_edges = sum(1 for e in bm.edges if e.is_boundary)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    if signed_volume(me) < 0:
        for p in me.polygons:
            p.flip()
        me.update()
    bad = (1 if open_edges else 0) + (1 if signed_volume(me) <= 0 else 0)
    if bad:
        print("PART PROBLEM %s open %d vol %.3f" % (ob.name, open_edges, signed_volume(me)))
    return bad


# ---------------------------------------------------------------- bake the detail map

def bake_detail(ob):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 24
    if sc.world is None:
        sc.world = bpy.data.worlds.new("w")
    sc.world.light_settings.distance = 3.5
    me = ob.data
    uv2 = me.uv_layers["UV2"]
    me.uv_layers.active = uv2
    mat = bpy.data.materials.new("bake")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.inputs["Radius"].default_value = 0.12
    bev.samples = 8
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs["Normal"], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    img_node = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = img_node
    keep = list(me.materials)
    me.materials.clear()
    me.materials.append(mat)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    res = {}

    def run(key, kind, src=None):
        im = bpy.data.images.new("bake_" + key, DETAIL, DETAIL, float_buffer=True, alpha=True)
        im.generated_color = (0, 0, 0, 0)
        img_node.image = im
        for l in list(em.inputs["Color"].links):
            nt.links.remove(l)
        if src is not None:
            nt.links.new(src, em.inputs["Color"])
        bpy.ops.object.bake(type=kind, margin=6, margin_type="EXTEND", use_clear=True)
        res[key] = np.array(im.pixels[:], np.float32).reshape(DETAIL, DETAIL, 4)

    run("pos", "EMIT", geo.outputs["Position"])
    run("nrm", "EMIT", geo.outputs["Normal"])
    run("edge", "EMIT", dot.outputs["Value"])
    sc.cycles.samples = 48
    run("ao", "AO")
    me.materials.clear()
    for m in keep:
        me.materials.append(m)
    me.uv_layers.active = me.uv_layers["UVMap"]
    return res


def vnoise(x, y, seed=0.0):
    """Smooth value noise, vectorised."""
    xi, yi = np.floor(x), np.floor(y)
    xf, yf = x - xi, y - yi

    def h(i, j):
        v = np.sin(i * 127.1 + j * 311.7 + seed * 74.7) * 43758.5453
        return v - np.floor(v)

    u, v = xf * xf * (3 - 2 * xf), yf * yf * (3 - 2 * yf)
    a, b, c, d = h(xi, yi), h(xi + 1, yi), h(xi, yi + 1), h(xi + 1, yi + 1)
    return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v


def compose_detail(res):
    pos, nrm = res["pos"][..., :3], res["nrm"][..., :3]
    valid = res["pos"][..., 3] > 0.5
    ao = np.clip(res["ao"][..., 0], 0, 1)
    edge = np.clip((1.0 - res["edge"][..., 0]) * 3.0, 0, 1)
    n = nrm / (np.linalg.norm(nrm, axis=2, keepdims=True) + 1e-6)
    ax = np.argmax(np.abs(n), axis=2)
    # in-plane coordinates for each texel's dominant axis
    x, y, z = pos[..., 0], pos[..., 1], pos[..., 2]
    ua = np.where(ax == 0, y, x)
    vb = np.where(ax == 2, y, z)
    # panels: courses 1.9 m tall, plates 2.8 m long, every other course shifted half a plate
    course = np.floor(vb / 1.9)
    uu = ua / 2.8 + 0.5 * (course % 2)
    fu, fv = np.abs(uu - np.round(uu)) * 2.8, np.abs(vb / 1.9 - np.round(vb / 1.9)) * 1.9
    seam = np.clip(1.0 - np.minimum(fu, fv) / 0.045, 0, 1)
    pid = np.floor(uu) * 13.1 + course * 7.3 + ax * 3.7
    tone = np.sin(pid * 12.9898) * 43758.5453
    tone = tone - np.floor(tone)
    # sand streaks down the walls, mottling on the tops
    wallish = np.clip((0.8 - np.abs(n[..., 2])) / 0.4, 0, 1)
    horiz = np.where(ax == 0, y, np.where(ax == 1, x, x + y))
    streak = vnoise(horiz * 1.6, z * 0.12, 1.0) * 0.6 + vnoise(horiz * 5.0, z * 0.4, 2.0) * 0.4
    streak = np.clip((streak - 0.45) * 2.2, 0, 1)
    tops = np.clip((n[..., 2] - 0.4) / 0.4, 0, 1)
    mott = vnoise(x * 0.9, y * 0.9, 3.0) * 0.6 + vnoise(x * 3.1, y * 3.1, 4.0) * 0.4
    grain = vnoise(ua * 9.0, vb * 9.0, 5.0)
    d = 0.9 + 0.1 * edge                           # worn edges lighter
    d *= 0.55 + 0.45 * np.power(ao, 0.8)           # shadowed corners, deep slots
    d *= 1.0 - 0.32 * seam                         # plate seams
    d *= 0.94 + 0.08 * tone                        # plate to plate
    d *= 1.0 - 0.16 * streak * wallish             # streaks
    d *= 1.0 - 0.08 * mott * tops                  # mottled tops
    d *= 0.97 + 0.05 * grain
    d = np.clip(d, 0.0, 1.0)
    # grow the islands into the empty texels so mipmaps don't bleed black at seams
    out = np.where(valid, d, 0.0)
    w = valid.astype(np.float32)
    for _ in range(24):
        if w.min() > 0:
            break
        s = np.zeros_like(out)
        c = np.zeros_like(out)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            s += np.roll(np.roll(out * w, dy, 0), dx, 1)
            c += np.roll(np.roll(w, dy, 0), dx, 1)
        grow = (w == 0) & (c > 0)
        out = np.where(grow, s / np.maximum(c, 1e-6), out)
        w = np.where(grow, 1.0, w)
    out = np.where(w > 0, out, float(d[valid].mean()))
    out[0:2, 0:2] = 1.0  # a white corner: anything without UV2 samples (0, 0)
    return out


def write_png_l8(arr, path):
    """8-bit greyscale PNG; arr rows bottom to top (Blender's order)."""
    a = (np.clip(arr[::-1], 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w = a.shape
    raw = b"".join(b"\x00" + a[r].tobytes() for r in range(h))

    def chunk(t, data):
        c = struct.pack(">I", len(data)) + t + data
        return c + struct.pack(">I", zlib.crc32(t + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


# ---------------------------------------------------------------- export

def export_material():
    m = bpy.data.materials.new("station_pal")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    uvn = nt.nodes.new("ShaderNodeUVMap")
    uvn.uv_map = "UVMap"
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.join(PAL, "neutral.png"), check_existing=True)
    tex.interpolation = "Closest"
    nt.links.new(uvn.outputs["UV"], tex.inputs["Vector"])
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    em = nt.nodes.new("ShaderNodeTexImage")
    em.image = bpy.data.images.load(os.path.join(PAL, "neutral_emit.png"), check_existing=True)
    em.interpolation = "Closest"
    nt.links.new(uvn.outputs["UV"], em.inputs["Vector"])
    nt.links.new(em.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0
    bsdf.inputs["Roughness"].default_value = 0.7
    # the detail map on UV2 as the occlusion slot, so the exporter keeps UV2 (Godot uses station_mat.tres instead)
    grp = bpy.data.node_groups.get("glTF Material Output") or bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    if not grp.interface.items_tree:
        grp.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    g = nt.nodes.new("ShaderNodeGroup")
    g.node_tree = grp
    uv2 = nt.nodes.new("ShaderNodeUVMap")
    uv2.uv_map = "UV2"
    occ = nt.nodes.new("ShaderNodeTexImage")
    tiny = bpy.data.images.new("uv2_keep", 4, 4)
    tiny.generated_color = (1, 1, 1, 1)
    tiny.pack()
    occ.image = tiny
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(uv2.outputs["UV"], occ.inputs["Vector"])
    nt.links.new(occ.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Red"], g.inputs["Occlusion"])
    return m


def glb_attributes(path):
    with open(path, "rb") as f:
        data = f.read()
    ln = struct.unpack("<I", data[12:16])[0]
    js = json.loads(data[20:20 + ln])
    return [sorted(p["attributes"].keys()) for m in js["meshes"] for p in m["primitives"]]


def main():
    global WINDOW_TEXEL
    bpy.ops.wm.read_factory_settings(use_empty=True)
    WINDOW_TEXEL = find_window_texel()
    print("WINDOW TEXEL", WINDOW_TEXEL)
    build_all()
    bad = 0
    for ob, role, closed, normal in _parts:
        bad += fix_part(ob, closed, normal)
        me = ob.data
        uvl = me.uv_layers.new(name="UVMap")
        u = role_uv(role)
        for l in uvl.data:
            l.uv = u
        for p in me.polygons:
            p.use_smooth = False
    obs = [o for o, _, _, _ in _parts]
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = NAME
    ob.data.name = NAME
    me = ob.data
    me.uv_layers.new(name="UV2")
    me.uv_layers.active = me.uv_layers["UV2"]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.0, correct_aspect=True,
                             scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    me.uv_layers.active = me.uv_layers["UVMap"]
    me.uv_layers["UVMap"].active_render = True
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    dims = ob.dimensions
    print("MODEL %s parts %d tris %d size %.1f x %.1f x %.1f m, part problems %d" % (NAME, len(obs), tris, dims.x, dims.y, dims.z, bad))
    res = bake_detail(ob)
    det = compose_detail(res)
    det_path = os.path.join(OUT, "station_detail.png")
    write_png_l8(det, det_path)
    print("DETAIL", det_path, "mean %.3f" % float(det.mean()))
    me.materials.clear()
    me.materials.append(export_material())
    os.makedirs(ART, exist_ok=True)
    glb = os.path.join(OUT, NAME + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=glb, use_selection=True, export_apply=True, export_yup=True,
                              export_image_format="AUTO")
    print("GLB ATTRIBUTES", glb_attributes(glb))
    # keep the detail map in the .blend too (unlinked), for editing
    di = bpy.data.images.load(det_path, check_existing=True)
    di.use_fake_user = True
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, NAME + ".blend"))
    print("STATION DONE problems %d" % bad)


main()
