"""House Nacre's ship since 2026-12-29 (round two's design A, "from the Bloom", the user's pick): four armour plates that part
round a lit throat with the main gun in it. Changed from the design: the stern is an engine block that flows out of the hull.
  blender -b --factory-startup -P tools/build_nacre2.py -- [film | film_only]
then sh tools/ship_import.sh nacre2. What is made, and how: tools/ship_finish.py."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ship_finish import *
from build_house_round2 import *
import ship_hull_kit as kit

ART = os.path.join(ROOT, "art", "ship", "houses", "nacre", "v3")
K = [(-7.7, 1.56, 1.50, -.72, .42, 4, 4), (-6.2, 1.66, 1.55, -.86, .38, 3.5, 3.5), (-4.4, 1.60, 1.44, -.98, .28, 2.9, 2.9), (-2.4, 1.42, 1.18, -1.04, .10, 2.5, 2.5),
     (0, 1.28, .98, -1.02, 0, 2.2, 2.2), (3.7, 1.35, 1.0, -1.15, 0, 2.2, 2.2)]
HOOD = [(-3.9, 1.50, 1.42, -.9, .24, 2.6, 2.6), (-1.4, 1.60, 1.38, -1, .1, 2.3, 2.3), (1.6, 1.85, 1.6, -1.4, .05, 2.2, 2.2), (4.6, 1.95, 1.72, -1.5, .1, 2.3, 2.2), (8.0, 1.34, 1.18, -.8, .35, 2.6, 2.2)]
CHEEK = [(-2.1, 1.46, 1.2, -1.08, .05, 2.4, 2.4), (1.0, 1.75, 1.42, -1.45, 0, 2.2, 2.2), (4.0, 1.98, 1.5, -1.62, 0, 2.2, 2.2), (6.5, 1.78, 1.2, -1.55, 0, 2.2, 2.2)]
KEEL = [(-1.2, 1.36, 1, -1.10, 0, 2.2, 2.2), (2.2, 1.75, 1.45, -1.62, 0, 2.2, 2.2), (5.1, 1.82, 1.2, -1.82, 0, 2.2, 2.2)]
CREST = [(-3.4, .22, 1.55, .7, 1.0, 2.6, 2.6, .42), (-2.4, .42, 1.90, .7, 1.1, 2.4, 3, .42), (-1.2, .44, 1.93, .8, 1.1, 2.4, 3, .42), (.6, .16, 1.66, 1.0, 1.2, 2.4, 3, .42)]
GUN = [(3.05, .62, .60, -.60, 0, 2, 2), (3.6, .62, .60, -.60, 0, 2, 2), (4.3, .56, .54, -.54, 0, 2, 2), (4.5, .33, .33, -.33, 0, 2, 2), (6.2, .30, .30, -.30, 0, 2, 2), (6.25, .38, .38, -.38, 0, 2, 2), (6.75, .36, .36, -.36, 0, 2, 2)]
e_hood = lambda u, s: (0 * u, .12 + .275 * sst(0, .48, u) - .15 * sst(.70, 1, u))
e_cheek = lambda u, s: (.455 + .10 * (1 - sst(0, .5, u)), .715 - .06 * (1 - sst(0, .4, u)) - .07 * sst(.7, 1, u))
e_keel = lambda u, s: (.755 + .10 * (1 - sst(0, .5, u)), .985 + 0 * u)
ENG = ((0, .42, .68, .40), (.96, .38, .58, .40), (-.96, .38, .58, .40))
RAIL = [(q, [[.93 * np.cos(q), 3.6, .86 * np.sin(q) - .05], [.86 * np.cos(q), 4.6, .8 * np.sin(q) - .05], [.64 * np.cos(q), 5.5, .60 * np.sin(q)]]) for q in np.arange(6) * pi / 3 + pi / 6]
RAMS = {"Hood": (.20, -3.6, .17), "Cheek_R": (.52, -1.9, .165), "Cheek_L": (.52, -1.9, .165), "Keel_R": (.84, -1.1, .13), "Keel_L": (.84, -1.1, .13)}  # where round, the hinge, how far the plate opens
LEG = ((.78, -5.7, .14), (.16, .30, .84))  # centre and half sizes of the leg stowed in the hull
VENT = (.75, 2.35)


def rams(part):
    """The arms on a plate: through the hull's skin, long enough inside that none comes out when the plate opens."""
    out = []
    a, hinge, wide = RAMS[part]
    for y in (.5, 2.3):
        deep = (y - hinge) * wide + .08
        for sd in ((1, -1) if part == "Hood" else (1 if part.endswith("R") else -1,)):
            P, n_, t_, b_ = at(K, y, a, sd)
            out.append((P[0] - n_[0] * deep, P[0] + n_[0] * .56 + t_[0] * .25, sd))
    return out


def band(y):
    c = curve(K, np.linspace(y, y + .26, 3))
    return [(yy, r[0] + .035, r[1] + .035, r[2] - .035, *r[3:6]) for yy, r in zip(np.linspace(y, y + .26, 3), c)]


def high(grp, bake):
    """The detailed ship. bake: only what the maps are taken from (no left-hand twins)."""
    sides = (1,) if bake else (1, -1)
    nm = {1: "_R", -1: "_L"}

    def core(s):
        belt(s, -6.3, -2.2, .445, .555)
        belt(s, -7.0, 3.4, .0, .035, depth=.09, bars=.42)
        s.ports(-6.2, -2.4, .30, .42, (.20, .13), m=0)
        s.ports(-6.2, -2.4, .70, .42, (.20, .13), m=0)
        for y in (-7.0, -6.6, -6.2):
            s.slot(s.rect(y - .13, y + .13, .16, .27, rake=.15), .08, 3)
        grown(1.9, .7, .07, 2)(s)
        s.paint((s.y > 1.2) & (s.free > .5), 2)
        s.paint(s.y < -7.3, 2)
    with grp("Hull"):
        hull("core", K, N, core, wells=((.10, .75), None))
        machinery("m1", K, -6.2, -2.3, .455, .545, MN, n=260, size=.07, lift=-.13, high=.08, seed=1)
        machinery("m2", K, 1.2, 3.5, .0, 1, MN, n=420, size=.10, high=.10, seed=2)
        for q, P in RAIL:
            bar("rail", spline(P, 60), .07, .11, ["gun"], up=(np.cos(q), 0, np.sin(q)))
    with grp("Throat"):
        hull("fire", [(3.7, .92, .84, -.92, -.04, 2, 2), (3.98, .92, .84, -.92, -.04, 2, 2), (4.02, .60, .56, -.62, -.04, 2, 2)], ["glow_n"], ny=30, nr=200)
        move(lens("throat", 1.12, ["frame", "glow_n"], rings=2), lambda V: V * [1, 1, .92] + [0, 3.75, -.05])
    with grp("Gun"):
        hull("gun", GUN, ["gun", "dark", "frame"], lambda s: s.slot(s.rect(4.75, 6.1, .18, .32, rnd=.05), .08, 1), ny=300, nr=160)
        mouth("bore", 0, 6.78, 0, .30, .30, ["gun", "dark", "glow_n"], power=2, depth=.7, length=.2, vanes=0)

    def hood(s):
        s.ports(-1.5, 5.6, .235, .52, (.26, .15), m=0)
        s.slot(s.rect(-3.0, 5.2, -.01, .022), .07, 3, .03, 2, .02)
        collar(s, 2.1, .12, .20)
        grown(2.9, 1.05, .10, 3)(s)
        s.paint(s.e < .10, 1)

    def cheek(s):
        s.hangar(-.2, 1.5, .50, .62, depth=.12)
        s.ports(2.1, 5.9, .47, .42, (.2, .13), m=0)
        grown(2.3, -.7, .08, 5)(s)
        s.paint(s.e < .09, 1)

    def keel(s):
        grown(2.0, -.8, .085, 7)(s)
        s.paint(s.e < .09, 1)

    def arms(part):
        for a, b_, sd in rams(part):
            bar("ram", np.linspace(a, b_, 12), .07, .10, ["gun"])
    with grp("Hood"):
        shell("hood", HOOD, N, e_hood, .20, hood, ny=1300, na=1000, off=.05)
        hull("crest", CREST, N, lambda s: (s.slot(s.rect(-2.7, -.3, .27, .31), .05, 3, .02, 2, .01), grown(1.0, .5, .05, 9, plate=False)(s)), ny=500, nr=440, bow=.3, stern=.2)
        arms("Hood")
    for s in sides:
        with grp("Cheek" + nm[s]):
            shell("cheek", CHEEK, N, e_cheek, .18, cheek, ny=1000, na=460, off=.05, side=s)
            arms("Cheek" + nm[s])
        with grp("Keel" + nm[s]):
            shell("keel", KEEL, N, e_keel, .18, keel, ny=800, na=360, off=.05, side=s)
            arms("Keel" + nm[s])
        with grp("Leg" + nm[s]):
            (x, y, z), (a, b_, c) = LEG
            boxes("leg", [(x * s, y, z + .06), (x * s, y, z - c + .07)], [(a * .7, b_ * .7, c - .06), (a, b_, .07)], ["gun"])
    for x, w, h, z in ENG:
        if x < 0 and bake:
            continue
        with grp("Bell" + ("_C" if x == 0 else nm[np.sign(x)])):
            engine("eng", x, -7.80, z, w, h, ["frame", "dark", "eng_n"], power=3, length=.45, vanes=2)
    with grp("VentGlow"):
        for y in VENT:
            hull("vent", band(y), ["glow_n"], ny=8, nr=160)


BELL = [(.48, 0), (.48, .99), (.10, .97), (0, .80), (.09, .70), (.62, .50), (.62, 0)]


def low(L):
    L.part("Hull")
    L.loft("core", K, [-7.7, -7.35, -6.9, -6.2, -5.6, -5.0, -4.4, -3.7, -3.0, -2.4, -1.6, -.8, 0, 1.2, 2.5, 3.7], 16, wells=((.10, .75), None), share=1.)
    for i, (q, P) in enumerate(RAIL):
        P = np.array(P)
        U = np.array([np.cos(q), 0, np.sin(q)])
        W = np.array([-np.sin(q), 0, np.cos(q)])
        ring = [(-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1)]
        rows = [[p + W * a * .07 * g + U * b_ * .11 * g for a, b_ in ring] for p, g in zip([P[0], P[0], P[1], P[2], P[2]], [0, 1, 1, 1, 0])]
        L.grid(rows, "rail", i > 0, .3)
    L.part("Throat", (0, 3.7, -.05))
    L.lathe("throat", [(-.45, 0), (-.45, 1.165), (.16, 1.165), (.20, 1.10), (.17, 1.04), (.28, .92), (.32, .60), (.1, .55), (.1, 0)], (0, 3.75, -.05), 28, .92, halves=True, share=.6)
    L.part("Gun")
    L.lathe("gun", [(3.05, 0), (3.05, .62), (3.6, .62), (4.3, .55), (4.5, .33), (6.2, .30), (6.25, .38), (6.78, .355), (6.78, .24), (6.35, .19), (6.35, 0)], (0, 0, 0), 20, .98, halves=True, share=.55)
    L.part("Hood", (0, -3.6, 1.15))
    L.shell("hood", HOOD, [-3.9, -3.75, -3.3, -2.7, -2.1, -1.5, -.8, 0, .8, 1.6, 2.4, 3.2, 4.0, 4.8, 5.6, 6.3, 7.0, 7.5, 7.86, 8.0], e_hood, .20, .05, 13)
    L.loft("crest", CREST, [-3.4, -3.37, -3.3, -3.2, -2.8, -2.4, -2.0, -1.6, -1.2, -.6, 0, .3, .45, .55, .6], 9, bow=.3, stern=.2, share=.7)

    def arms(part, twin):
        for i, (a, b_, sd) in enumerate(rams(part)):
            T_ = (b_ - a) / np.linalg.norm(b_ - a)
            X = np.cross(T_, (0, 1, 0))
            X /= np.linalg.norm(X)
            L.box("ram", (a + b_) / 2, (.07, .10, np.linalg.norm(b_ - a) / 2), [X, np.cross(T_, X), T_], twin or i > 0, .25)
    arms("Hood", False)
    for s, n_ in ((1, "_R"), (-1, "_L")):
        L.part("Cheek" + n_, (1.35 * s, -1.9, 0))
        L.shell("cheek", CHEEK, [-2.1, -1.97, -1.5, -1.0, -.4, .2, .9, 1.7, 2.5, 3.3, 4.1, 4.9, 5.7, 6.37, 6.5], e_cheek, .18, .05, 8, sides=((s, "c"),), twin=s < 0)
        arms("Cheek" + n_, True)
    for s, n_ in ((1, "_R"), (-1, "_L")):
        L.part("Keel" + n_, (.3 * s, -1.1, -1.0))
        L.shell("keel", KEEL, [-1.2, -1.07, -.6, 0, .7, 1.5, 2.3, 3.1, 4.0, 4.97, 5.1], e_keel, .18, .05, 7, sides=((s, "k"),), twin=s < 0, share=.6)
        arms("Keel" + n_, True)
    for x, w, h, z in ENG:
        s = np.sign(x)
        L.part("Bell" + {0: "_C", 1: "_R", -1: "_L"}[s], (x, -7.35, z))
        L.lathe("bellc" if s == 0 else "bell", BELL, (x, -7.80, z), 20, power=3, wh=(w, h), twin=s < 0, halves=s == 0, share=.45)
        g = .40 * min(w, h)
        for i, k_ in enumerate((-1 / 3, 1 / 3)):  # (upright mouths: the vanes lie across)
            L.box("vane", (x, -7.80 + .34, z + k_ * (h - g)), (w - g * .9, .19, .035), None, not (s == 0 and i == 0), .2)
    for s, n_ in ((1, "_R"), (-1, "_L")):
        (x, y, z), (a, b_, c) = LEG
        L.part("Leg" + n_, (x * s, y, z))
        L.box("strut", (x * s, y, z + .06), (a * .7, b_ * .7, c - .06), None, s < 0, .25)
        L.box("foot", (x * s, y, z - c + .07), (a, b_, .07), None, s < 0, .25)
    L.part("VentGlow")
    for i, y in enumerate(VENT):
        L.loft("vent", band(y), [y, y + .26], 8, twin=i > 0, share=.12)


def look(c):
    """The paint, a little shade in the hollows, and Nacre's own faint cool light (without it the game's warm sun browns it)."""
    s = (.50 + .50 * np.clip(c.ao * 1.1, 0, 1)) * (.62 + .38 * c.crev)
    lum = c.color.mean(-1, keepdims=True)
    col = np.where(lum > .12, c.color * [.84, 1.04, 1.20], c.color * 1.25) * s[..., None]
    lit = c.glow.max(-1, keepdims=True) > .05
    col = np.where(lit, c.glow * .25, col)
    emi = np.where(lit, c.glow, col * np.array([.075, .085, .125]))
    # (none on the engine mouths and the throat: their light follows the ship, and their rims would flare with it)
    x, y, z = np.abs(c.pos[..., 0]), c.pos[..., 1], c.pos[..., 2]
    rim = ((y < -7.2) & (x < 1.36) & (np.abs(z - .40) < .70)) | ((y > 3.2) & (y < 4.1) & (np.hypot(x, z) < 1.2))
    emi = np.where(rim[..., None] & ~lit, 0, emi)
    return col, emi


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    finish(dict(name="nacre2", art=ART, high=high, low=low, look=look, k=.94, shift=(0, 0, 0), ao=.7, metallic=.1, rough=.62, jpeg=70,
                far_drop=("Leg", "VentGlow"), no_shade=("Leg_R", "Leg_L", "VentGlow"), far_ratio=.85, do_film=bool(a), film_only="film_only" in a))
