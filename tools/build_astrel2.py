"""House Astrel's ship since 2026-12-29 (round two's design C, "from the Dividers", the user's pick): two long blade hulls of
unequal length that swing on bearings at one heavy stern.
  blender -b --factory-startup -P tools/build_astrel2.py -- [film | film_only]
then sh tools/ship_import.sh astrel2. What is made, and how: tools/ship_finish.py."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ship_finish import *
from build_house_round2 import *

ART = os.path.join(ROOT, "art", "ship", "houses", "astrel", "v3")
K = [(-7.7, 2.05, 1.18, -.98, 0, 3.4, 3.4), (-6.0, 2.25, 1.45, -1.16, 0, 3, 3), (-4.0, 1.95, 1.32, -1.10, 0, 2.6, 2.8), (-2.3, 1.45, .95, -.92, 0, 2.6, 2.8)]
CREST = [(-7.0, .36, 2.1, 1.0, 1.4, 3, 3, -.55), (-6.0, .56, 2.40, 1.0, 1.5, 2.8, 3, -.55), (-4.8, .46, 2.10, 1.0, 1.4, 2.6, 3, -.52), (-3.6, .18, 1.45, .9, 1.2, 2.4, 3, -.45)]
PIN = (1.60, -2.9)  # the bearings
DRUM = [(-.45, .74), (.12, .78), (.24, .66), (.30, .60)]
ENG = ((0, .52), (1.25, .50), (-1.25, .50))
LEGF, LEGB = ((2.28, 2.6, -.20), (.13, .30, .74)), ((1.35, -5.8, 0), (.16, .32, .98))
nm = {1: "_R", -1: "_L"}


def blade_k(s):
    E = -.75 * s
    return E, [(-5.0, .55, .75, -.80, 0, 2.6, 2.6, 1.42 * s), (-2.6, .92, 1.18, -1.12, 0, 2.0, 2.1, 1.66 * s), (1.0, .82, 1.08, -1.20, 0, 1.75, 1.9, 2.10 * s), (5.0, .60, .66, -1.08, -.1, 1.75, 2.0, 2.55 * s), (8.0 + E, .36, .02, -.92, -.36, 2, 3, 2.80 * s)]


def high(grp, bake):
    """The detailed ship. bake: only what the maps are taken from (no left-hand twins)."""
    def main(s):
        s.hangar(-6.4, -4.6, .47, .58, depth=.40, frame=2)
        belt(s, -7.1, -2.7, 0, .05, depth=.12, bars=.42)
        s.ports(-7.0, -3.2, .20, .42, (.24, .14), m=0)
        s.ports(-7.0, -3.2, .78, .42, (.24, .14), m=0)
        worn(2, 1.5, 1.0, back=.20, wave=.03)(s)
        s.paint(s.y < -7.3, 2)
        s.paint(s.y > -2.62, 2)
    with grp("Hull"):
        hull("main", K, A, main, wells=((.10, .75), (.12, .8)))
        machinery("m1", K, -7.0, -2.8, 0, .045, MA, n=200, size=.07, lift=-.11, high=.09, seed=1)
        hull("crest", CREST, A, lambda s: (s.slot(s.rect(-6.6, -4.4, .26, .30), .05, 3, .02, 2, .01), worn(9, .8, .6, back=.24, wave=0)(s)), ny=500, nr=440, bow=.2, stern=.1)
    with grp("Bay"):
        mouth("bay", 0, -2.38, .0, .62, .50, ["bronze", "dark", "glow_a"], power=4, depth=.65, length=.3, vanes=3)
    for s in ((1,) if bake else (1, -1)):
        E, B = blade_k(s)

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
        with grp("Blade" + nm[s]):
            hull("blade", B, A, blade, ny=1500, nr=640, stern=.3, wells=(None, (.08, .6)))
            d = hull("bearing", [(y, r, r, -r, 0, 2, 2) for y, r in DRUM], BZ,
                     lambda k: (k.slot(k.rect(-.30, .02, -.1, 1.1), .05, 3), k.vents(k.rect(-.30, .02, -.1, 1.1), .14, "s", m=1)), ny=160, nr=500)
            move(d, lambda V: np.stack([V[:, 0] + PIN[0] * s, -V[:, 2] + PIN[1], V[:, 1] * .75 + .98], 1))
            move(hull("cap", [(0, .50, .50, -.50, 0, 2, 2), (.10, .46, .46, -.46, 0, 2, 2)], ["hull"], ny=20, nr=160), lambda V: np.stack([V[:, 0] + PIN[0] * s, -V[:, 2] + PIN[1], V[:, 1] + 1.18], 1))
        with grp("Gun" + nm[s]):
            mouth("gunb", 2.80 * s, 7.92 + E, -.44, .16, .24, ["gun", "dark", "dark"], power=3, depth=.6, length=.9, vanes=0)
        for p, ((x, y, z), (a, b_, c)) in (("LegF", LEGF), ("LegB", LEGB)):
            with grp(p + nm[s]):
                boxes("leg", [(x * s, y, z + .06), (x * s, y, z - c + .07)], [(a * .7, b_ * .7, c - .06), (a, b_, .07)], ["gun"])
    for x, w in ENG:
        if x < 0 and bake:
            continue
        with grp("Bell" + ("_C" if x == 0 else nm[np.sign(x)])):
            engine("eng", x, -7.80, .08, w, .62, ["bronze", "dark", "eng_a"], power=3.4, length=.5, vanes=3)


BELL = [(.53, 0), (.53, .99), (.10, .97), (0, .80), (.09, .70), (.62, .50), (.62, 0)]


def low(L):
    L.part("Hull")
    L.loft("main", K, [-7.7, -7.3, -6.9, -6.4, -6.0, -5.5, -5.0, -4.5, -4.0, -3.5, -3.0, -2.6, -2.3], 16, wells=((.10, .75), (.12, .8)))
    L.loft("crest", CREST, [-7.0, -6.98, -6.9, -6.8, -6.4, -6.0, -5.6, -5.2, -4.8, -4.4, -4.1, -3.8, -3.7, -3.63, -3.6], 9, bow=.2, stern=.1, share=.7)
    L.part("Bay", (0, -2.7, 0))
    L.lathe("bay", [(-y * (1 if y != .53 else .62), r) for y, r in BELL], (0, -2.38, 0), 24, power=4, wh=(.62, .50), halves=True, share=.4)
    for s in (1, -1):
        E, B = blade_k(s)
        t = s < 0
        L.part("Blade" + nm[s], (PIN[0] * s, PIN[1], 0))
        ys = np.array([-5.0, -4.9, -4.6, -3.9, -3.2, -2.6, -2.0, -1.2, -.4, .4, 1.0, 1.9, 2.8, 3.8, 5.0, 6.0, 7.1, 8.0])
        ys = np.where(ys > 1, 1 + (ys - 1) * (7 + E) / 7, ys)
        L.loft("blade", B, ys, 14, stern=.3, wells=(None, (.08, .6)), sides=((s, "o"), (-s, "i")), twin=t)
        q = np.linspace(0, 2 * pi, 29) * s
        rows = [(-.45, 0), (-.45, .74), (.12, .78), (.24, .66), (.30, .60), (.265, .50), (.40, .46), (.40, 0)]
        L.grid(np.stack([np.stack([PIN[0] * s + r * np.cos(q) * s, PIN[1] + r * np.sin(q) * s, np.full(29, y * .75 + .98)], 1) for y, r in rows]), "drum", t, .5)
        L.part("Gun" + nm[s], (2.80 * s, 7.5 + E, -.44), "Blade" + nm[s])
        L.lathe("gun", [(-.9, 0), (-.9, 1.0), (-.1, .97), (0, .80), (-.1, .70), (-.6, .5), (-.6, 0)], (2.80 * s, 7.92 + E, -.44), 14, power=3, wh=(.16, .24), twin=t, share=.35)
        for p, ((x, y, z), (a, b_, c)), par in (("LegF", LEGF, "Blade" + nm[s]), ("LegB", LEGB, None)):
            L.part(p + nm[s], (x * s, y, z), par)
            L.box(p + "strut", (x * s, y, z + .06), (a * .7, b_ * .7, c - .06), None, t, .25)
            L.box(p + "foot", (x * s, y, z - c + .07), (a, b_, .07), None, t, .25)
    for x, w in ENG:
        s = np.sign(x)
        L.part("Bell" + {0: "_C", 1: "_R", -1: "_L"}[s], (x, -7.35, .08))
        L.lathe("bellc" if s == 0 else "bell", BELL, (x, -7.80, .08), 20, power=3.4, wh=(w, .62), twin=s < 0, halves=s == 0, share=.45)
        g = .40 * w
        for i, k_ in enumerate((-.5, 0, .5)):
            L.box("vane", (x, -7.80 + .34, .08 + k_ * (.62 - g)), (w - g * .9, .19, .035), None, not (s == 0 and i == 0), .2)


def look(c):
    """The paint lifted (its midnight is near black in the game), shade in the hollows, and a breath of cool light of its own."""
    s = (.52 + .48 * np.clip(c.ao * 1.1, 0, 1)) * (.62 + .38 * c.crev)
    lum = c.color.mean(-1, keepdims=True)
    warm = c.color[..., :1] > c.color[..., 2:] * 1.6
    col = np.where(lum > .22, c.color * [.80, .93, 1.16], np.where(warm, c.color * [1.15, 1.10, 1.05], c.color * [.78, .97, 1.46])) * s[..., None]
    lit = c.glow.max(-1, keepdims=True) > .05
    col = np.where(lit, c.glow * .25, col)
    emi = np.where(lit, c.glow, col * np.array([.06, .10, .19]))
    # (none on the engine mouths and the bay: their light follows the throttle and the fold, and their rims would flare with it)
    x, y, z = np.abs(c.pos[..., 0]), c.pos[..., 1], c.pos[..., 2]
    rim = ((y < -7.2) & (x < 1.78) & (np.abs(z - .08) < .64)) | ((y > -3.1) & (y < -2.3) & (x < .66) & (np.abs(z) < .53))
    emi = np.where(rim[..., None] & ~lit, 0, emi)
    return col, emi


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    finish(dict(name="astrel2", art=ART, high=high, low=low, look=look, k=.905, shift=(0, -.35, 0), ao=.7, metallic=.15, rough=.62, jpeg=70,
                far_drop=("Leg",), no_shade=("LegF_R", "LegF_L", "LegB_R", "LegB_L"), far_ratio=.85, do_film=bool(a), film_only="film_only" in a))
