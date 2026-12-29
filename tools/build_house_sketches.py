"""Rough shapes for the new Nacre and Astrel house ships, three each, for the user to pick from (2026-12-29).
blender -b --factory-startup -P tools/build_house_sketches.py -- <picture dir> [name,name] [scale of the pictures]
Names: nacre_a nacre_b nacre_c astrel_a astrel_b astrel_c. Each saves art/ship/houses/<house>/v3/<name>.blend"""
import bpy, sys, os
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from ship_sketch import *
pi = np.pi


def sst(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def nacre_a():
    """The Bloom: a great furling trumpet, its mouth five rolled petals round a lit throat, its stem trailing to a tendril."""
    C = spline([(0, 8.4, .5), (0, 5.4, .25), (0, 2.4, .0), (0, -.6, -.25), (0, -3.6, -.2), (0, -6.6, .5), (0, -9.4, 1.9), (0, -11.6, 3.9), (0, -12.6, 6.0)], 1200)
    ln = np.r_[0, np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))]
    A, B = frames(C)
    m = 1000
    th = np.linspace(0, 2 * pi, m, endpoint=False)[None]
    pet = (1 - np.abs((2.5 * (th - pi / 2) / pi + .5) % 1 - .5) * 2) ** 1.25  # 1 at a petal's middle, one of them on top
    nf, nt = 260, 420
    e = np.linspace(0, 1, nf)[:, None]

    def wall(x, inside):
        """x = 0 far down the stem, 1 = the petal's edge: how far back from the mouth, and the radius."""
        back = 8.2 * (1 - x) ** 1.05 + 1.9 * (1 - pet) * x ** 3  # cut back between the points
        r = 1.18 + .55 * x + (1.65 + 1.5 * pet) * x ** 3.0
        roll = 1.7 * sst(.80, 1.12, x) * pet  # the points roll back
        tw = .85 * (1 - x) ** 1.2
        fold = np.abs(np.cos(2.5 * (th - pi / 2 + tw))) ** .5
        fine = np.abs(np.sin(30 * (th + tw))) ** .7
        k = 1 - (.22 * (1 - fold) + .034 * (1 - fine) * (1 - sst(.62, 1.0, x))) * (1 - .45 * x)
        d = .30 * (1 - .5 * x) if inside else 0
        return back + roll - d * .9 * sst(.35, .9, x), r * k - d, 1 - fold, 1 - fine
    # outside: stem from the tendril's tip to the throat, then the flare
    b1, r1, f1, g1 = wall(e, False)
    b2, r2, f2, g2 = wall(1 - e * .93, True)
    x = np.linspace(1, 0, nt + 1)[:-1, None]
    bs = b1[:1] + (ln[-1] - b1[:1]) * x
    tw = .85 + 1.5 * x
    fold = np.abs(np.cos(2.5 * (th - pi / 2 + tw))) ** .5
    fine = np.abs(np.sin(30 * (th + tw))) ** .7
    rs = (1.16 * (1 - x) ** .95 + .02) * (1 - .22 * (1 - fold) - .034 * (1 - fine))
    back = np.vstack([bs, b1, b2, b2[-1:]])
    r = np.vstack([rs, r1, r2, 0 * r2[-1:]])
    P = np.stack([np.interp(back, ln, C[:, k]) for k in range(3)], -1)
    U = np.stack([np.interp(back, ln, A[:, k]) for k in range(3)], -1)
    W = np.stack([np.interp(back, ln, B[:, k]) for k in range(3)], -1)
    V = P + U * (r * np.cos(th))[..., None] - W * (r * np.sin(th))[..., None]
    n = nt + nf
    fo = np.vstack([1 - fold, f1])
    idx = np.zeros(r.shape, int)
    idx[:n] = np.where(fo > .62, 1, 0)
    y = (1 - e * .93) * np.ones((1, m))
    idx[n:n + nf] = np.where(y < .24, 3, np.where((f2 > .66) | (g2 > .25 + 1.1 * sst(.45, .85, y)), 2, np.where(y < .955, 1, 0)))
    idx[-2:] = 3
    mesh("bloom", V.reshape(-1, 3), grid_faces(len(r), m), ["pearl", "mauve", "plum", "glow_n"], idx[:-1].ravel())


def nacre_b():
    """The Antler: one body grown into two great branching horns, glass buds nursed between them."""
    C = [spline([(0, 8.4, -1.25, .05), (0, 7.0, -.65, .42), (0, 4.8, -.1, .84), (0, 1.8, .1, 1.22), (0, -1.2, .1, 1.18), (0, -4, .15, .78),
                 (0, -6.4, .45, .34), (0, -8.2, .9, .05)], 61)]
    horn = [
        [(.35, 2.6, .5, .95), (1.5, 1.8, 1.35, .74), (2.9, .4, 2.5, .60), (4.0, -1.7, 3.9, .52), (4.5, -4.2, 5.4, .43), (4.2, -6.8, 6.7, .30), (3.3, -9.2, 7.5, .05)],
        [(2.0, 1.35, 1.7, .52), (3.0, 2.3, 2.1, .38), (3.7, 3.8, 2.9, .26), (3.8, 5.4, 4.1, .04)],
        [(3.4, -.4, 3.0, .50), (4.3, .3, 3.9, .38), (4.8, 1.2, 5.2, .27), (4.6, 2.2, 6.9, .04)],
        [(4.3, -2.7, 4.6, .42), (5.0, -2.5, 5.8, .32), (5.3, -2.0, 7.2, .22), (4.9, -1.3, 8.8, .04)],
        [(4.45, -5.2, 6.0, .34), (4.9, -5.4, 7.2, .25), (4.9, -5.3, 8.4, .17), (4.4, -4.9, 9.6, .035)],
        [(.7, -3.0, .1, .55), (1.7, -4.0, -.35, .36), (2.5, -5.6, -.7, .22), (2.7, -7.4, -.7, .03)],
    ]
    for sgn in (1, -1):
        for c in horn:
            q = np.array(c, float)
            q[:, 0] *= sgn
            C.append(spline(q, 35))

    def f(x, Y, Z):
        d = None
        for q in C:
            e = None
            for a, b in zip(q[:-1:2], q[2::2]):
                if min(a[0], b[0]) - 1.8 < x < max(a[0], b[0]) + 1.8:
                    g = cone(x, Y, Z, a[:3], b[:3], a[3], b[3])
                    e = g if e is None else np.minimum(e, g)
            if e is not None:
                d = e if d is None else smin(d, e, .55)
        return np.full_like(Y, 1.) if d is None else d
    V, F = sdf_mesh((-6.6, -9.8, -2.2), (6.6, 8.8, 10.2), .05, f)
    fn = np.cross(V[F[:, 2]] - V[F[:, 0]], V[F[:, 3]] - V[F[:, 1]])
    N = np.stack([sum(np.bincount(F[:, k], fn[:, c], len(V)) for k in range(4)) for c in range(3)], 1)
    N /= np.linalg.norm(N, axis=1)[:, None] + 1e-9
    if np.einsum("ij,ij->", V[F[:, 0]], fn) < 0:
        N = -N
    # long grooves that wind with each branch, faded where branches meet
    best, sec = np.full(len(V), 1e9), np.full(len(V), 1e9)
    gr, rad = np.zeros(len(V)), np.zeros(len(V))
    for i, q in enumerate(C):
        A, B = frames(q[:, :3], (1, 0, .001) if i else (0, 0, 1))
        d = np.stack([np.linalg.norm(V - p[:3], axis=1) - p[3] for p in q], 1)
        j, dm = d.argmin(1), d.min(1)
        w = V - q[j, :3]
        ang = np.arctan2(np.einsum("ij,ij->i", w, B[j]), np.einsum("ij,ij->i", w, A[j]))
        g = np.abs(np.sin((26 if i == 0 else 12) * .5 * ang + (0 if i == 0 else 2.2 * j / len(q) * pi))) ** .6
        new = dm < best
        sec = np.where(new, best, np.minimum(sec, dm))
        best, gr, rad = np.where(new, dm, best), np.where(new, g, gr), np.where(new, q[j, 3], rad)
    dep = (1 - gr) * sst(.02, .28, sec - best)
    V = V - N * (dep * .16 * rad)[:, None]
    mesh("body", V, F, ["pearl", "mauve"], (dep[F].mean(1) > .62) | (rad[F].mean(1) < .11))
    # long blisters of grown glass sunk in the back, in the cradle of the horns
    for i, (y0, y1, z, r) in enumerate([(3.9, .2, .78, .66), (.9, -3.2, 1.02, .80), (-2.5, -6.2, .72, .50)]):
        P = spline([(0, y0, z - .35), (0, y0 * .6 + y1 * .4, z), (0, y1, z + .25)], 120)
        t = np.linspace(0, 1, 120)
        q = r * np.sqrt(np.clip(1 - (2 * t - 1) ** 2, 0, 1)) * (1.1 - .5 * t) + .004
        tube("glass%d" % i, P, q, q, ["bud", "plum"], .10, 14, 196, mask=lambda t, th, g: g < .3)


def nacre_c():
    """The Egg Case: a ribbed purse lit from inside, its four corners drawn out into long curling horns."""
    side = np.array([(1.0, 10.6, -1.9, .03), (2.5, 10.1, -1.2, .18), (3.7, 8.5, -.45, .34), (3.8, 6.6, .0, .50), (3.35, 4.8, .1, .64), (3.2, 3.2, 0, .74),
                     (3.6, .2, 0, .80), (3.3, -2.8, 0, .74), (3.35, -4.4, .05, .64), (4.2, -6.4, .4, .52), (5.1, -8.6, 1.4, .38),
                     (5.1, -10.8, 3.0, .26), (3.9, -12.4, 4.6, .14), (2.3, -12.5, 5.5, .03)], float)
    for sgn in (1, -1):
        q = spline(side * [sgn, 1, 1, 1], 520)
        tube("horn%d" % sgn, q[:, :3], q[:, 3], q[:, 3] * 1.12, ["pearl", "mauve"], .15, 14, 168, mask=lambda t, th, g: g < .3)
    q = spline(side, 900)
    n, m, K = 420, 640, 9
    v = np.linspace(0, 1, n)[:, None]
    s = np.linspace(-1, 1, m)[None]
    yf = 5.3 - 1.9 * (1 - s ** 2) ** .8
    yb = -4.8 + 1.7 * (1 - s ** 2) ** .8
    y = yb + (yf - yb) * v
    k = (q[:, 1] < 6.5) & (q[:, 1] > -6.5)
    x = s * np.interp(-y, -q[k, 1], q[k, 0])
    T = 2.1 * np.clip(1 - np.abs(2 * v - 1) ** 2.3, 0, 1) ** .72 * np.clip(1 - np.abs(s) ** 2.4, 0, 1) ** .6
    dep = 1 - np.abs(np.cos(K * .5 * pi * np.sign(s) * np.abs(s) ** .92)) ** .55
    fine = np.sin(K * 3.5 * pi * s) ** 2
    belly = np.exp(-(s / .55) ** 2) * sst(.10, .32, v) * (1 - sst(.70, .92, v))
    V = np.vstack([np.stack([x, y, sg * T * amp * (1 - .20 * dep - .012 * fine)], -1).reshape(-1, 3) for sg, amp in ((1, 1.), (-1, .8))])
    F = grid_faces(n, m, False)
    lit = ((dep > .40) * 1 + ((dep > .40) & (dep > 1.12 - .85 * belly)) * 1)[:-1, :-1].ravel()
    mesh("purse", V, np.vstack([F, F[:, ::-1] + n * m]), ["pearl", "mauve", "glow_n"], np.r_[lit, lit])


def astrel_a():
    """The Hourglass: two fluted bells wrung to a lit waist, a dial of the hours on each end. It turns over to fold."""
    m, H = 1200, 24
    Z = np.linspace(-6.2, 6.6, 700)  # (made 1.22 taller at the end)
    r = spline([(3.15, -6.2, 0), (3.42, -5.4, 0), (3.0, -3.9, 0), (1.75, -2.1, 0), (.72, -.75, 0), (.50, 0, 0), (.78, .8, 0), (1.95, 2.3, 0), (3.35, 4.2, 0), (3.85, 5.8, 0), (3.6, 6.6, 0)], 2000)
    R = np.interp(Z, r[:, 1], r[:, 0])

    def dial(rad, z0, sg):
        x = np.linspace(1, 0, 150)
        return np.stack([rad * x, z0 + sg * (.34 * np.sin(np.clip((1 - x) / .12, 0, 1) * pi) * (x > .88) - .55 * (1 - x ** 2) * (x <= .88) - .125 * (x <= .88))], 1)
    top, bot = dial(R[-1], Z[-1], 1), dial(R[0], Z[0], -1)[::-1]
    prof = np.vstack([bot, np.stack([R, Z], 1)[1:-1], top])
    nb, nw = 150, 698

    def fl(th, z):
        w = 1.15 * np.tanh(z / 2.6) + .10 * z  # the wringing, fastest at the waist
        return np.abs(np.sin(8 * (th + w))) ** .6

    def mod(rr, z, th, t):
        i = t * (len(prof) - 1)
        side = sst(nb + 25, nb + 130, i) * (1 - sst(nb + nw - 130, nb + nw - 30, i))
        k = 1 - .20 * side * (1 - fl(th, z))
        x = np.where(i < nb, i / (nb - 1), np.where(i >= nb + nw, 1 - (i - nb - nw) / 149, 9))
        cut = (1 - np.abs(np.sin(H * .5 * th)) ** .5) * sst(.22, .34, x) * (1 - sst(.76, .84, x))
        return rr * k, z + .35 * cut * np.where(i < nb, 1, -1)

    def mk(t, th):
        i = np.round(t * (len(prof) - 1))
        z = prof[i.astype(int).ravel(), 1][:, None]
        x = np.where(i < nb, i / (nb - 1), np.where(i >= nb + nw, 1 - (i - nb - nw) / 149, 9))
        cut = np.abs(np.sin(H * .5 * th)) ** .5
        end = np.where(x > .87, 1, np.where((cut < .52) & (x > .26) & (x < .82), 2, np.where(x > .20, 3, 1)))
        g = fl(th, z)
        waist = np.abs(z) < 2.3 - 1.2 * g
        return np.where(x < 2, end, np.where((g < .36) & (i > nb + 45) & (i < nb + nw - 50), np.where(waist, 4, 2), 0))
    g = lathe("glass", prof, mod, ["blue", "bronze", "night", "parch", "glow_a"], m, lambda t, th: np.where(np.isin(np.round(t * (len(prof) - 1)), np.r_[:nb + 22, nb + nw - 26:len(prof)]) & (mk(t, th) < 1), 1, mk(t, th)))
    set_co(g, co(g) * [1, 1, 1.22])
    turn([g], 17)


def astrel_b():
    """The Mirror: a fluted bowl holding a spun pool of dark quicksilver, a telescope, between two great claws."""
    out = spline([(.01, -11.0, 0), (.13, -9.6, 0), (.34, -7.8, 0), (.72, -6.0, 0), (1.45, -4.4, 0), (2.6, -3.0, 0), (3.75, -1.5, 0), (4.35, 0, 0), (4.5, 1.1, 0)], 320)[:, :2]
    b = np.linspace(0, pi, 30)
    lip = np.stack([4.24 + .26 * np.cos(b), 1.1 + .28 * np.sin(b)], 1)
    r = np.linspace(3.98, 1e-4, 240)
    pool = np.stack([r, -.55 + 1.15 * (r / 3.98) ** 2 + .07 * np.cos(r * 6.3) * (r / 4)], 1)
    prof = np.vstack([out, lip, pool])
    k0 = 320

    def fl(th, i):
        return np.abs(np.sin(12 * (th + .5 * (1 - i / k0)))) ** .55

    def mod(r, z, th, t):
        i = t * (len(prof) - 1)
        return r * (1 - .15 * sst(20, 120, i) * (1 - sst(k0 - 40, k0 - 12, i)) * (1 - fl(th, i))), z

    def mk(t, th):
        i = t * (len(prof) - 1)
        return np.where(i > k0 + 29, 3, np.where(i > k0 - 16, 1, np.where((i > 60) & (i < k0 - 26) & (fl(th, i) < .36), 2, np.where(i < 50, 1, 0))))
    obs = [lathe("bowl", prof, mod, ["blue", "bronze", "night", "mirror"], 1080, mk)]
    # two claws grown out of the bowl's flanks, their points nearly meeting where the mirror's light does
    q = spline([(.35, -7.6, 0), (1.35, -5.3, 0), (3.0, -3.3, 0), (4.5, -1.2, 0), (5.25, 1.2, 0), (5.2, 3.9, 0), (4.25, 6.4, 0), (2.55, 8.3, 0), (.35, 9.3, 0)], 360)
    t = np.linspace(0, 1, 360)
    w = 1.42 * np.sin(np.clip(t * .86 + .01, 0, 1) * pi) ** .9 * (1 - t ** 5) ** 1.2 * (1.05 - .35 * t) + .015
    for i in range(2):
        a = pi * i
        ca, sa = np.cos(a), np.sin(a)
        obs.append(tube("claw%d" % i, np.stack([q[:, 0] * ca, q[:, 0] * sa, q[:, 1]], 1), w, w * .56, ["bronze", "blue", "night"], .15, 10, 160,
                        up=(-sa, ca, 0), mask=lambda t, th, g: np.where(t > .80, 0, np.where(g < .3, 2, 1))))
    turn(obs, 34)


def astrel_c():
    """The Dividers: a navigator's compass. Two long curved legs from one hinge, points to the chart."""
    obs = []
    for sg in (1, -1):
        q = spline([(sg * .2, -6.6, 0, .50), (sg * 1.75, -5.2, 0, .82), (sg * 3.15, -2.8, 0, 1.22), (sg * 3.95, .2, 0, 1.12), (sg * 3.9, 3.2, -.05, .86),
                    (sg * 3.1, 6.2, -.1, .58), (sg * 1.85, 8.9, -.15, .32), (sg * .4, 11.2, -.2, .015)], 520)
        # a blade in section: thick outside, drawn to an edge within
        o = tube("leg%d" % sg, q[:, :3], q[:, 3] * .78, q[:, 3] * 1.0, ["blue", "bronze", "night"], .16, 12, 240,
                 mask=lambda t, th, g: np.where(t > .84, 1, np.where(np.abs(np.sin(th / 2) if sg < 0 else np.cos(th / 2)) < .16, 1, np.where(g < .3, 2, 0))))
        obs.append(o)
    # the hinge: a broad lens with the hours cut in its low dome
    H = 24
    x = np.linspace(0, 1, 160)
    up = np.stack([2.55 * x, np.where(x > .86, 1.12 - .55 * np.clip((x - .93) / .07, -1, 1) ** 2 * (x > .93) - .22 * np.clip((.93 - x) / .07, 0, 1) ** 2, 1.32 - .42 * (x / .86) ** 2)], 1)
    b = np.linspace(.12, pi, 160)
    dn = np.stack([2.55 * np.sin(b / 2 + pi / 2) ** .62 + 1e-5, .57 - 1.75 * np.sin(b / 2) ** 1.4], 1)
    prof = np.vstack([up, dn])

    def cut(th, x):
        return (1 - np.abs(np.sin(H * .5 * th)) ** .5) * sst(.24, .36, x) * (1 - sst(.74, .82, x))

    def mod(r, z, th, t):
        i = t * (len(prof) - 1)
        x = np.where(i < 160, i / 159, 0)
        g = np.abs(np.sin(H * .5 * th)) ** .55
        return r * (1 - .13 * (1 - g) * sst(165, 200, i)), z - .28 * cut(th, x)

    def mk(t, th):
        i = t * (len(prof) - 1)
        x = i / 159
        c = np.abs(np.sin(H * .5 * th)) ** .5
        return np.where(i > 166, np.where(c < .36, 2, 0), np.where(x > .855, 1, np.where((c < .5) & (x > .28) & (x < .80), 2, np.where(x > .22, 0, 3))))
    hinge = lathe("hinge", prof, mod, ["blue", "bronze", "night", "parch"], 960, mk)
    set_co(hinge, co(hinge) * [.92, 1.08, .9] + [0, -6.0, .42])
    obs.append(hinge)
    # the arc the legs swing on, marked in degrees
    a = np.linspace(-.545, .545, 420)
    e = np.sin(np.linspace(0, 1, 420) * pi) ** .12
    obs.append(tube("arc", np.stack([7.7 * np.sin(a), -6.0 + 7.7 * np.cos(a), 0 * a], 1), .42 * e + .01, .17 * e + .01, ["parch", "bronze"], 0, 2, 32,
                    up=(0, 1, 0), power=.7, mask=lambda t, th, g: (t * 48) % 1 < .16))
    turn(obs, 30)


SIDE = {"nacre": (.80, .55, 1), "astrel": (.35, .55, 1)}
if __name__ == "__main__":
    arg = sys.argv[sys.argv.index("--") + 1:]
    names = arg[1].split(",") if len(arg) > 1 else ["nacre_a", "nacre_b", "nacre_c", "astrel_a", "astrel_b", "astrel_c"]
    for n in names:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        globals()[n]()
        house = n.split("_")[0]
        d = os.path.abspath(os.path.join(HERE, "..", "art", "ship", "houses", house, "v3"))
        os.makedirs(d, exist_ok=True)
        shoot(arg[0], n, SIDE[house], scale=float(arg[2]) if len(arg) > 2 else 1.)
        # the file keeps a lighter mesh than the pictures (a tenth of the faces or so), to open and edit
        n_all = sum(len(o.data.loop_triangles) for o in bpy.data.objects if o.type == "MESH")
        for o in [o for o in bpy.data.objects if o.type == "MESH"]:
            m = o.modifiers.new("lighter", "DECIMATE")
            m.ratio = min(1, 160000 / n_all)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=m.name)
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(d, n + ".blend"), compress=True)
