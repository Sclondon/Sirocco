# House Verdane's ship (the user, 2026-12-26: "Just do all of them"), after its approved sheet
# art/concept/houses/v4/05_verdane.png, one painted view from behind and above: a red seed pod in two shells with the works
# showing in the belt between them, a garden under glass in its back, pale stone bands over it, four engines.
#   blender -b --factory-startup --python tools/build_verdane.py -- [--look <dir>]
# writes art/ship/houses/verdane/v2/verdane.blend; then tools/bake_verdane.py paints and exports it.
# Places are metres: x out to starboard, y ahead, z up. The hull is one curve (A half its width, B half its height along
# y) and everything lies on it at an angle round from the top (skin); the old model's box is kept.
import math, os, random, sys
from mathutils import Matrix, Vector
import bpy, bmesh

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp
from ship_parts import hull, join, pivot, loft, lathe, soft, cut
from build_veil import at
import scene_look

ART = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art", "ship", "houses", "verdane", "v2")
sp.setup(0.01, 750.0, 0.0)
V = lambda x, y, z: Vector((x, y, z))
A_ = [(-6.6, 1.62), (-6.0, 1.80), (-5.0, 2.12), (-4.0, 2.40), (-2.6, 2.66), (-1.0, 2.80), (0.4, 2.82), (2.0, 2.68), (3.4, 2.40), (4.8, 1.97), (5.9, 1.54), (6.7, 1.10), (7.2, 0.68), (7.45, 0.28), (7.5, 0.02)]
B_ = [(-6.6, 1.10), (-6.0, 1.22), (-5.0, 1.43), (-4.0, 1.64), (-2.6, 1.86), (-1.0, 1.98), (0.4, 2.0), (2.0, 1.92), (3.4, 1.73), (4.8, 1.43), (5.9, 1.12), (6.7, 0.80), (7.2, 0.50), (7.45, 0.21), (7.5, 0.015)]
# half the width of the opening over the garden
G_ = [(-6.3, 0.30), (-5.6, 0.32), (-5.0, 0.46), (-4.2, 0.86), (-3.0, 1.36), (-1.6, 1.68), (0.0, 1.80), (1.4, 1.68), (2.6, 1.34), (3.5, 0.82), (4.0, 0.38), (4.35, 0.20), (5.1, 0.17)]
G_LO, G_HI = -6.6, 5.1
BANDS = [(3.05, 0.17), (0.62, 0.19), (-1.95, 0.17)]      # where the stone bands cross, and half their width
BELT0, BELT1 = math.radians(85), math.radians(96)        # the open belt between the shells
CORE = 0.90
A, B = (lambda y: at(A_, y)), (lambda y: at(B_, y))
D = math.radians


def skin(y, th, k=1.0):
    """A place on the hull: th round from the top (starboard positive), k how far out."""
    return V(A(y) * math.sin(th) * k, y, B(y) * math.cos(th) * k)


def rim(y):
    """The angle the opening reaches to at y."""
    if y < G_LO or y > G_HI:
        return 0.0
    return math.asin(min(0.98, at(G_, y) / A(y)))


def plate(name, ys, th0, th1, rows, sides=(1,), thick=0.10, out=1.0, mat="tan", inner="dark"):
    """A piece of the shell, from angle th0(y) to th1(y), with an inside."""
    bm = bmesh.new()
    for k in sides:
        g = [[bm.verts.new(skin(y, (th0(y) + (th1(y) - th0(y)) * r / rows) * k, out)) for r in range(rows + 1)] for y in ys]
        for a, b in zip(g, g[1:]):
            for r in range(rows):
                bm.faces.new((a[r], a[r + 1], b[r + 1], b[r]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:       # (each separate piece faces out)
        c = f.calc_center_median()
        if f.normal.dot(V(c.x, 0, c.z)) < 0:
            f.normal_flip()
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(sp.role(mat))
    me.materials.append(sp.role(inner))
    ob = sp.link(bpy.data.objects.new(name, me))
    m = ob.modifiers.new("s", "SOLIDIFY")
    m.thickness, m.offset, m.material_offset, m.material_offset_rim = thick, -1, 1, 0
    sp.apply_mod(ob, m)
    return soft(ob, 38)


def steps(a, b, n):
    return [a + (b - a) * i / n for i in range(n + 1)]


def band(y, half, a0, a1, out, inn, n, wide=None):
    """A stone band round the hull at y from angle a0 to a1."""
    rings = []
    for i in range(n + 1):
        th = a0 + (a1 - a0) * i / n
        w = half * (wide(th) if wide else 1)
        o = out(th) if callable(out) else out
        rings.append([skin(y - w, th, inn), skin(y - w * 0.86, th, o), skin(y + w * 0.86, th, o), skin(y + w, th, inn)])
    return soft(loft("slat_band", rings, "gold"), 30)


def rims():
    """The stone kerb round the opening, a dark wall down to the glass inside it."""
    ys = [5.1, 4.72, 4.36, 4.1, 3.8, 3.45, 3.05, 2.5, 1.8, 1.1, 0.4, -0.4, -1.2, -2.0, -2.8, -3.5, -4.1, -4.6, -5.05, -5.5, -6.3]
    obs = []
    for k in (1, -1):
        rings = []
        for y in ys:
            t = rim(y)
            e = 0.085 / A(y) ** 0.9 / max(0.4, math.cos(t))
            rings.append([skin(y, t * k, CORE - 0.02), skin(y, t * k, 1.035), skin(y, (t + e * 1.6) * k, 1.03), skin(y, (t + e * 1.75) * k, 0.985)])
        obs.append(soft(loft("slat_kerb", rings, "gold"), 30))
    return obs


def hedge(k, y0, y1, seed):
    """Tree tops against the glass, along the kerb: an uneven bank, its leaves painted."""
    rnd = random.Random(seed)
    n = max(4, round((y1 - y0) / 0.27))
    rings = []
    for i in range(n + 1):
        y = y0 + (y1 - y0) * i / n
        t = rim(y)
        end = 0.35 if i in (0, n) else 1.0
        w = min(0.42, t * 0.75) * end
        h = (0.055 + 0.055 * rnd.random()) * end
        q = [t - 0.015, t - w * (0.16 + 0.1 * rnd.random()), t - w * (0.55 + 0.2 * rnd.random()), t - w * (0.95 + 0.25 * rnd.random())]
        rings.append([skin(y, q[0] * k, CORE - 0.03), skin(y + 0.05 * rnd.random(), q[1] * k, CORE + h), skin(y - 0.06 * rnd.random(), q[2] * k, CORE + h * (0.5 + 0.5 * rnd.random())), skin(y, q[3] * k, CORE - 0.03)])
    return soft(loft("slat_hedge", rings, "glass"), 60)


def core():
    """Under the shells: glass over the garden on top, the dark works elsewhere; the bay for the fighters let into it."""
    ys = [7.2, 6.7, 5.9, 5.1, 4.35, 3.6, 2.8, 2.0, 1.1, 0.2, -0.7, -1.6, -2.5, -3.4, -4.2, -5.0, -5.8, -6.45]
    rings = [[skin(y, math.tau * (i + 0.5) / 20, CORE) for i in range(20)] for y in ys]
    ob = loft("core", rings, "dark", angle=38)
    ob = cut(ob, hull("bay", [V(x, y, z) for x in (-1.25, 1.25) for y in (0.95, 2.75) for z in (-0.72, -2.4)], "black"))
    return soft(ob, 38)


def nacelle(up):
    """One engine's fairing: red, swelling out of the hull, a stone collar at its end."""
    z = 0.62 * up
    x = 0.86
    rings = []
    for y, r, dx, dz in ((-3.9, 0.10, 0.50, 0.40), (-4.3, 0.30, 0.40, 0.33), (-4.9, 0.44, 0.24, 0.20), (-5.5, 0.52, 0.10, 0.09), (-6.1, 0.555, 0, 0), (-6.38, 0.56, 0, 0)):
        rings.append([V(x + dx + r * math.cos(math.tau * i / 14), y, z + dz * up + r * math.sin(math.tau * i / 14)) for i in range(14)])
    a = soft(loft("fairing", rings, "tan"), 40)
    c = lathe("collar", V(x, -6.36, z), (0, -1, 0), [(-4, 40), (-4, 59), (4, 60.5), (30, 58), (36, 53), (36, 40)], 14, "gold", 32)
    return [a, c]


def bell(name, up):
    p = V(0.86, -6.7, 0.62 * up)
    prof = [(-4, 47), (4, 50), (18, 50), (24, 47), (74, 41), (76, 36), (60, 33), (26, 30), (24, 0)]
    o = lathe("bell", p, (0, -1, 0), prof, 16, "steel", 30)
    fl = lathe("floor", p + V(0, -0.27, 0), (0, -1, 0), [(0, 29), (3, 29)], 12, "glow", 30)
    ob = join(name, [o, fl], 0.01)
    pivot(ob, p + V(0, 0.1, 0))
    return ob


def fin():
    """The wedge along the belt at the stern, open at its pale end."""
    f = hull("fin", [V(2.32, -3.7, 0.0), V(2.05, -3.9, 0.10), V(2.05, -3.9, -0.16), V(2.46, -5.2, 0.10), V(2.46, -5.2, -0.20), V(2.40, -6.35, 0.12), V(2.40, -6.35, -0.30), V(1.45, -4.6, 0.32), V(1.45, -4.6, -0.40),
                     V(1.35, -6.35, 0.30), V(1.35, -6.35, -0.50)])
    e = hull("end", [V(2.46, -6.3, 0.15), V(2.46, -6.3, -0.33), V(1.38, -6.3, 0.33), V(1.38, -6.3, -0.53), V(2.40, -6.85, 0.12), V(2.40, -6.85, -0.30), V(1.55, -6.80, 0.28), V(1.55, -6.80, -0.46)], "gold")
    e = cut(e, hull("hole", [V(x, y, z) for x in (1.66, 2.28) for y in (-6.6, -7.2) for z in (0.08, -0.26)], "black"))
    ob = join("Fin_R", [f, e], 0.03)
    pivot(ob, V(1.5, -5.2, -0.1))
    return ob


def body():
    mid = lambda a: (lambda y: a)
    obs = [core()]
    # the nose, both shells, and the tail: fixed
    ny = [3.05, 3.7, 4.36, 5.1, 5.13, 5.9, 6.6, 7.1, 7.38, 7.49]
    ty = [-1.95, -2.7, -3.5, -4.3, -5.1, -5.8, -6.4]
    obs.append(plate("shellN", ny, rim, mid(BELT0), 6, (1, -1)))
    obs.append(plate("shellNl", ny, mid(BELT1), mid(math.pi), 6, (1, -1)))
    obs.append(plate("shellT", ty, rim, mid(BELT0), 6, (1, -1)))
    obs.append(plate("shellTl", ty, mid(BELT1), mid(math.pi), 6, (1, -1)))
    # the lower shell aft of the bay
    obs.append(plate("shellL", [0.55, -0.7, -1.95], mid(BELT1), mid(math.pi), 6, (1, -1)))
    obs += rims()
    for k in (1, -1):
        for i, (y0, y1) in enumerate(((3.25, 4.15), (0.84, 2.86), (-1.76, 0.41), (-4.75, -2.14))):
            obs.append(hedge(k, y0, y1, i * 7 + k))
    # the bands: right over the garden, down to the belt; the middle one only to its great clasps; two go on underneath
    for i, (y, w) in enumerate(BANDS):
        t = rim(y)
        end = BELT0 if i != 1 else t + 0.42
        foot = lambda th, t=t, i=i: 1.045 + (0.060 if i != 1 else 0.10) * max(0.0, 1 - max(0.0, abs(abs(th) - t - 0.02) - 0.10) / 0.05)
        ths = [-end, -(t + 0.18), -(t + 0.12), -(t - 0.09), -(t - 0.15), -t * 0.45, 0, t * 0.45, t - 0.15, t - 0.09, t + 0.12, t + 0.18, end]
        if i != 1:
            ths = [-end, -(t + end) / 2] + ths[1:-1] + [(t + end) / 2, end]
        rings = []
        for th in ths:
            o = foot(th) if i != 1 or abs(th) < t + 0.3 else 1.02
            ww = w * (1.3 if i == 1 and o > 1.1 else 1.0)
            rings.append([skin(y - ww, th, CORE - 0.02), skin(y - ww * 0.86, th, o), skin(y + ww * 0.86, th, o), skin(y + ww, th, CORE - 0.02)])
        obs.append(soft(loft("slat_band", rings, "gold"), 30))
        if i != 1:
            obs.append(band(y, w * 0.85, BELT1, math.tau - BELT1, 1.025, 0.93, 12))
    # the works in the belt
    rnd = random.Random(5)
    y = 6.2
    while y > -3.6:
        w = 0.16 + 0.34 * rnd.random()
        for k in (1, -1):
            c = skin(y, math.pi / 2 * k * 1.005, 0.94)
            h = 0.05 + 0.07 * rnd.random()
            obs.append(hull("slat_work", [V(c.x + dx * k, y + dy, dz - 0.02) for dx in (-0.25, 0.04 + 0.05 * rnd.random()) for dy in (-w / 2, w / 2) for dz in (-h, h)], "steel"))
        y -= w + 0.18 + 0.4 * rnd.random()
    # between the engines
    for up in (1, -1):
        for o in nacelle(up):
            obs += [o, sp.mirror_body(o)]
    obs.append(hull("stern", [V(x, y, z) for x in (-0.8, 0.8) for z in (-0.6, 0.6) for y in (-5.8, -6.62)], "dark"))
    for z in (-0.28, 0.0, 0.28):
        obs.append(hull("slat_st", [V(x, y, z + e) for x in (-0.24, 0.24) for y in (-6.5, -6.82) for e in (-0.09, 0.09)], "steel"))
    return join("Hull", obs, 0.03)


def petals():
    """The upper shell between the bands: it lifts off like seed husks in a fold, hinged above the belt. The bay's two doors."""
    out = []
    mid = lambda a: (lambda y: a)
    kerb = lambda y: rim(y) + 0.10
    for name, y0, y1 in (("PetalA_R", 0.64, 3.03), ("PetalB_R", -1.93, 0.60)):
        o = plate("petal", steps(y0, y1, 4), kerb, mid(BELT0), 5)
        ob = join(name, [o], 0.01)
        pivot(ob, skin((y0 + y1) / 2, BELT0, 0.98))
        out.append(ob)
    d = plate("door", steps(0.57, 3.03, 4), mid(BELT1), mid(math.pi - 0.004), 6)
    d = join("Door_R", [d], 0.01)
    pivot(d, skin(1.8, BELT1 + 0.05, 0.99))
    out.append(d)
    # the light under the petals
    g = plate("slat_grow", [2.85, 1.8, 0.8], lambda y: rim(y) + 0.13, mid(BELT0 - 0.06), 3, (1, -1), 0.03, CORE + 0.045, "glow", "glow")
    g2 = plate("slat_grow2", [0.38, -0.7, -1.75], lambda y: rim(y) + 0.13, mid(BELT0 - 0.06), 3, (1, -1), 0.03, CORE + 0.045, "glow", "glow")
    join("VentGlow", [g, g2], 0.001)
    return out


def gun():
    """A light gun lying in the belt near the nose."""
    p = skin(4.55, D(90), 0.955)
    ax = skin(5.6, D(90), 0.955) - p
    ob = join("Gun_R", [lathe("barrel", p, ax, [(0, 8), (34, 8), (34, 5.5), (92, 5), (92, 6.5), (104, 6.5)], 8, "steel", 30)], 0.001)
    pivot(ob, p)
    return ob


def leg(name, x, y, z0):
    st = hull("strut", [V(x + dx, y + dy, z) for dx in (-0.12, 0.12) for dy in (-0.16, 0.16) for z in (z0, -2.55)], "dark")
    ft = hull("foot", [V(x + dx * k, y + dy * k, z) for dx in (-0.28, 0.28) for dy in (-0.46, 0.46) for z, k in ((-2.56, 0.7), (-2.7, 1.0))], "steel")
    ob = join(name, [st, ft], 0.02)
    pivot(ob, V(x, y, z0))
    ob.location.z += 1.3
    return ob


def build():
    sp.start()
    body()
    tops = petals()
    tops += [bell("BellU_R", 1), bell("BellD_R", -1), fin(), gun(), leg("LegB_R", 1.05, -3.4, -1.2)]
    leg("LegF", 0, 4.6, -1.0)
    for o in tops:
        sp.mirror_tree(o)
    sp.root("Verdane")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "verdane.blend"))
    if "--look" in args:
        scene_look.look(args[args.index("--look") + 1], "verdane")
