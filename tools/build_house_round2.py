"""Round two of the new Nacre and Astrel house ships (2026-12-29): the user, of round one, "They aren't spaceshipy enough", then
"Dont totally drop the shape inspiration it just shouldnt be so literal". The same six seeds as built, armed capital ships.
blender -b --factory-startup -P tools/build_house_round2.py -- <picture dir> [name,name] [scale of the pictures]
Names: nacre_a nacre_b nacre_c astrel_a astrel_b astrel_c. Each saves art/ship/houses/<house>/v3/<name>_round2.blend"""
import bpy, sys, os
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from ship_hull_kit import *
import ship_sketch as sk_

N = ["pearl", "pearl2", "frame", "dark", "glow_n", "gun"]
A = ["hull", "hull2", "bronze", "dark", "glow_a", "gun"]
FR = ["frame", "gun", "pearl2", "dark", "glow_n", "gun"]  # Nacre's hard frame under the armour
BZ = ["bronze", "hull", "bronze", "dark", "glow_a", "gun"]
MN = ["frame", "gun", "dark", "pearl2"]
MA = ["gun", "hull", "dark", "bronze"]


# ---------------------------------------------------------------- shared dressing
def grown(L=2.3, rake=.9, step=.075, seed=1, bend=.0, growth=.10, plate=True, tone=.05):
    """Nacre's armour: pearl laid down in long overlapping layers, their lips swept back, a few seams across."""
    def f(s):
        edge = (s.y + rake * s.s + bend * np.sin(s.a * 2 * pi) + .16 * np.sin(s.s * 2.1 + s.sd * .6 + seed)) / L + seed * .37
        s.layers(edge, step, growth)
        if plate:
            s.plates(1.9, 1.15, rake=rake, seam=.012, depth=.012, lift=.0, seed=seed, tone=tone)
    return f


def collar(s, y, a, r, m=2, side=0):
    p = float(np.median(s.per))
    e = s.rect(y - r, y + r, a - r / p, a + r / p, side, rnd=r)
    s.slot(e, .05, m, .05, m, .05)
    s.slot(e - r * .45, .16, 3)


def belt(s, y0, y1, a0, a1, m=3, depth=.13, bars=.30, side=0):
    """A service trench along the hull, crossed by frames."""
    e = s.rect(y0, y1, a0, a1, side, rnd=.05)
    s.slot(e, depth, m, .035, 2, .02)
    q = s.y / bars
    f = np.abs(q - np.floor(q) - .5)
    s.d = np.where((e > .0) & (f > .42), -.03, s.d)
    s.m = np.where((e > .0) & (f > .42), 2, s.m)


def mouth(name, x, y, z, w, h, mats, **k):
    """An opening that faces the bow, made as an engine mouth is."""
    o = engine(name, x, 0, z, w, h, mats, **k)
    for q in [o, bpy.data.objects.get(name + "_v")]:
        if q:
            V = co(q)
            V[:, 1] = y - V[:, 1]
            set_co(q, V)
            q.data.flip_normals()
    return o


def limb(name, P, r0, r1, mats, step=.05, L=1.25, flat=.66, root=.28, n=420):
    """A grown strut: rounded, flaring into the hull at its root, ringed by the layers it grew in."""
    P = spline(np.array(P, float), n)
    t = np.linspace(0, 1, n)
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
    f = d / L - np.floor(d / L)
    r = (r0 + (r1 - r0) * t ** .8) * (1 + root * np.exp(-(t / .10) ** 2) + .35 * np.exp(-((1 - t) / .08) ** 2)) * (1 + step * (1 - f))
    return bar(name, P, r * flat, r, mats, power=2.5, m=64, tint=(.62 + .38 * sst(0, .12, f)) * (.94 + .1 * h1(np.floor(d / L))))


def crest(K, mats, detail=None, **k):
    return hull("crest", K, mats, detail, ny=500, nr=440, **k)


# ---------------------------------------------------------------- Nacre
def nacre_a():
    """The Bloom, as a gun ship: four great unequal armour plates part round a lit throat with the main gun in it; the hull
    sweeps back to a narrow waist and a heavy stern."""
    K = [(-7.7, 1.52, 1.62, -.30, .66, 4, 4), (-6.2, 1.66, 1.74, -.42, .64, 3.6, 3.6), (-4.9, 1.24, 1.42, -.42, .5, 2.8, 2.8), (-3.2, .94, 1.06, -.60, .24, 2.4, 2.4), (0, 1.2, .95, -1.0, 0, 2.2, 2.2), (3.7, 1.35, 1.0, -1.15, 0, 2.2, 2.2)]

    def core(s):
        belt(s, -5.9, -.6, .445, .555)
        belt(s, -7.0, 3.4, .0, .035, depth=.09, bars=.42)
        s.ports(-5.6, -1.4, .30, .42, (.20, .13), m=0)
        s.ports(-5.6, -1.4, .70, .42, (.20, .13), m=0)
        for y in (-6.75, -6.35, -5.95):
            e = s.rect(y - .13, y + .13, .16, .40, rake=.15)
            s.slot(e, .08, 3)
        grown(1.7, .7, 0.068, 2)(s)
        s.paint((s.y > 1.2) & (s.free > .5), 2)
        s.paint((s.y < -7.28), 2)
    hull("core", K, N, core, wells=((.10, .75), None))
    machinery("m1", K, -5.8, -.7, .455, .545, MN, n=260, size=.07, lift=-.13, high=.08, seed=1)
    machinery("m2", K, 1.2, 3.5, .0, 1, MN, n=420, size=.10, high=.10, seed=2)
    # the throat: a stepped lit seat, the gun standing out of it, rails round it
    hull("fire", [(3.7, .92, .84, -.92, -.04, 2, 2), (3.98, .92, .84, -.92, -.04, 2, 2), (4.02, .60, .56, -.62, -.04, 2, 2)], ["glow_n"], ny=30, nr=200)
    G = lens("throat", 1.12, ["frame", "glow_n"], rings=2)
    move(G, lambda V: V * [1, 1, .92] + [0, 3.75, -.05])
    hull("gun", [(3.6, .66, .64, -.64, 0, 2, 2), (4.3, .58, .56, -.56, 0, 2, 2), (4.5, .33, .33, -.33, 0, 2, 2), (6.2, .30, .30, -.30, 0, 2, 2), (6.25, .38, .38, -.38, 0, 2, 2), (6.75, .36, .36, -.36, 0, 2, 2)], ["gun", "dark", "frame"],
         lambda s: s.slot(s.rect(4.75, 6.1, .18, .32, rnd=.05), .08, 1), ny=300, nr=160)
    mouth("bore", 0, 6.78, 0, .30, .30, ["gun", "dark", "glow_n"], power=2, depth=.7, length=.2, vanes=0)
    for q in np.arange(6) * pi / 3 + pi / 6:
        P = np.array([[.93 * np.cos(q), 3.6, .86 * np.sin(q) - .05], [.86 * np.cos(q), 4.6, .8 * np.sin(q) - .05], [.62 * np.cos(q), 5.5, .58 * np.sin(q)]])
        bar("rail", spline(P, 60), .07, .11, ["gun"], up=(np.cos(q), 0, np.sin(q)))
    # the plates: long upper hood, shorter cheeks, short keel plate
    T = [(-3.9, .98, 1.22, -.6, .25, 2, 2), (-1.4, 1.42, 1.25, -1, .1, 2.1, 2.1), (1.6, 1.85, 1.6, -1.4, .05, 2.2, 2.2), (4.6, 1.95, 1.72, -1.5, .1, 2.3, 2.2), (8.0, 1.34, 1.18, -.8, .35, 2.6, 2.2)]

    def hood(s):
        s.ports(-1.5, 5.6, .235, .52, (.26, .15), m=0)
        e = s.rect(-3.0, 5.2, -.01, .022)
        s.slot(e, .07, 3, .03, 2, .02)
        collar(s, 2.1, .12, .20)
        grown(2.9, 1.05, 0.102, 3)(s)
        s.paint((s.e < .10), 1)
    shell("hood", T, N, lambda u, s: (0 * u, .11 + .285 * sst(0, .48, u) - .15 * sst(.70, 1, u) ** 1.0), .20, hood, ny=1300, na=1000, off=.05)
    C = [(-2.1, 1.25, 1, -1, 0, 2, 2), (1.0, 1.75, 1.42, -1.45, 0, 2.2, 2.2), (4.0, 1.98, 1.5, -1.62, 0, 2.2, 2.2), (6.5, 1.78, 1.2, -1.55, 0, 2.2, 2.2)]

    def cheek(s):
        s.hangar(-.2, 1.5, .50, .62, depth=.12)
        s.ports(2.1, 5.9, .47, .42, (.2, .13), m=0)
        grown(2.3, -.7, .055, 5)(s)
        s.paint((s.e < .09), 1)
    shell("cheek", C, N, lambda u, s: (.455 + .10 * (1 - sst(0, .5, u)), .715 - .06 * (1 - sst(0, .4, u)) - .07 * sst(.7, 1, u)), .18, cheek, ny=1000, na=460, off=.05)
    B = [(-1.2, 1.2, 1, -1.02, 0, 2, 2), (2.2, 1.75, 1.45, -1.62, 0, 2.2, 2.2), (5.1, 1.82, 1.2, -1.82, 0, 2.2, 2.2)]

    def keel(s):
        grown(2.0, -.8, 0.085, 7)(s)
        s.paint((s.e < .09), 1)
    shell("keel", B, N, lambda u, s: (.755 + .10 * (1 - sst(0, .5, u)), .985 + 0 * u), .18, keel, ny=800, na=360, off=.05)
    # arms that swing the plates
    for y in (.6, 2.0, 3.3):
        for a, sd in ((.42, 1), (.42, -1), (.74, 1), (.74, -1)):
            P, n_, t_, b_ = at(K, y, a, sd)
            bar("ram", np.linspace(P[0] - n_[0] * .1, P[0] + n_[0] * .62 + t_[0] * .5, 12), .07, .10, ["gun"])
    crest([(-3.4, .22, 1.35, .7, .9, 2.6, 2.6, .42), (-2.4, .42, 1.80, .7, 1.0, 2.4, 3, .42), (-1.2, .44, 1.86, .8, 1.1, 2.4, 3, .42), (.6, .16, 1.62, 1.0, 1.2, 2.4, 3, .42)], N,
          lambda s: (s.slot(s.rect(-2.7, -.3, .27, .31), .05, 3, .02, 2, .01), grown(1.0, .5, 0.051, 9, plate=False)(s)), bow=.3, stern=.2)
    for x, w, h, z in ((0, .40, .66, .66), (.92, .36, .54, .66), (-.92, .36, .54, .66)):
        engine("eng", x, -7.80, z, w, h, ["frame", "dark", "eng_n"], power=3, length=.45, vanes=2)


def nacre_b():
    """The Antler, as a frigate with grown outriggers: each side a long boom, engine aft and sensors forward, branches off thick
    struts that flare out of the hull."""
    K = [(-7.4, 1.10, 1.0, -.85, 0, 3.2, 3.2), (-5.4, 1.32, 1.25, -1.0, 0, 3, 3), (-1, 1.42, 1.28, -1.15, 0, 2.2, 2.3), (3, 1.08, .92, -1.0, -.05, 1.9, 2.2), (6.2, .66, .40, -.75, -.14, 2.1, 2.8), (8.1, .44, .08, -.60, -.22, 2.4, 3)]

    def main(s):
        belt(s, -6.9, -3.2, .43, .55)
        belt(s, 1.6, 7.2, .47, .54, depth=.09, bars=.36)
        s.hangar(-2.7, -.5, .50, .66, depth=.42)
        belt(s, -6.6, 6.6, 0, .03, depth=.08, bars=.5)
        s.ports(-6.4, -1.2, .27, .45, (.22, .14), m=0)
        s.ports(1.8, 6.8, .33, .45, (.22, .12), m=0)
        s.ports(-6.4, 5.0, .78, .60, (.26, .14), m=0)
        collar(s, 3.0, .66, .2)
        collar(s, -5.2, .66, .2)
        grown(2.6, 1.0, 0.102, 2)(s)
        s.paint(s.y < -7.0, 2)
    hull("main", K, N, main, wells=((.10, .75), (.10, .6)))
    machinery("m1", K, -6.8, -3.3, .44, .54, MN, n=300, size=.08, lift=-.13, high=.09, seed=1)
    Z = .78
    for s in (1, -1):
        L = .9 * s
        B = [(-7.6, .56, Z + .54, Z - .54, Z, 3, 3, 3.35 * s), (-6.2, .72, Z + .68, Z - .66, Z, 3, 3, 3.35 * s), (-4.4, .64, Z + .64, Z - .6, Z, 2.6, 2.6, 3.3 * s), (-2.2, .40, Z + .46, Z - .46, Z, 2.4, 2.4, 3.18 * s),
             (1.0, .34, Z + .40, Z - .40, Z, 2.6, 2.6, 3.22 * s), (5.3 + L, .18, Z + .18, Z - .28, Z - .04, 3, 3, 3.32 * s)]

        def boom(q):
            q.slot(q.rect(-6.9, -5.0, .20, .30, rake=.0), .08, 3, .03, 2, .02)
            q.vents(q.rect(-6.9, -5.0, .20, .30), .16, m=2)
            q.slot(q.rect(-6.9, -5.0, .70, .80), .08, 3, .03, 2, .02)
            belt(q, -1.0, 4.2, .46, .54, depth=.06, bars=.4)
            q.ports(-4.4, -1.2, .5, .4, (.2, .13), m=0)
            grown(1.9, .9, .045, 4 + s)(q)
            q.paint(q.y < -7.25, 2)
            q.paint(q.y > 5.0 + L, 5)
        hull("boom", B, N, boom, ny=1100, nr=420, wells=((.07, .7), (.05, .4)))
        engine("eng", 3.35 * s, -7.68, Z, .50, .48, ["frame", "dark", "eng_n"], power=3, length=.5, vanes=3)
        limb("strut", [(.45 * s, 2.3, .35), (1.55 * s, 1.4, .52), (2.5 * s, .0, .70), (3.05 * s, -1.8, .78), (3.25 * s, -3.4, .78)], .74, .46, ["pearl"])
        limb("strut2", [(.7 * s, -3.0, .1), (1.7 * s, -4.0, .45), (3.1 * s, -5.4, .75)], .60, .46, ["pearl"], L=1.0)
        # the second branch: a shorter boom above, a docking and sensor arm
        limb("branch", [(1.75 * s, 1.15, .55), (2.18 * s, 1.0, 1.05), (2.36 * s, 1.7, 1.55), (2.4 * s, 2.7, 1.72)], .42, .27, ["pearl"], L=.9)
        hull("arm", [(2.3, .25, 2.0, 1.46, 1.73, 2.6, 2.6, 2.4 * s), (3.2, .27, 2.02, 1.44, 1.73, 3, 3, 2.4 * s), (5.2, .15, 1.86, 1.52, 1.70, 3, 3, 2.42 * s)], N,
             lambda q: (belt(q, 2.6, 4.7, .45, .55, depth=.05, bars=.3), grown(1.1, .6, 0.051, 8)(q), q.paint(q.y > 4.85, 5)), ny=500, nr=240, stern=.2, wells=(None, (.05, .35)))
    mouth("bowgun", 0, 8.02, -.26, .22, .16, ["gun", "dark", "dark"], power=3, depth=.45, length=.3, vanes=0)
    crest([(-6.0, .30, 1.7, .8, 1.1, 2.8, 3, -.30), (-4.8, .52, 2.05, .8, 1.2, 2.6, 3, -.30), (-3.2, .50, 1.98, .9, 1.2, 2.4, 3, -.30), (-1.2, .2, 1.45, 1.0, 1.2, 2.4, 3, -.22)], N,
          lambda s: (s.slot(s.rect(-5.4, -2.4, .27, .30), .05, 3, .02, 2, .01), grown(1.2, .5, 0.051, 9, plate=False)(s)), bow=.3, stern=.15)
    for x, w in ((.52, .42), (-.52, .42)):
        engine("engm", x, -7.50, .02, w, .56, ["frame", "dark", "eng_n"], power=3, length=.5, vanes=2)


def nacre_c():
    """The Egg Case, as a nursery carrier: ribs close over a lit hold slung in a frame whose four corners run on into booms."""
    H = [(-3.5, 1.45, 1.20, -.98, .1, 3, 3), (-.2, 1.60, 1.50, -1.22, .1, 2.4, 2.4), (3.1, 1.40, 1.10, -.98, .1, 3, 3)]

    def hold(s):  # the tanks: rounded cells, dim lit
        s.m[:] = 3
        q, p = s.y / .50, s.a * 9
        f, g = q - np.floor(q), p - np.floor(p)
        e = np.minimum(np.minimum(f, 1 - f) * .50, np.minimum(g, 1 - g) * s.per / 9)
        inn = sst(.05, .16, e)
        s.d = .07 * inn
        on = h1(np.floor(q), np.floor(p), s.sd) > .30
        s.paint((inn > .45) & on, 4)
        s.paint((inn > .45) & ~on, 1, (.35, .3, .4))
    hull("hold", H, N[:4] + ["glow_n", "gun"], hold, ny=900, nr=800)
    O = [(y, w + .16, zt + .16, zb - .16, zc, a, b) for y, w, zt, zb, zc, a, b in H]
    ys = np.linspace(-3.05, 2.65, 9)
    for i, y in enumerate(ys):  # ribs, broad at the frame, narrowing to the spine
        w = .23
        k = curve(O, np.linspace(y - w, y + w, 5))
        R = [(yy, *row[:6]) for yy, row in zip(np.linspace(y - w, y + w, 5), k)]

        def rib(s):
            s.layers((s.a * s.per + .15 * i) / .55, .03)
            s.ports(y - .08, y + .08, .33, .16, (.10, .16), m=0)
        shell("rib", R, N, lambda u, s: (.02 + 0 * u, .47 + 0 * u), .13, rib, ny=90, na=380, off=.03)
        shell("ribb", R, N, lambda u, s: (.55 + 0 * u, .97 + 0 * u), .11, rib, ny=60, na=300, off=.02)
    # the spine and keel the ribs hang from
    top = curve(O, np.linspace(-3.8, 3.3, 60))
    yy = np.linspace(-3.8, 3.3, 60)
    bar("spine", np.stack([0 * yy, yy, top[:, 1] + .10], 1), .20, .17, ["frame"], power=4)
    bar("keel", np.stack([0 * yy, yy, top[:, 2] - .06], 1), .24, .16, ["frame"], power=4)
    n = 26
    boxes("clamps", [(0, y, z + .27) for y, z in zip(np.linspace(-3.5, 3.0, n), curve(O, np.linspace(-3.5, 3.0, n))[:, 1])], [(.13, .06, .05)] * n, ["gun"])
    # bow and stern blocks
    W = [(2.75, 1.62, 1.40, -1.16, .1, 3, 3), (3.5, 1.56, 1.26, -1.12, .06, 3, 3), (4.7, 1.30, .74, -.95, -.05, 3, 3), (5.3, 1.12, .46, -.85, -.12, 3.2, 3.2)]

    def bowb(s):
        s.ports(3.2, 4.8, .30, .36, (.2, .13), m=0)
        belt(s, 3.05, 5.0, .46, .55, bars=.26)
        grown(1.5, .8, 0.085, 3)(s)
        s.paint(s.y > 5.12, 2)
        s.paint(s.y < 2.92, 2)
    hull("bowb", W, N, bowb, ny=800, nr=800, wells=(None, (.12, 1.1)))
    mouth("bay", 0, 5.18, -.19, .88, .44, ["frame", "dark", "glow_n"], power=4, depth=.9, length=.3, vanes=5)
    Q = [(-5.9, 1.08, 1.05, -.72, .1, 3.4, 3.4), (-4.9, 1.40, 1.52, -.98, .1, 3.2, 3.2), (-3.2, 1.62, 1.46, -1.12, .1, 3, 3)]

    def sternb(s):
        s.ports(-5.0, -3.6, .33, .36, (.2, .13), m=0)
        belt(s, -5.6, -3.5, .46, .55, bars=.26)
        grown(1.6, .8, 0.085, 5)(s)
        s.paint(s.y < -5.6, 2)
        s.paint(s.y > -3.36, 2)
    hull("sternb", Q, N, sternb, ny=800, nr=800, wells=((.10, .75), None))
    engine("engc", 0, -6.00, .15, .72, .50, ["frame", "dark", "eng_n"], power=4, length=.5, vanes=4)
    crest([(-5.2, .26, 1.7, 1.1, 1.3, 2.8, 3, .45), (-4.5, .46, 2.10, 1.1, 1.4, 2.6, 3, .45), (-3.4, .44, 2.06, 1.2, 1.4, 2.6, 3, .45), (-1.9, .16, 1.78, 1.3, 1.5, 2.4, 3, .45)], N,
          lambda s: (s.slot(s.rect(-4.8, -2.8, .27, .31), .05, 3, .02, 2, .01), grown(1.0, .5, 0.051, 9, plate=False)(s)), bow=.25, stern=.12)
    for s in (1, -1):
        E = .8 * s
        B = [(-8.0, .68, .62, -.62, 0, 3.4, 3.4, 2.80 * s), (-6.2, .80, .76, -.72, 0, 3.4, 3.4, 2.70 * s), (-3.7, .52, .76, -.74, 0, 3, 3, 2.12 * s), (0, .50, .84, -.80, 0, 3, 3, 2.10 * s), (3.4, .50, .74, -.72, 0, 3, 3, 2.10 * s),
             (5.6, .44, .56, -.58, 0, 3, 3, 2.18 * s), (7.8 + E, .32, .26, -.50, -.08, 3, 3.4, 2.16 * s)]

        def boom(q):
            belt(q, -3.6, 3.4, .455, .545, depth=.10, bars=.32)
            belt(q, 4.2, 7.0 + E, .47, .53, depth=.06, bars=.3)
            for y in (-7.2, -6.7, -6.2):
                q.slot(q.rect(y - .15, y + .15, .13, .36, rake=.12), .08, 3)
            q.ports(-5.0, 7.0, .27, .48, (.24, .13), m=0)
            collar(q, -5.2, .5, .22, side=s)
            collar(q, 3.9, .5, .16, side=s)
            grown(2.5, .9, 0.085, 6 + s)(q)
            q.paint(q.y < -7.6, 2)
            q.paint(q.y > 7.45 + E, 2)
        hull("boom", B, N, boom, ny=1500, nr=520, wells=((.08, .75), (.07, .5)))
        machinery("mb", B, -3.5, 3.3, .465, .535, MN, side=s, n=170, size=.06, lift=-.10, high=.07, seed=3)
        engine("eng", 2.80 * s, -8.08, 0, .56, .52, ["frame", "dark", "eng_n"], power=4, length=.5, vanes=3)
        mouth("gunb", 2.16 * s, 7.74 + E, -.12, .17, .21, ["gun", "dark", "dark"], power=4, depth=.5, length=.3, vanes=0)
    for y, z in ((-5.0, .0), (3.9, -.1)):  # the cross frames that carry the hold
        bar("cross", np.stack([np.linspace(-2.3, 2.3, 30), np.full(30, y), np.full(30, z)], 1), .34, .40, ["frame"], power=4)


# ---------------------------------------------------------------- Astrel
def worn(seed=1, length=1.5, width=.9, rake=0., back=0., where=None, lift=.022, tone=.16, wave=.05):
    """Astrel's armour: large plates of worn midnight; back = how far down from the crown a mantle of parchment plates lies."""
    def f(s):
        k = (s.free > .5) | s.cover
        e, r = s.plates(length, width, rake=rake, seam=.016, depth=.020, lift=lift, seed=seed, tone=tone)
        w = s.a < back + wave * np.tanh(6 * np.sin(s.y * 1.15 + seed))
        if where is not None:
            w &= where(s)
        lip = w & ~(s.a < back - .012 + wave * np.tanh(6 * np.sin(s.y * 1.15 + seed)))
        s.m = np.where(k & w, 1, s.m)
        s.d = np.where(k & w, s.d + .035, s.d)
        s.m = np.where(k & lip, 2, s.m)
    return f


def flutes(s, y0, y1, n=7, turn_=2.2, depth=.10):
    """Grooves wrung round the hull, deep at y0 (the waist) and dying out toward y1."""
    t = np.clip((s.y - y0) / (y1 - y0), 0, 1)
    th = s.sd * s.a * pi
    g = np.abs(np.sin(n * .5 * th + turn_ * (1 - t) ** 1.6 * np.sign(y1 - y0))) ** .6
    k = (1 - t) ** .8 * sst(0, .03, 1 - t)
    s.d = s.d - depth * (1 - g) * k * s.free
    s.t = s.t * (1 - .5 * ((1 - g) * k))[..., None]
    lit = (g < .30) & (t < .34)
    s.paint(lit & (s.free > .5), 3)
    return g, t


def astrel_a():
    """The Hourglass, as a long-range cruiser: a broad fore hull and a heavy stern joined at a wrung, lit waist, one straight keel
    carrying the load beneath."""
    F = [(-.7, .60, .60, -.50, 0, 2, 2), (.8, .98, .90, -.74, 0, 1.9, 1.9), (3.3, 1.80, 1.22, -1.22, 0, 1.6, 1.8), (5.4, 1.95, .92, -1.32, -.18, 1.6, 1.9), (7.0, 1.40, .32, -1.16, -.40, 1.65, 2.4), (8.3, .78, -.22, -.92, -.55, 2, 3)]
    Q = [(-7.7, 2.05, 1.20, -1.10, 0, 4, 4), (-6.0, 2.15, 1.50, -1.32, 0, 3, 3), (-4.6, 1.38, 1.18, -1.04, 0, 2.1, 2.1), (-3.0, .60, .60, -.50, 0, 2, 2)]

    def fore(s):
        s.hangar(3.0, 5.0, .52, .63, depth=.40, frame=2)
        belt(s, 2.4, 7.4, .425, .465, depth=.09, bars=.34)
        belt(s, 2.6, 7.3, 0, .035, depth=.10, bars=.5)
        s.ports(2.6, 6.9, .23, .44, (.22, .13), m=0)
        s.ports(2.6, 6.9, .74, .50, (.24, .13), m=0)
        collar(s, 5.9, .60, .2)
        flutes(s, -.7, 3.2)
        worn(3, 1.7, 1.0, rake=.35, back=.26, where=lambda q: q.y > 2.0 + 5 * q.a)(s)
        s.paint((s.y < -.45), 2)
        s.paint(s.y > 8.16, 2)
    hull("fore", F, A, fore, wells=(None, (.10, .8)))

    def aft(s):
        belt(s, -7.0, -4.9, .42, .54, bars=.30)
        s.ports(-7.0, -4.6, .25, .42, (.22, .13), m=0)
        for y in (-7.0, -6.6, -6.2, -5.8):
            s.slot(s.rect(y - .11, y + .11, .60, .74), .08, 3, .02, 2, .01)
        flutes(s, -3.0, -5.8)
        worn(5, 1.4, 1.0, rake=-.35, back=.22, where=lambda q: q.y < -4.4 - 3 * q.a)(s)
        s.paint(s.y > -3.22, 2)
        s.paint(s.y < -7.32, 2)
    hull("aft", Q, A, aft, wells=((.10, .75), None))
    mouth("eye", 0, 8.12, -.57, .50, .17, ["bronze", "dark", "glow_a"], power=2.6, depth=.6, length=.4, vanes=4)
    machinery("m1", Q, -6.9, -5.0, .43, .53, MA, n=260, size=.08, lift=-.13, high=.09, seed=1)
    # the waist: a thread of light, bronze seats, eight wrung beams round it
    hull("thread", [(-3.3, .24, .28, -.20, .04, 2, 2), (-.4, .24, .28, -.20, .04, 2, 2)], ["glow_a"], ny=60, nr=80)
    t = np.linspace(0, 1, 160)
    for i in range(6):
        q = 2 * pi * i / 6 + (t - .5) * 2.7
        r = (.50) - .13 * np.sin(t * pi)
        P = np.stack([r * np.cos(q), -3.25 + 2.8 * t, .05 + .96 * r * np.sin(q)], 1)
        bar("beam%d" % i, P, .085, .12, ["hull"], up=np.stack([np.cos(q), 0 * q, np.sin(q)], 1))
    for y in (-3.0, -.72):
        hull("ring", [(y - .10, .62, .66, -.56, .05, 2, 2), (y + .10, .62, .66, -.56, .05, 2, 2)], ["bronze"], ny=20, nr=160).scale = (1, 1, 1)
    # the straight keel under the waist
    U = [(-6.4, .34, -1.0, -1.72, -1.3, 3.4, 3.4), (-4, .36, -1.02, -1.80, -1.4, 3.4, 3.4), (1.8, .36, -.95, -1.80, -1.4, 3.4, 3.4), (5.0, .22, -1.05, -1.52, -1.28, 3.4, 3.4)]
    hull("keel", U, A, lambda s: (belt(s, -4.4, 1.4, .44, .56, depth=.07, bars=.3), worn(7, 1.1, .8)(s)), ny=1000, nr=300, bow=.3, stern=.2)
    for y in (-3.6, .6):
        P = np.array([[0, y, -1.2], [0, y + (.2 if y < 0 else -.2), -.4]])
        bar("post", np.linspace(P[0], P[1], 12), .15, .42, ["bronze"], up=(0, 1, 0), power=4)
    crest([(-7.2, .34, 2.20, 1.0, 1.4, 3, 3, .62), (-6.2, .50, 2.42, 1.0, 1.5, 2.8, 3, .62), (-5.0, .40, 2.05, .9, 1.4, 2.6, 3, .60), (-3.9, .16, 1.42, .9, 1.1, 2.4, 3, .56)], A,
          lambda s: (s.slot(s.rect(-6.8, -4.6, .25, .29), .05, 3, .02, 2, .01), worn(9, .8, .6, back=.24, wave=0)(s)), bow=.2, stern=.1)
    for x, z, w, h in ((.82, .10, .72, .68), (-.82, .10, .72, .68)):
        engine("eng", x, -7.80, z, w, h, ["bronze", "dark", "eng_a"], power=3.4, length=.5, vanes=4)


def astrel_b():
    """The Mirror, as an observatory cruiser: a great dark glass sunk in the fore deck, between two unequal armoured shoulders."""
    K = [(-7.6, 1.62, 1.18, -.95, 0, 3.4, 3.4), (-6.0, 1.86, 1.42, -1.15, 0, 3, 3), (-2.5, 1.95, 1.40, -1.22, 0, 2.8, 2.5), (.9, 2.0, 1.32, -1.25, 0, 2.8, 2.4), (2.3, 2.0, .30, -1.22, -.16, 3, 2.4), (5.0, 1.65, -.34, -1.08, -.55, 3, 2.4), (7.2, 1.12, -.46, -.92, -.66, 3, 2.6)]

    def main(s):
        s.hangar(-2.6, -.4, .60, .72, depth=.36, frame=2)
        belt(s, -7.0, 1.4, 0, .045, depth=.12, bars=.45)
        s.ports(-6.6, .8, .13, .5, (.24, .15), m=0)
        belt(s, 4.6, 6.6, 0, .05, depth=.06, bars=.3)
        s.ports(-6.2, 5.6, .80, .55, (.26, .14), m=0)
        belt(s, 5.0, 6.9, .49, .54, depth=.05, bars=.25)
        for y in (-6.9, -6.45, -6.0):
            s.slot(s.rect(y - .13, y + .13, .56, .70), .08, 3, .02, 2, .01)
        worn(2, 1.6, 1.0, rake=.2, back=.17, where=lambda q: q.y < 1.0)(s)
        s.paint(s.y < -7.2, 2)
        s.paint(s.y > 6.98, 2)
    hull("main", K, A, main, wells=((.10, .75), (.07, .5)))
    machinery("m1", K, -6.9, 1.3, 0, .04, MA, n=320, size=.07, lift=-.11, high=.09, seed=1)
    tilt = np.radians(52)

    def seat(V, y=2.75, z=.62):
        return np.stack([V[:, 0], y + V[:, 1] * np.cos(tilt) - V[:, 2] * np.sin(tilt), z + V[:, 1] * np.sin(tilt) + V[:, 2] * np.cos(tilt)], 1)
    l = lens("glass", 1.52, ["bronze", "lens"], rings=3)
    move(l, seat)
    # a deep drum under it, and shutter leaves folded round the rim
    d = hull("drum", [(-.95, 1.50, 1.5, -1.5, 0, 2, 2), (-.1, 1.62, 1.62, -1.62, 0, 2, 2), (.10, 1.62, 1.62, -1.62, 0, 2, 2)], A,
             lambda s: (s.slot(s.rect(-.75, -.2, -.1, 1.1), .06, 3, .03, 2, .02), s.vents(s.rect(-.75, -.2, -.1, 1.1), .17, "s", m=2)), ny=300, nr=700, wells=(None, (.14, .8)))
    move(d, seat)
    q = np.arange(24) * 2 * pi / 24
    R = np.stack([np.stack([-np.sin(q), 0 * q, np.cos(q)], 1), np.tile([0, 1., 0], (24, 1)), np.stack([np.cos(q), 0 * q, np.sin(q)], 1)], 1)
    move(boxes("leaves", np.stack([1.55 * np.cos(q), np.full(24, .16), 1.55 * np.sin(q)], 1), [(.185, .06, .06)] * 24, ["gun"], R=R), seat)
    for s in (1, -1):
        E = .7 * s
        g = .22 * s
        B = [(-5.6, .30, 1.35, -.35, .4, 3, 3, 1.75 * s), (-3.0, .50, 1.72 + g, -.75, .4, 2.6, 2.6, 2.02 * s), (.6, .58, 2.02 + g, -.95, .4, 2.3, 2.4, 2.18 * s), (3.4, .52, 1.70 + g, -.98, .2, 2.2, 2.4, 2.18 * s),
             (5.6, .36, .80 + g * .6, -.92, -.1, 2.2, 2.4, 1.92 * s), (7.4 + E, .20, -.05, -.72, -.38, 2.4, 3, 1.45 * s)]

        def shoulder(k):
            belt(k, -4.4, 5.0, .52, .575, depth=.09, bars=.34, side=s)
            k.ports(-4.2, 5.2, .30, .46, (.24, .14), side=s, m=0)
            k.ports(-4.2, 4.6, .40, .92, (.40, .10), side=s, m=0)
            collar(k, -3.0, .72, .2, side=s)
            belt(k, -3.6, 4.2, .02, .055, depth=.05, bars=.4)
            worn(4 + s, 2.1, 1.1, rake=.45, back=.27, where=lambda q: q.y > -4.6)(k)
            k.paint(k.y > 7.0 + E, 2)
        hull("shoulder", B, A, shoulder, ny=1300, nr=620, bow=.12, stern=.4)
    crest([(-6.4, .42, 2.05, 1.0, 1.5, 3, 3, -.35), (-5.4, .68, 2.42, 1.0, 1.6, 2.8, 3, -.35), (-3.6, .62, 2.30, 1.0, 1.6, 2.6, 3, -.35), (-1.6, .24, 1.55, 1.0, 1.3, 2.4, 3, -.25)], A,
          lambda s: (s.slot(s.rect(-5.9, -2.8, .27, .30), .05, 3, .02, 2, .01), s.ports(-5.8, -3.2, .16, .3, (.14, .1), m=0), worn(9, .9, .7, back=.24, wave=0)(s)), bow=.25, stern=.12)
    for x, w, h in ((0, .50, .62), (1.05, .40, .52), (-1.05, .40, .52)):
        engine("eng", x, -7.70, .08, w, h, ["bronze", "dark", "eng_a"], power=3.4, length=.5, vanes=3)


def astrel_c():
    """The Dividers, as a split-bow warship: two long blade hulls of unequal length opening from one heavy stern."""
    K = [(-7.7, 2.05, 1.18, -.98, 0, 3.4, 3.4), (-6.0, 2.25, 1.45, -1.16, 0, 3, 3), (-4.0, 1.95, 1.32, -1.10, 0, 2.6, 2.8), (-2.3, 1.45, .95, -.92, 0, 2.6, 2.8)]

    def main(s):
        s.hangar(-6.4, -4.6, .47, .58, depth=.40, frame=2)
        belt(s, -7.1, -2.7, 0, .05, depth=.12, bars=.42)
        s.ports(-7.0, -3.2, .20, .42, (.24, .14), m=0)
        s.ports(-7.0, -3.2, .78, .42, (.24, .14), m=0)
        worn(2, 1.5, 1.0, back=.20, wave=.03)(s)
        s.paint(s.y < -7.3, 2)
        s.paint(s.y > -2.62, 2)
    hull("main", K, A, main, wells=((.10, .75), (.12, .8)))
    mouth("bay", 0, -2.38, .0, .62, .50, ["bronze", "dark", "glow_a"], power=4, depth=.65, length=.3, vanes=3)
    machinery("m1", K, -7.0, -2.8, 0, .045, MA, n=200, size=.07, lift=-.11, high=.09, seed=1)
    for s in (1, -1):
        E = -.75 * s
        B = [(-5.0, .55, .75, -.80, 0, 2.6, 2.6, 1.42 * s), (-2.6, .92, 1.18, -1.12, 0, 2.0, 2.1, 1.66 * s), (1.0, .82, 1.08, -1.20, 0, 1.75, 1.9, 2.10 * s), (5.0, .60, .66, -1.08, -.1, 1.75, 2.0, 2.55 * s), (8.0 + E, .36, .02, -.92, -.36, 2, 3, 2.80 * s)]

        def blade(k):
            belt(k, -1.6, 6.6 + E, .45, .50, depth=.09, bars=.34, side=s)
            e = k.rect(-.6, 6.2 + E, .47, .53, -s, rnd=.06)  # the inner face: a long lit slot
            k.slot(e, .16, 3, .05, 2, .03)
            k.paint(e > .085, 4)
            f = k.y / .42
            k.paint((e > 0) & (np.abs(f - np.floor(f) - .5) > .36), 2)
            k.ports(-1.8, 6.4 + E, .27, .46, (.24, .13), side=s, m=0)
            k.ports(-1.8, 6.2 + E, .70, .60, (.30, .13), side=s, m=0)
            belt(k, -1.4, 5.4 + E, 0, .03, depth=.05, bars=.45)
            collar(k, .4, .62, .2, side=s)
            worn(4 + s, 2.0, 1.0, rake=.45, back=.22, where=lambda q: q.y > -1.6 + 5 * q.a)(k)
            k.paint(k.y > 7.55 + E, 2)
        hull("blade", B, A, blade, ny=1500, nr=640, stern=.3, wells=(None, (.08, .6)))
        mouth("gunb", 2.80 * s, 7.92 + E, -.44, .16, .24, ["gun", "dark", "dark"], power=3, depth=.6, length=.3, vanes=0)
        # the bearing each blade swings on: a low armoured drum let into the root
        d = hull("bearing", [(-.45, .74, .74, -.74, 0, 2, 2), (.12, .78, .78, -.78, 0, 2, 2), (.24, .66, .66, -.66, 0, 2, 2), (.30, .60, .60, -.60, 0, 2, 2)], BZ,
                 lambda k: (k.slot(k.rect(-.30, .02, -.1, 1.1), .05, 3), k.vents(k.rect(-.30, .02, -.1, 1.1), .14, "s", m=1)), ny=160, nr=500)
        move(d, lambda V: np.stack([V[:, 0] + 1.60 * s, -V[:, 2] - 2.9, V[:, 1] * .75 + .98], 1))
        move(hull("cap", [(0, .50, .50, -.50, 0, 2, 2), (.10, .46, .46, -.46, 0, 2, 2)], ["hull"], ny=20, nr=160), lambda V: np.stack([V[:, 0] + 1.60 * s, -V[:, 2] - 2.9, V[:, 1] + 1.18], 1))
    crest([(-7.0, .36, 2.1, 1.0, 1.4, 3, 3, -.55), (-6.0, .56, 2.40, 1.0, 1.5, 2.8, 3, -.55), (-4.8, .46, 2.10, 1.0, 1.4, 2.6, 3, -.52), (-3.6, .18, 1.45, .9, 1.2, 2.4, 3, -.45)], A,
          lambda s: (s.slot(s.rect(-6.6, -4.4, .26, .30), .05, 3, .02, 2, .01), worn(9, .8, .6, back=.24, wave=0)(s)), bow=.2, stern=.1)
    for x, w in ((0, .52), (1.25, .50), (-1.25, .50)):
        engine("eng", x, -7.80, .08, w, .62, ["bronze", "dark", "eng_a"], power=3.4, length=.5, vanes=3)


SIDE = {"nacre": (.80, .55, 1), "astrel": (.35, .55, 1)}
if __name__ == "__main__":
    arg = sys.argv[sys.argv.index("--") + 1:]
    names = arg[1].split(",") if len(arg) > 1 else ["nacre_a", "nacre_b", "nacre_c", "astrel_a", "astrel_b", "astrel_c"]
    for n in names:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        globals()[n]()
        house = n.split("_")[0]
        sk_.shoot(arg[0], n, SIDE[house], scale=float(arg[2]) if len(arg) > 2 else 1.)
        if len(arg) > 3 and arg[3] == "save":  # the file is built again on a coarser grid, light enough to open and keep
            bpy.ops.wm.read_factory_settings(use_empty=True)
            CFG["detail"] = .34
            globals()[n]()
            CFG["detail"] = 1.
            d = os.path.abspath(os.path.join(HERE, "..", "art", "ship", "houses", house, "v3"))
            bpy.context.preferences.filepaths.save_version = 0
            bpy.ops.wm.save_as_mainfile(filepath=os.path.join(d, n + "_round2.blend"), compress=True)
