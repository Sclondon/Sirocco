# House Nacre's ship (the user, 2026-12-26, of the ships not yet rebuilt: "Just do all of them"), after its approved sheet
# art/concept/houses/v2/11_nacre.png, one painted view: a spiral shell on edge, a coil bulging out of each flank, pink light in the
# grooves, a long split prow of stone slabs with gills down its sides, a flat split tail.
#   blender -b --factory-startup --python tools/build_nacre.py -- [--look <dir>]
# writes art/ship/houses/nacre/v2/nacre.blend; then tools/bake_nacre.py paints and exports it.
# Places are metres: x out to starboard, y ahead, z up. The shell is one log spiral (R, X below), worked out, not read
# off corner by corner; its size, the prow's and the tail's are the old model's box, so nothing in play changes.
import math, os, sys
from mathutils import Matrix, Vector
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
from ship_parts import hull, join, pivot, loft, lathe, octagon, bell, child, cut
import scene_look

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art", "ship", "houses", "nacre", "v2")
sp.setup(0.01, 750.0, 0.0)          # (the shared tools count in centimetres from the nose)
V = lambda x, y, z: Vector((x, y, z))
CY, CZ = -2.83, -0.5                # the spiral's middle
R0, GROW = 4.62, 1.8                # its outer edge at the mouth; how much it shrinks a turn
SEG = math.radians(21.6)            # one plate and its rib
SEG1, SEG2, SEG3 = (math.radians(d) for d in (26.1, 360 / 17, 48.6))     # the same on the inner turns
SWEEP = 0.12                        # how far a rib lags over the back of the shell (radians), so it lies in a curve
ROUND = 1.9                         # how round the back is (2 an ellipse, more is boxier)
TC = 0.52                           # the crown's place across the band
MOUTH = math.radians(24)            # the coil begins here, over the prow, and winds up, back, under
END = math.radians(326)
RIB = 0.82                          # the share of a plate before its rib
AX = -0.45                          # the height of the prow's middle line


def R(phi):
    return R0 * GROW ** (-phi / math.tau)


def X(phi):
    """How far out the coil's crown stands: the heart of the spiral bulges most."""
    return 1.74 + 2.38 * (1 - math.exp(-phi / math.tau * 0.85))


def coil(phi, r, x):
    return V(x, CY + r * math.cos(phi), CZ + r * math.sin(phi))


def over(s):
    """The shell's round back: how far in from the edge (bands) it has come at s of the way out to the crown."""
    return TC * (1 - (1 - min(s, 1.0) ** ROUND) ** (1 / ROUND))


# the coil's section: (share of the band inward from its edge, depth under the crown in bands). A flank's turns:
SKIN = [(0.02, 0.52), (0.055, 0.25), (0.17, 0.075), (0.40, 0.0), (0.66, 0.035), (0.85, 0.20), (0.95, 0.48)]
SKIN2 = [(0.02, 0.50), (0.08, 0.17), (0.32, 0.0), (0.64, 0.03), (0.86, 0.20), (0.95, 0.46)]
SKIN3 = [(0.02, 0.50), (0.10, 0.12), (0.45, 0.0), (0.86, 0.18), (0.95, 0.44)]
BACK = [0.0, 0.36, 0.68, 0.91, 1.0]                 # the outer turn: shares of the way out to the crown, then
SIDE = [(0.70, 0.04), (0.86, 0.20), (0.95, 0.48)]   # as a flank's


def raised(pts, up):
    """The section's points (radius, x) stood out by `up` along their own normals."""
    out = []
    for i, (r, x) in enumerate(pts):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        n = Vector((b[1] - a[1], -(b[0] - a[0])))
        n = n.normalized() if n.length > 0 else Vector((1, 0))
        out.append((r + n.x * up, x + n.y * up))
    return out


def section(phi, up, skin=SKIN):
    r, band = R(phi), R(phi) - R(phi + math.tau)
    pts = raised([(r - t * band, X(phi) - d * band) for t, d in skin], up * band)
    return [coil(phi, q, x) for q, x in pts]


def back(phi, s, sink=0.0):
    """A place on the outer turn's round back, s of the way out (its ribs lag toward the middle)."""
    p = phi - SWEEP * (1 - s * s)
    band = R(p) - R(p + math.tau)
    return coil(p, R(p) - over(s) * band - sink, X(p) * s - sink * s)


def outer(phi, up):
    """The outer turn's starboard half, from the middle of its back round to the groove."""
    out = []
    pts = []
    for s in BACK:
        p = phi - SWEEP * (1 - s * s)
        band = R(p) - R(p + math.tau)
        pts.append((p, R(p) - over(s) * band, X(p) * s))
    band = R(phi) - R(phi + math.tau)
    pts += [(phi, R(phi) - t * band, X(phi) - d * band) for t, d in SIDE]
    for (p, _, _), (r, x) in zip(pts, raised([(r, x) for _, r, x in pts], up * band)):
        out.append(coil(p, r, x if len(out) else 0.0))
    return out


def stations(a, b, seg=SEG, kind="rib"):
    """Where the sections stand from a to b: each plate swells a little, then its raised rib (rib); or the plate turned up at its
    end (lip); or plates lapped like tiles (tile, tile2), for the small turns."""
    out = []
    n = round((b - a) / seg)
    for i in range(n):
        p, q = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
        m = p + (q - p) * RIB
        h = (p + m) / 2
        out += {"rib": [(p, 0.0), (h, 0.022), (m, 0.0), (m, 0.07), (q, 0.06)], "lip": [(p, 0.0), (h, 0.02), (m, 0.0), (q, 0.09)],
                "tile": [(p, 0.0), (h, 0.06), (q, 0.09)], "tile2": [(p, 0.0), (q, 0.09)]}[kind]
    return out


def mark_inside(ob, inside):
    """The faces that close a coil on the inside are black: the bake leaves them out. The narrow steps from plate to rib
    are glass, only so that the bake can give them less of the picture."""
    me = ob.data
    me.materials.append(sp.role("black"))
    me.materials.append(sp.role("glass"))
    for p in me.polygons:
        a = math.atan2(p.center.z - CZ, p.center.y - CY)
        if inside(p):
            p.material_index = 1
        elif abs(p.normal.z * math.cos(a) - p.normal.y * math.sin(a)) > 0.8:
            p.material_index = 2


def flank(name, a, b, deep, seg=SEG, skin=SKIN, kind="tile"):
    """One turn of the starboard coil as its own body, its skirt `deep` under the crown so it can stand out."""
    rings = []
    for phi, up in stations(a, b, seg, kind):
        s = section(phi, up, skin)
        foot = X(phi) - deep
        rings.append([V(foot, s[0].y, s[0].z)] + s + [V(foot, s[-1].y, s[-1].z)])
    ob = loft(name, rings, "gold", angle=34)

    def inside(p):         # (underneath, and the wall behind the next turn)
        q = Vector((0, p.center.y - CY, p.center.z - CZ))
        return p.normal.x < -0.9 or (abs(p.normal.x) < 0.25 and p.normal.dot(q.normalized()) < -0.8)
    mark_inside(ob, inside)
    return ob


def plain(o):
    """No bevel on this one (undersides, the legs): cheaper."""
    o["plain"] = 1
    return o


def pair(o):
    return [o, sp.mirror_body(o)]


def sym(name, pts, mat="tan"):
    return hull(name, pts + [V(-p.x, p.y, p.z) for p in pts], mat)


def box(name, x0, x1, y0, y1, z0, z1, mat="tan"):
    return hull(name, [V(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], mat)


def W(y):
    """Half the prow's width."""
    return 4.0 + (1.42 - 4.0) * (y + 0.2) / 6.6


def flip(pts):
    """The same corners under the prow's middle line."""
    return [V(p.x, p.y, 2 * AX - p.z) for p in pts]


def pipe(pts, w, mat="tan"):
    """A square rib of stone through these places."""
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = V(1, 0, 0)
        a = (a - d * a.dot(d)).normalized()
        b = d.cross(a).normalized()
        k = w * (1.0 if 0 < i < len(pts) - 1 else 1.25)
        rings.append([p + a * k + b * k, p - a * k + b * k, p - a * k - b * k, p + a * k - b * k])
    return loft("slat_pipe", rings, mat, angle=20)


def shell():
    rings = []
    for phi, up in stations(MOUTH, END):
        s = outer(phi, up)
        rings.append(s + [V(-p.x, p.y, p.z) for p in reversed(s[1:])])
    ob = loft("coil", rings, "gold", angle=34)

    def inside(p):
        q = Vector((0, p.center.y - CY, p.center.z - CZ))
        return abs(p.normal.x) < 0.3 and p.normal.dot(q.normalized()) < -0.7
    mark_inside(ob, inside)
    # the lit drum inside: what shows between the turns when they stand out
    dr = lathe("drum", V(0, CY, CZ), (1, 0, 0), [(-205, 200), (-180, 228), (180, 228), (205, 200)], 16, "glow", 30)
    return [ob, dr]


def throat_pipes():
    """The stone ribs from the coil's mouth down to the prow, and those under it, over pink light."""
    obs = []
    phi = MOUTH + 0.07         # (their heads stay up inside the mouth)
    r1, r2 = R(phi), R(phi + math.tau)
    band = r1 - r2
    obs.append(sym("slat_neck", [coil(phi + 0.05, r2, X(phi) - 0.5), coil(phi + 0.05, r1 - 0.55, X(phi) - 0.55), back(phi + 0.03, 0.3, 0.22), V(2.05, -0.5, AX + 0.8), V(1.5, 1.6, AX + 0.8), V(1.3, 1.45, AX + 1.05)], "glow"))
    for i in range(6):
        t = 0.86 - i * 0.085
        p = coil(phi, r1 - t * band, X(phi) - (0.30, 0.23, 0.17, 0.14, 0.13, 0.13)[i] * band)
        foot = V(p.x + 0.34, p.y + 0.62, AX + 0.93)
        obs += pair(pipe([p + V(0, 0, 0.06), p.lerp(foot, 0.5) + V(-0.12, -0.06, -0.06), foot + V(0.04, 0.2, -0.04)], 0.085))
    for w in (0.93, 0.78, 0.60, 0.40, 0.18):
        p = back(phi, w, 0.16)
        x = p.x
        foot = V(x * 1.06, 2.35 - 0.12 * x, AX + 1.0)
        obs += pair(pipe([p, p.lerp(foot, 0.5) + V(0, -0.06, -0.15), foot], 0.09))
    # under: the coil runs up into the prow's belly
    phi = math.radians(322)
    r1, r2 = R(phi), R(phi + math.tau)
    obs.append(sym("slat_gullet", [coil(phi, r1 - 0.30, X(phi) - 0.95), coil(phi, r2 + 0.2, X(phi) - 0.45), V(2.1, 0.5, AX - 0.85), V(1.5, 1.2, AX - 0.9), V(1.4, 0.6, AX - 1.25), V(2.2, -0.9, AX - 0.6)], "glow"))
    for i in range(6):
        t = i / 5
        p = coil(phi, r1 - (0.12 + 0.72 * t) * (r1 - r2), X(phi) - (0.40, 0.18, 0.09, 0.06, 0.07, 0.16)[i] * (r1 - r2))
        foot = V(1.75 + 0.55 * t, 1.15 - 0.85 * t, AX - 0.80)
        obs += pair(pipe([p, p.lerp(foot, 0.4) + V(0.12, 0.12, -0.10), foot], 0.085))
    for x in (1.45, 0.5):
        p = back(phi, x / X(phi), 0.14)
        foot = V(x * 0.8, 0.75, AX - 1.3)
        obs += pair(pipe([p, p.lerp(foot, 0.45) + V(0, 0.1, -0.12), foot], 0.1))
    return obs


def body():
    obs = shell() + throat_pipes()
    d = "dark"
    # the prow: a dark spine with the works in it, stone slabs over and under
    obs.append(sym("spine", [V(W(-0.6) - 0.75, -0.6, AX + 0.34), V(W(-0.6) - 0.75, -0.6, AX - 0.34), V(W(5.6) - 0.6, 5.6, AX + 0.30), V(W(5.6) - 0.6, 5.6, AX - 0.30)], d))
    # small works in the slot, outboard of the spine
    for y, h, w in ((0.15, 0.10, 0.42), (0.75, 0.16, 0.3), (1.35, 0.09, 0.45), (1.95, 0.15, 0.32), (4.15, 0.12, 0.5), (4.75, 0.17, 0.3), (5.2, 0.08, 0.4)):
        x = W(y) - 0.78
        obs += pair(box("slat_work", x - 0.2, x + 0.28, y - w / 2, y + w / 2, AX - h, AX + h, "steel"))
    # the deck the gills lie on, and its like below
    deck = [V(W(-0.7) - 0.95, -0.7, AX + 0.30), V(W(3.6) - 0.35, 3.6, AX + 0.30), V(W(-0.7) - 1.6, -0.7, AX + 0.86), V(W(3.6) - 0.9, 3.6, AX + 0.84)]
    obs.append(plain(sym("deck", deck)))
    obs.append(plain(sym("deckU", flip(deck))))
    # the blocks that clasp the slot ahead of the gills
    blk = [V(W(2.75) + 0.02, 2.75, AX + 0.40), V(W(3.75) + 0.02, 3.75, AX + 0.36), V(W(2.85) - 0.3, 2.85, AX + 0.62), V(W(3.65) - 0.3, 3.65, AX + 0.56), V(1.6, 2.75, AX + 0.6), V(1.4, 3.75, AX + 0.54)]
    b = hull("block", blk + flip(blk))
    obs += pair(cut(b, hull("bite", [V(x, y, AX + z) for x in (W(3.7) - 0.45, 4) for y, z in ((3.45, 0.0), (3.6, 0.24), (3.95, 0.24), (3.6, -0.24), (3.95, -0.24))], "dark")))
    # the second row of plates, inboard, and the third under it
    for i, (y0, y1) in enumerate(((0.75, 1.45), (1.53, 2.28), (2.36, 3.2))):
        xo, xi = W(y0) - 0.98, 0.75
        up = 0.02 * i
        pl = [V(xo, y0, AX + 0.80), V(W(y1) - 0.98, y1, AX + 0.78), V(xo - 0.07, y0 + 0.05, AX + 0.99 + up), V(W(y1) - 1.05, y1 - 0.05, AX + 0.95 + up),
              V(xi, y0 - 0.22, AX + 0.80), V(xi, y1 - 0.22, AX + 0.78), V(xi, y0 - 0.17, AX + 1.10 + up), V(xi, y1 - 0.27, AX + 1.06 + up)]
        obs += pair(hull("plate2", pl))
        obs += [plain(o) for o in pair(hull("plate3", [p + V(0, 0, -0.04) for p in flip(pl)]))]
    # the ridge along the top, stepping down to the prow
    obs.append(sym("ridge1", [V(1.05, 1.55, AX + 1.0), V(0.95, 3.35, AX + 1.0), V(0.85, 1.75, AX + 1.36), V(0.72, 3.0, AX + 1.30)]))
    obs.append(sym("ridge2", [V(0.80, 2.9, AX + 0.8), V(0.62, 5.0, AX + 0.8), V(0.62, 3.0, AX + 1.18), V(0.45, 4.7, AX + 1.04)]))
    # the keel, in two steps
    obs.append(sym("keel1", [V(1.75, 0.3, AX - 0.9), V(1.4, 3.3, AX - 0.85), V(1.25, 0.9, AX - 1.52), V(1.0, 2.7, AX - 1.48)]))
    obs.append(plain(sym("keel2", [V(1.35, 2.6, AX - 0.7), V(0.85, 5.1, AX - 0.65), V(0.95, 2.75, AX - 1.2), V(0.6, 4.4, AX - 1.08)])))
    # the tail's core between its vanes
    obs.append(sym("tailcore", [V(2.35, -5.2, -0.02), V(2.35, -5.2, -0.62), V(2.3, -6.9, -0.10), V(2.3, -6.9, -0.52)], d))
    for x, w in ((0.95, 0.24), (2.33, 0.16)):
        obs += pair(box("slat_tw", x - w, x + w, -7.1, -6.7, -0.48, -0.12, "steel"))
    ro = [V(1.9, -5.3, 0.10), V(1.2, -5.0, 0.70), V(2.1, -6.25, 0.18), V(1.4, -6.05, 0.55), V(1.6, -4.9, 0.1)]
    obs.append(sym("tailroot", ro))
    obs.append(sym("tailrootU", [V(p.x, p.y, -0.64 - p.z * 1.05) for p in ro]))
    return join("Hull", obs, 0.045)


def floor(phi, x):
    """A lit floor inside a turn: what shows round the next one when it winds out."""
    r = R(phi) * 100
    ob = lathe("floor", V(x, CY, CZ), (1, 0, 0), [(-10, r), (0, r)], 12, "glow", 30)
    ob.data.materials.append(sp.role("black"))
    for p in ob.data.polygons:
        if p.normal.x < -0.9:
            p.material_index = 1
    return ob


def coils():
    w = join("Whorl_R", [flank("w", math.tau * 0.985, math.tau * 2, 1.6, SEG1, kind="lip"), floor(math.tau * 1.97, X(math.tau * 1.4) - 0.62)], 0.01)
    pivot(w, V(3.0, CY, CZ))
    c = join("Coil_R", [flank("c", math.tau * 2, math.tau * 3, 1.05, SEG2, SKIN2, "tile2"), floor(math.tau * 2.97, X(math.tau * 2.4) - 0.42)], 0.01)
    pivot(c, V(3.4, CY, CZ))
    tip = math.tau * 4.35
    cap = lathe("cap", V(X(tip) - 0.45, CY, CZ), (1, 0, 0), [(0, R(tip) * 100), (36, R(tip) * 92), (52, R(tip) * 45), (54, 0)], 9, "gold", 40)
    h = join("Hub_R", [flank("h", math.tau * 3, tip, 0.75, SEG3, SKIN3, "tile2"), cap], 0.01)
    pivot(h, V(3.6, CY, CZ))
    bpy.context.view_layer.update()
    child(h, c)
    child(c, w)
    return w


def gills():
    """Four pairs of slanted plates a side, over and under the slot; first and third move together, second and fourth."""
    out = []
    for name, idx in (("GillA_R", (0, 2)), ("GillB_R", (1, 3))):
        obs = []
        for i in idx:
            y0 = -0.12 + i * 0.735
            y1 = y0 + 0.665
            xo0, xo1 = W(y0) + 0.17, W(y1) + 0.17
            sw = 0.30
            pl = [V(xo0, y0, AX + 0.20), V(xo1, y1, AX + 0.20), V(xo0 - 0.03, y0 + 0.03, AX + 0.44), V(xo1 - 0.03, y1 - 0.03, AX + 0.44),
                  V(xo0 - 1.12, y0 - sw, AX + 0.60), V(xo1 - 1.12, y1 - sw, AX + 0.60), V(xo0 - 1.12, y0 - sw, AX + 0.90), V(xo1 - 1.12, y1 - sw, AX + 0.90)]
            obs += [hull("gill", pl), plain(hull("gillU", flip(pl)))]
        g = join(name, obs, 0.04)
        y = -0.12 + (idx[0] + idx[1]) / 2 * 0.735 + 0.3
        pivot(g, V(W(y) - 0.9, y - 0.4, AX))
        out.append(g)
    return out


def jaw(name, under):
    """The long fore slab with its prong: the two part on the throat's light."""
    f = flip if under else (lambda p: p)
    s = sym("slab", f([V(W(3.3) + 0.06, 3.35, AX + 0.60), V(W(4.15) + 0.06, 4.15, AX + 0.36), V(W(6.35) + 0.04, 6.35, AX + 0.34), V(W(3.3) - 0.12, 3.35, AX + 0.86), V(W(6.5) - 0.05, 6.5, AX + 0.60),
                       V(W(3.4) - 1.0, 3.3, AX + 1.02), V(0.75, 6.5, AX + 0.72), V(1.0, 6.62, AX + 0.42)]))
    lip = sym("lip", f([V(1.2, 5.9, AX + 0.36), V(1.15, 6.75, AX + 0.36), V(1.1, 5.9, AX + 0.55), V(1.0, 6.75, AX + 0.52)]), "dark")
    pr = [hull("prong", f([V(1.18, 6.3, AX + 0.36), V(1.02, 7.38, AX + 0.30), V(1.1, 6.3, AX + 0.60), V(0.95, 7.32, AX + 0.46), V(0.42, 6.3, AX + 0.36), V(0.52, 7.52, AX + 0.32), V(0.42, 6.3, AX + 0.62), V(0.55, 7.42, AX + 0.46)]))]
    pr.append(sp.mirror_body(pr[0]))
    ob = join(name, [s, lip] + pr, 0.04)
    pivot(ob, V(0, 3.4, AX + (-0.7 if under else 0.7)))
    return ob


def throat():
    obs = [hull("slat_t", [V(x, y, AX + z) for x, z in ((0.62, 0.0), (0.45, 0.22), (-0.45, 0.22), (-0.62, 0.0), (0.45, -0.22), (-0.45, -0.22)) for y in (5.0, 6.45)], "glow")]
    for i in range(2):
        y = 5.65 + i * 0.5
        o = octagon(-92 + i * 4, 92 - i * 4, 45 - 33, 45 + 33, 20)
        ring = hull("ring", [V(u / 100, y + e, -z / 100) for u, z in o for e in (-0.055, 0.055)], "steel")
        i2 = octagon(-66 + i * 3, 66 - i * 3, 45 - 23, 45 + 23, 14)
        obs.append(cut(ring, hull("hole", [V(u / 100, y + e, -z / 100) for u, z in i2 for e in (-0.2, 0.2)], "steel")))
        ring["plain"] = 1
    ob = join("Throat", obs, 0.01)
    pivot(ob, V(0, 5.6, AX))
    return ob


def vane(name, under):
    """Half of the tail's upper or lower blade, in two layers, on a hinge along the shell."""
    m = (lambda p: V(p.x, p.y, -0.64 - p.z)) if under else (lambda p: p)
    a = hull("vane", [m(p) for p in (V(0.05, -5.9, 0.0), V(2.62, -5.9, 0.0), V(0.05, -5.9, 0.34), V(2.45, -5.9, 0.30), V(0.05, -7.46, -0.02), V(2.86, -7.46, -0.02), V(0.05, -7.42, 0.11), V(2.80, -7.42, 0.11))])
    b = hull("vane2", [m(p) for p in (V(0.05, -5.8, 0.2), V(1.75, -5.8, 0.2), V(0.05, -5.8, 0.50), V(1.6, -5.8, 0.46), V(0.05, -6.75, 0.12), V(2.0, -6.75, 0.12), V(0.05, -6.7, 0.28), V(1.9, -6.7, 0.26))])
    ob = join(name, [a, b], 0.03)
    pivot(ob, m(V(1.3, -5.85, 0.12)))
    return ob


def legs():
    st = hull("strut", [V(x, y, z) for x in (-0.14, 0.14) for y, z in ((2.35, -1.7), (2.65, -1.7), (2.42, -3.7), (2.6, -3.7))], "dark")
    ft = hull("foot", [V(x * k, 2.5 + y * k, z) for x in (-0.34, 0.34) for y in (-0.42, 0.42) for z, k in ((-3.72, 0.7), (-3.9, 1.0))], "steel")
    f = join("LegF", [plain(st), plain(ft)], 0.02)
    pivot(f, V(0, 2.5, -1.8))
    f.data.transform(Matrix.Rotation(math.radians(-92), 4, "X"))      # (lying back along the keel at rest)
    st = hull("strut", [V(1.25 + x, y - 2.9, z) for x in (-0.16, 0.16) for y in (-0.2, 0.2) for z in (-2.4, -3.7)], "dark")
    ft = hull("foot", [V(1.25 + x * k, y * k - 2.9, z) for x in (-0.36, 0.36) for y in (-0.6, 0.6) for z, k in ((-3.72, 0.7), (-3.9, 1.0))], "steel")
    b = join("LegB_R", [plain(st), plain(ft)], 0.02)
    pivot(b, V(1.25, -2.9, -2.6))
    b.location.z += 1.15
    return b


def build():
    sp.start()
    body()
    tops = [coils()] + gills()
    jaw("JawU", False)
    jaw("JawD", True)
    throat()
    tops += [vane("VaneU_R", False), vane("VaneD_R", True), legs()]
    tops.append(bell("Bell_R", octagon(136, 224, 3, 45, 11), 1440, 1486))
    bell("Bell_C", octagon(-46, 46, 14, 60, 12), 1440, 1490)
    for o in tops:
        sp.mirror_tree(o)
    sp.root("Nacre")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "nacre.blend"))
    if "--look" in args:
        scene_look.look(args[args.index("--look") + 1], "nacre")
