"""Hull kit for rough capital ships: lofted hulls whose skin carries plates, seams, trenches, hangar mouths, gun ports and
grown layers as real relief, with engine blocks, ribs and trench machinery. Nose +Y, up +Z. Used by build_house_round2.py.

A hull is a table of stations along the ship, each (y, half width, top, bottom, beam height, top power, bottom power[, sideways]).
Powers are of the superellipse: 1 a diamond, 2 round, 4 nearly a box. Round the hull `a` runs from 0 at the top through the
beam to 1 at the bottom, in even steps of length, the same on both sides; `sd` is +1 to starboard (+X), -1 to port."""
import bpy, os, math
import numpy as np
from ship_sketch import mesh, grid_faces, spline, co, set_co

pi = np.pi
CFG = {"detail": 1.0}  # how fine the grids are; under .3 = plain blocks for outlines

PAL = {  # colour, rough, metal, glow colour, glow strength
    "pearl": ((.66, .465, .585), .38, 0, None, 0),
    "pearl2": ((.36, .20, .38), .42, 0, None, 0),
    "frame": ((.075, .06, .085), .5, .45, None, 0),
    "hull": ((.042, .052, .078), .5, .25, None, 0),
    "hull2": ((.40, .385, .35), .58, 0, None, 0),
    "bronze": ((.27, .165, .085), .45, .75, None, 0),
    "dark": ((.014, .014, .019), .6, .2, None, 0),
    "gun": ((.10, .10, .115), .45, .6, None, 0),
    "lens": ((.006, .010, .022), .06, .3, None, 0),
    "glow_n": ((.3, .05, .3), .5, 0, (.95, .16, .52), 1.9),
    "glow_a": ((.05, .1, .3), .5, 0, (.22, .48, 1.0), 2.0),
    "eng_n": ((.2, .04, .2), .5, 0, (.95, .18, .48), 2.0),
    "eng_a": ((.05, .1, .3), .5, 0, (.20, .42, 1.0), 2.0),
}


def fine():
    return CFG["detail"] >= .3


def sst(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mat(name):
    """Plain paint, worn a little: the vertex tint times a stretched noise."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    col, ro, me, gc, gs = PAL[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*col, 1)
    t = m.node_tree
    b = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Metallic"].default_value = me
    b.inputs["Roughness"].default_value = ro
    if gc:
        b.inputs["Base Color"].default_value = (*col, 1)
        b.inputs["Emission Color"].default_value = (*gc, 1)
        b.inputs["Emission Strength"].default_value = gs
        return m
    N, L = t.nodes.new, t.links.new
    at_ = N("ShaderNodeVertexColor")
    at_.layer_name = "tint"
    tc, mp = N("ShaderNodeTexCoord"), N("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (2.2, .55, 2.2)
    L(tc.outputs["Object"], mp.inputs[0])
    outs = []
    for sc, de, lo, hi, a, b_ in ((1.3, 8, .33, .66, .72, 1.10), (9, 6, .35, .62, .84, 1.04)):
        n1, r = N("ShaderNodeTexNoise"), N("ShaderNodeMapRange")
        n1.inputs["Scale"].default_value, n1.inputs["Detail"].default_value = sc, de
        for k, v in (("From Min", lo), ("From Max", hi), ("To Min", a), ("To Max", b_)):
            r.inputs[k].default_value = v
        L(mp.outputs[0], n1.inputs["Vector"])
        L(n1.outputs[0], r.inputs[0])
        outs.append(r.outputs[0])
    last = None
    for src in [at_.outputs[0]] + outs:
        x = N("ShaderNodeMixRGB")
        x.blend_type = "MULTIPLY"
        x.inputs[0].default_value = 1
        if last is None:
            x.inputs[1].default_value = (*col, 1)
        else:
            L(last, x.inputs[1])
        L(src, x.inputs[2])
        last = x.outputs[0]
    L(last, b.inputs["Base Color"])
    return m


def put(name, V, F, mats, idx=None, tint=None):
    """Mesh from arrays with the kit's materials and a vertex tint."""
    V, F = np.asarray(V, float), np.asarray(F, int)
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    vol = np.einsum("ij,ij->", a, np.cross(b, c))
    if F.shape[1] == 4:
        vol += np.einsum("ij,ij->", a, np.cross(c, V[F[:, 3]]))
    if vol < 0:
        F = F[:, ::-1]
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(V))
    me.vertices.foreach_set("co", V.ravel())
    n = F.shape[1]
    me.loops.add(F.size)
    me.loops.foreach_set("vertex_index", F.ravel().astype(np.int32))
    me.polygons.add(len(F))
    me.polygons.foreach_set("loop_start", (np.arange(len(F)) * n).astype(np.int32))
    for m in mats:
        me.materials.append(mat(m))
    if idx is not None:
        me.polygons.foreach_set("material_index", np.asarray(idx, np.int32))
    me.polygons.foreach_set("use_smooth", np.ones(len(F), bool))
    me.update(calc_edges=True)
    cc = np.ones((len(V), 4), np.float32)
    if tint is not None:
        tint = np.asarray(tint, float)
        cc[:, :3] = tint if tint.ndim == 2 else tint[:, None]
    at_ = me.color_attributes.new("tint", "FLOAT_COLOR", "POINT")
    at_.data.foreach_set("color", cc.ravel())
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def h1(*k):
    """A steady random number 0..1 for whole-number keys."""
    s = 0.
    for i, x in enumerate(k):
        s = s + np.asarray(x, float) * (127.1, 311.7, 74.7, 53.3)[i]
    s = np.sin(s) * 43758.5453
    return s - np.floor(s)


class Skin:
    """What a detail function draws on: y along the ship (m), a round it (0 top, 1 bottom), sd the side, s metres round."""

    def __init__(self, y, a, sd, per):
        self.y, self.a, self.sd, self.per = y, a, sd, per
        self.s = a * per
        self.d = np.zeros(y.shape)
        self.m = np.zeros(y.shape, int)
        self.t = np.ones(y.shape + (3,))
        self.cover = np.zeros(y.shape, bool)
        self.free = np.ones(y.shape)  # 0 where something is cut: plates leave it alone

    def paint(self, where, m=None, tint=None):
        if m is not None:
            self.m = np.where(where, m, self.m)
        if tint is not None:
            self.t = np.where(where[..., None], np.asarray(tint, float), self.t)

    def plates(self, length=1.1, width=.75, rake=.0, seam=.016, depth=.018, lift=.014, seed=1, where=True, tone=.10):
        """Hull plates in courses, each at its own height and tone. rake slants the courses."""
        w = np.broadcast_to(where, self.y.shape) & (self.free > .5)
        q = (self.y + rake * self.s) / length
        c = np.floor(q)
        cut = .5 + .28 * (h1(c, seed) - .5)  # uneven courses
        f = q - c
        sub = f > cut
        c2 = c * 2 + sub
        fl = np.where(sub, f - cut, f) * length
        fr = np.where(sub, 1 - f, cut - f) * length
        n = np.maximum(1, np.round(np.median(self.per) / width * (.7 + .6 * h1(c2, seed + 3))))
        p = self.a * n + h1(c2, seed + 7) * .5
        k = np.floor(p)
        g = p - k
        e = np.minimum(np.minimum(fl, fr), np.minimum(g, 1 - g) * self.per / n)
        r = h1(c2, k, seed + 11 + (self.sd > 0) * 2.7)
        up = (r > .62) * lift + (r > .86) * lift * .8
        line = 1 - sst(seam * .5, seam, e)
        self.d = np.where(w, self.d + up - (depth + up) * line, self.d)
        T = (1 - tone + 2 * tone * h1(c2, k, seed + 5)) * (1 - .18 * (1 - sst(seam, seam * 9, e))) * (1 - .55 * line)
        self.t = np.where(w[..., None], self.t * T[..., None], self.t)
        return e, r

    def layers(self, edge, step=.05, growth=0.):
        """Grown layers: edge is a height field; every whole number in it is the lip of one layer laid over the next."""
        k = np.floor(edge)
        f = edge - k
        self.d = self.d + step * (1 - f) ** .8 * self.free
        shade = (.50 + .50 * sst(0, .07, f)) * (1.06 - .20 * f)
        ring = 1 - growth * np.abs(np.sin(f * 21)) * sst(.0, .5, 1 - f)
        hue = np.stack([1 + .07 * np.sin(k * 2.1 + f * 3), 1 + .05 * np.sin(k * 1.3 + 2 + f * 4), 1 + .09 * np.sin(k * 1.7 + 4 + f * 2)], -1)
        self.t = self.t * (shade * ring)[..., None] * hue
        return f

    def rect(self, y0, y1, a0, a1, side=0, rake=0., rnd=0.):
        """Distance in metres inside the edge of a slot (negative outside); side 0 = both."""
        yy = self.y + rake * (self.s - (a0 + a1) / 2 * self.per)
        ey = np.minimum(yy - y0, y1 - yy)
        es = np.minimum(self.a - a0, a1 - self.a) * self.per
        e = np.minimum(ey, es)
        if rnd:
            qx, qy = np.maximum(rnd - ey, 0), np.maximum(rnd - es, 0)
            e = np.where((ey < rnd) & (es < rnd), rnd - np.hypot(qx, qy), e)
        return np.where((side == 0) | (self.sd == side), e, -9.)

    def slot(self, e, depth, m, frame=0., fm=None, fh=.03, wall=.02, tint=(1, 1, 1), clear=.03):
        """Cut a hole where e > 0, with a raised frame round it."""
        inn = sst(0, wall, e)
        if frame:
            fr = sst(-frame, -frame + wall, e) * (1 - inn)
            self.d = self.d * (1 - fr) + fh * fr
            self.paint(fr > .5, fm, (1, 1, 1))
        self.d = self.d * (1 - inn) - depth * inn
        self.paint(inn > .5, m, tint)
        self.free = np.where(e > -frame - clear, 0, self.free)

    def vents(self, e, pitch=.12, along="y", depth=.06, m=None):
        """Bars across a slot already cut."""
        q = (self.y if along == "y" else self.s) / pitch
        f = q - np.floor(q)
        b = sst(.08, .2, f) * (1 - sst(.5, .62, f)) * (e > .02)
        self.d = self.d + depth * b
        if m is not None:
            self.paint(b > .5, m)

    def ports(self, y0, y1, a, pitch, size, side=0, m=1, depth=.03):
        """A line of small closed covers (guns, clamps): regular detail that gives the scale."""
        n = max(1, int((y1 - y0) / pitch))
        f = (self.y - y0) / pitch
        k = np.floor(f)
        ey = size[0] / 2 - np.abs((f - k - .5) * pitch)
        es = size[1] / 2 - np.abs(self.s - a * self.per)
        e = np.where((k >= 0) & (k < n) & ((side == 0) | (self.sd == side)), np.minimum(ey, es), -9)
        # a shut cover standing a little proud in its own groove: never a dark hole, which would read as a window
        g = sst(-.035, -.02, e) * (1 - sst(-.006, .004, e))
        lid = sst(-.004, .010, e)
        self.d = self.d * (1 - np.maximum(g, lid)) - depth * .7 * g + .022 * lid
        self.paint(lid > .5, m, (.92, .92, .92))
        self.paint(g > .5, None, (.5, .5, .5))
        self.cover |= e > -.03
        self.free = np.where(e > -.05, 0, self.free)

    def hangar(self, y0, y1, a0, a1, side=0, depth=.5, dark=3, glow=4, frame=1, rake=0.):
        """A bay mouth: framed, ribbed inside, a thin line of light round the back of the frame."""
        e = self.rect(y0, y1, a0, a1, side, rake, .10)
        self.slot(e, depth, dark, .07, frame, .045)
        self.paint((e > .05) & (e < .085), glow)
        q = (self.y - y0) / ((y1 - y0) / max(2, round((y1 - y0) / .28)))
        rib = np.abs(q - np.floor(q) - .5) > .40
        self.d = np.where((e > .16) & rib, self.d + .10, self.d)


def full(K):
    return [list(r) + [0.] * (8 - len(r)) for r in K]


def curve(K, y):
    """Smooth reading of a station table at the given places, never overshooting."""
    K = np.asarray(full(K), float)
    K = K[np.argsort(K[:, 0])]
    x, V = K[:, 0], K[:, 1:]
    h = np.diff(x)[:, None]
    d = np.diff(V, axis=0) / h
    m = np.zeros_like(V)
    m[0], m[-1] = d[0], d[-1]
    if len(x) > 2:
        w1, w2 = 2 * h[1:] + h[:-1], h[1:] + 2 * h[:-1]
        with np.errstate(divide="ignore", invalid="ignore"):
            hm = (w1 + w2) / (w1 / d[:-1] + w2 / d[1:])
        m[1:-1] = np.where(d[:-1] * d[1:] > 0, hm, 0)
    i = np.clip(np.searchsorted(x, y) - 1, 0, len(x) - 2)
    H = np.diff(x)[i][:, None]
    t = (y - x[i])[:, None] / H
    return (2 * t ** 3 - 3 * t ** 2 + 1) * V[i] + (t ** 3 - 2 * t ** 2 + t) * H * m[i] + (-2 * t ** 3 + 3 * t ** 2) * V[i + 1] + (t ** 3 - t ** 2) * H * m[i + 1]


def section(C):
    """Half a section at every station, top to bottom, and the length run along it."""
    w, zt, zb, zc, nt, nb = C.T[:6]
    q = np.linspace(0, pi, 361)
    c, s = np.abs(np.sin(q)), np.cos(q)
    e = np.where(s >= 0, 2 / nt[:, None], 2 / nb[:, None])
    X = w[:, None] * c ** e
    Z = np.where(s >= 0, (zt - zc)[:, None], (zb - zc)[:, None]) * np.abs(s) ** e
    L = np.concatenate([np.zeros((len(w), 1)), np.cumsum(np.hypot(np.diff(X, axis=1), np.diff(Z, axis=1)), 1)], 1)
    return X, Z, L


def out_normals(P, i):
    N = np.cross(np.gradient(P, axis=1), np.gradient(P, axis=0))
    N /= np.linalg.norm(N, axis=2)[..., None] + 1e-9
    return -N if np.sum(N[i] * P[i] * [1, 0, 1]) < 0 else N


def hull(name, K, mats, detail=None, ny=1500, nr=880, bow=0., stern=0., wells=(None, None), well_m=(2, 3)):
    """A closed lofted hull. bow / stern: how far the end closes as a round nose (metres), 0 = a flat face.
    wells: (stern, bow), each (wall, depth) = that end is open, a dark bay behind a wall that thick, for engines or guns."""
    K = full(K)
    D = CFG["detail"]
    if D < 1:
        ny, nr = int(max(60, ny * D)), int(max(48, nr * D)) // 2 * 2
    ys = np.array([r[0] for r in K])
    y0, y1 = ys.min(), ys.max()
    y = np.linspace(y0, y1, ny)
    if bow:  # closer steps where it rounds off
        k = int(ny * .10)
        y = np.r_[np.linspace(y0, y1 - bow, ny - k, endpoint=False), y1 - bow + bow * np.sin(np.linspace(0, pi / 2, k))]
    C = curve(K, y)
    sc = np.ones(ny)
    if bow:
        t = np.clip((y - (y1 - bow)) / bow, 0, 1)
        sc *= np.sqrt(np.clip(1 - t ** 2, 0, 1)) * .98 + .02 * (1 - t) + .004
    if stern:
        t = np.clip(((y0 + stern) - y) / stern, 0, 1)
        sc *= np.sqrt(np.clip(1 - t ** 2, 0, 1)) * .98 + .02 * (1 - t) + .004
    X, Z, L = section(C)
    h = nr // 2
    a = np.linspace(0, 1, h + 1)
    XX, ZZ = np.empty((ny, h + 1)), np.empty((ny, h + 1))
    for i in range(ny):
        XX[i] = np.interp(a * L[i, -1], L[i], X[i])
        ZZ[i] = np.interp(a * L[i, -1], L[i], Z[i])
    # the whole ring: starboard down, port back up
    A = np.r_[a, a[-2:0:-1]][None] * np.ones((ny, 1))
    SD = np.r_[np.ones(h + 1), -np.ones(h - 1)][None] * np.ones((ny, 1))
    PX = np.concatenate([XX, -XX[:, -2:0:-1]], 1) * sc[:, None]
    PZ = np.concatenate([ZZ, ZZ[:, -2:0:-1]], 1) * sc[:, None]
    Y = y[:, None] * np.ones_like(PX)
    P = np.stack([PX, Y, PZ], -1)
    wrap = np.concatenate([P[:, -1:], P, P[:, :1]], 1)
    N = out_normals(wrap, ny // 2)[:, 1:-1]
    P = P + np.stack([C[:, 6], 0 * y, C[:, 3]], 1)[:, None]
    n, m = PX.shape
    sk = Skin(Y, A, SD, L[:, -1:] * np.ones_like(PX))
    if detail and fine():
        detail(sk)
        fade = sst(.86, .985, sc)[:, None] if (bow or stern) else 1.  # no relief on a rounded nose, where it would pinch
        P = P + N * (sk.d * fade)[..., None]
        if bow or stern:
            sk.t = .92 + (sk.t - .92) * fade[..., None]
    rows, I, tt = [P], [sk.m[:-1]], [sk.t]

    def well(ring, wall, depth, way):
        c_ = ring.mean(0)
        r = np.linalg.norm((ring - c_)[:, [0, 2]], axis=1).min()
        rim = c_ + (ring - c_) * (1 - wall / r)
        return np.stack([rim, rim + [0, way * depth * .06, 0], c_ + (rim - c_) * .96 + [0, way * depth, 0]])
    if wells[0]:
        rows.insert(0, well(P[0], *wells[0], 1)[::-1])
        I.insert(0, np.repeat([[well_m[1]], [well_m[1]], [well_m[0]]], m, 1))
        tt.insert(0, np.ones((3, m, 3)) * .8)
    if wells[1]:
        rows.append(well(P[-1], *wells[1], -1))
        I.append(np.repeat([[well_m[0]], [well_m[1]], [well_m[1]]], m, 1))
        tt.append(np.ones((3, m, 3)) * .8)
    P, I, tt = np.concatenate(rows), np.concatenate(I).ravel(), np.concatenate(tt)
    n = len(P)
    V = np.vstack([P.reshape(-1, 3), P[0].mean(0), P[-1].mean(0)])
    Q = grid_faces(n, m)
    j = np.arange(m)
    k = (j + 1) % m
    F = np.vstack([Q[:, [0, 1, 2]], Q[:, [0, 2, 3]], np.stack([np.full(m, n * m), j, k], 1), np.stack([np.full(m, n * m + 1), (n - 1) * m + k, (n - 1) * m + j], 1)])
    ends = np.r_[np.full(m, well_m[1] if wells[0] else sk.m[0, 0]), np.full(m, well_m[1] if wells[1] else sk.m[-1, 0])]
    o = put(name, V, F, mats, np.r_[I, I, ends], np.vstack([tt.reshape(-1, 3), np.ones((2, 3)) * .9]))
    o["ship"] = 1
    return o


def shell(name, K, mats, edges, thick=.10, detail=None, ny=900, na=700, off=.06, side=0, stand=None, edge_m=0):
    """A plate of armour standing off a hull: the part of the loft K where edges(u, side) gives (a0, a1), u running 0..1
    stern to bow. Both sides are one piece over the top when a0 = 0. off is the gap under it (or stand(skin) in metres)."""
    K = full(K)
    D = CFG["detail"]
    if D < 1:
        ny, na = int(max(50, ny * D)), int(max(40, na * D))
    ys = [r[0] for r in K]
    y = np.linspace(min(ys), max(ys), ny)
    C = curve(K, y)
    X, Z, L = section(C)
    v = np.linspace(0, 1, na)
    u = (y - y[0]) / (y[-1] - y[0])
    ed = {}
    for sd in ((1, -1) if side == 0 else (side,)):
        a0, a1 = edges(u, sd)
        ed[sd] = np.broadcast_to(a0, u.shape), np.broadcast_to(a1, u.shape)
    if side == 0 and np.allclose(ed[1][0], 0):
        runs = [-ed[-1][1][:, None] * (1 - v) + ed[1][1][:, None] * v]
    else:
        runs = [sd * (e[0][:, None] * (1 - v) + e[1][:, None] * v) for sd, e in ed.items()]
    obs = []
    for r, SA in enumerate(runs):
        A, SD = np.abs(SA), np.where(SA >= 0, 1., -1.)
        XX, ZZ = np.empty_like(SA), np.empty_like(SA)
        for i in range(ny):
            XX[i] = np.interp(A[i] * L[i, -1], L[i], X[i]) * SD[i]
            ZZ[i] = np.interp(A[i] * L[i, -1], L[i], Z[i])
        Y = y[:, None] * np.ones_like(XX)
        P = np.stack([XX, Y, ZZ], -1)
        N = out_normals(P, ny // 2)
        P = P + np.stack([C[:, 6], 0 * y, C[:, 3]], 1)[:, None]
        sk = Skin(Y, A, SD, L[:, -1:] * np.ones_like(XX))
        sk.u, sk.v = u[:, None] * np.ones_like(XX), v[None] * np.ones_like(XX)
        W = np.abs(SA[:, -1:] - SA[:, :1]) * L[:, -1:]
        sk.e = np.minimum(np.minimum(sk.v, 1 - sk.v) * W, np.minimum(sk.u, 1 - sk.u) * (y[-1] - y[0]))  # metres to the edge
        if detail and fine():
            detail(sk)
        gap = off if stand is None else stand(sk)
        rnd = np.sqrt(np.clip(1 - (1 - np.clip(sk.e / (thick * .8), 0, 1)) ** 2, 0, 1))  # a rounded lip
        top = P + N * (gap + thick * (.35 + .65 * rnd) + sk.d * sst(0, .05, sk.e))[..., None]
        bot = P + N * (gap * np.ones_like(sk.e))[..., None]
        n, m = SA.shape
        F = grid_faces(n, m, False)
        f0 = n * m
        rim = np.r_[np.arange(m), np.arange(1, n) * m + m - 1, (n - 1) * m + np.arange(m - 2, -1, -1), np.arange(n - 2, 0, -1) * m]
        r2 = np.roll(rim, -1)
        wall = np.stack([rim, rim + f0, r2 + f0, r2], 1)
        # grid faces go (0,0) (1,0) (1,1) (0,1); the rim runs (0,0) to (0,m), against them, so its wall goes with them
        Fa = np.vstack([F, F[:, ::-1] + f0, wall[:, ::-1]])
        I = sk.m[:-1, :-1].ravel()
        t = np.vstack([sk.t.reshape(-1, 3), sk.t.reshape(-1, 3) * .45])
        o = put(name + "_%d" % r, np.vstack([top.reshape(-1, 3), bot.reshape(-1, 3)]), Fa, mats, np.r_[I, 0 * I, np.full(len(wall), edge_m)], t)
        o["ship"] = 1
        obs.append(o)
    return obs


def boxes(name, C, S, mats, idx=None, R=None, bevel=.18, tint=None):
    """Many small chamfered blocks as one mesh. C centres, S half sizes, R (n, 3, 3) their own axes in rows."""
    C, S = np.atleast_2d(C).astype(float), np.atleast_2d(S).astype(float)
    n = len(C)
    b = 1 - bevel
    ring = np.array([(-1, -b), (-b, -1), (b, -1), (1, -b), (1, b), (b, 1), (-b, 1), (-1, b)], float)
    T = np.vstack([np.c_[ring, np.full(8, -1.)], np.c_[ring, np.full(8, b)], np.c_[ring * b, np.full(8, 1.)]])
    f = [(k * 8 + i, k * 8 + (i + 1) % 8, (k + 1) * 8 + (i + 1) % 8, (k + 1) * 8 + i) for k in range(2) for i in range(8)]
    for z, o in ((2, 1), (0, -1)):
        k = z * 8
        f += [t[::o] for t in [(k, k + 1, k + 2, k + 3), (k + 3, k + 4, k + 7, k), (k + 4, k + 5, k + 6, k + 7)]]
    f = np.array(f)
    V = T[None] * S[:, None]
    if R is not None:
        V = np.einsum("nki,nij->nkj", V, R)
    V = V + C[:, None]
    F = f[None] + (np.arange(n) * 24)[:, None, None]
    I = None if idx is None else np.repeat(np.asarray(idx, int), len(f))
    t = np.repeat(np.ones(n) if tint is None else np.asarray(tint, float), 24)
    o = put(name, V.reshape(-1, 3), F.reshape(-1, 4), mats, I, t)
    o.data.polygons.foreach_set("use_smooth", np.zeros(len(o.data.polygons), bool))
    o["ship"] = 1
    return o


def at(K, y, a, sd=1):
    """Points on a loft: place, outward, along the ship, across. Where ribs, turrets and machinery stand."""
    y, a, sd = np.broadcast_arrays(np.atleast_1d(np.asarray(y, float)), np.asarray(a, float), np.asarray(sd, float))

    def pos(y, a):
        C = curve(K, y)
        X, Z, L = section(C)
        P = np.empty((len(y), 3))
        for i in range(len(y)):
            t = a[i] * L[i, -1]
            P[i] = np.interp(t, L[i], X[i]) * sd[i] + C[i, 6], y[i], np.interp(t, L[i], Z[i]) + C[i, 3]
        return P
    P = pos(y, a)
    da = pos(y, np.clip(a + .004, 0, 1)) - pos(y, np.clip(a - .004, 0, 1))
    dy = pos(y + .01, a) - pos(y - .01, a)
    N = np.cross(da, dy) * -sd[:, None]
    N /= np.linalg.norm(N, axis=1)[:, None] + 1e-9
    C = curve(K, y)
    out = P - np.stack([C[:, 6], y, C[:, 3]], 1)
    N = N * np.sign(np.einsum("ij,ij->i", N, out) + 1e-9)[:, None]
    T = dy / np.linalg.norm(dy, axis=1)[:, None]
    return P, N, T, np.cross(T, N)


def machinery(name, K, y0, y1, a0, a1, mats, side=0, seed=0, n=220, size=.10, lift=0., high=.07):
    """Pipes and boxes along a trench of hull K (the only place for small clutter)."""
    if not fine():
        return
    rng = np.random.default_rng(seed)
    y, a = rng.uniform(y0, y1, n), rng.uniform(a0, a1, n)
    sd = np.where(rng.random(n) < .5, 1, -1) if side == 0 else np.full(n, side)
    P, N, T, B = at(K, y, a, sd)
    S = np.stack([size * rng.uniform(.25, 1.0, n), size * rng.uniform(.5, 2.8, n), high * rng.uniform(.3, 1, n)], 1)
    boxes(name, P + N * (lift + S[:, 2:] * .6), S, mats, rng.integers(0, len(mats), n), np.stack([B, T, N], 1), tint=rng.uniform(.6, 1.2, n))


def bar(name, P, wid, hei, mats, up=(0, 0, 1), power=3.2, m=28, tint=None):
    """A beam of rounded box section swept along points; wid and hei are half sizes, `up` the way hei goes (or one per point)."""
    P = np.asarray(P, float)
    n = len(P)
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1)[:, None]
    U = np.broadcast_to(np.asarray(up, float), P.shape)
    U = U - T * np.einsum("ij,ij->i", U, T)[:, None]
    U = U / (np.linalg.norm(U, axis=1)[:, None] + 1e-9)
    W = np.cross(T, U)
    q = np.linspace(0, 2 * pi, m, endpoint=False)
    c, s = np.cos(q), np.sin(q)
    c, s = np.sign(c) * np.abs(c) ** (2 / power), np.sign(s) * np.abs(s) ** (2 / power)
    wid, hei = np.broadcast_to(wid, n), np.broadcast_to(hei, n)
    V = P[:, None] + W[:, None] * (wid[:, None] * c)[..., None] + U[:, None] * (hei[:, None] * s)[..., None]
    V = np.vstack([V.reshape(-1, 3), P[0], P[-1]])
    Q = grid_faces(n, m)
    j = np.arange(m)
    j2 = (j + 1) % m
    F = np.vstack([Q[:, [0, 1, 2]], Q[:, [0, 2, 3]], np.stack([np.full(m, n * m), j, j2], 1), np.stack([np.full(m, n * m + 1), (n - 1) * m + j2, (n - 1) * m + j], 1)])
    t = None if tint is None else np.r_[np.repeat(np.broadcast_to(tint, n), m), 1, 1]
    o = put(name, V, F, mats, None, t)
    o["ship"] = 1
    return o


def engine(name, x, y, z, w, h, mats, power=4., depth=.62, length=.5, vanes=3):
    """A deep engine mouth facing aft, its rim at y: a heavy lip, dark throat, dim light far in behind vanes.
    mats: lip, throat, glow."""
    prof = [(length + .05, .98), (length, 1.03), (.22, 1.0), (.10, .97), (0, .80)]  # outside, from forward to the mouth
    inn = [(.02, .74), (.10, .70), (depth * .45, .62), (depth, .50)]
    m = 160 if fine() else 40
    q = np.linspace(0, 2 * pi, m, endpoint=False)
    c, s = np.cos(q), np.sin(q)
    c, s = np.sign(c) * np.abs(c) ** (2 / power), np.sign(s) * np.abs(s) ** (2 / power)
    t = min(w, h)
    V = []
    for d, k in [(length + .05, 0)] + prof + inn + [(depth, 0)]:
        gx, gz = (w - (1 - k) * t, h - (1 - k) * t) if k else (.01, .01)  # the lip keeps one width all round
        V.append(np.stack([x + gx * c, np.full(m, y + d), z + gz * s], 1))
    n = len(V)
    r = np.repeat(np.arange(n - 1), m)
    o = put(name, np.vstack(V), grid_faces(n, m), mats, np.where(r >= n - 3, 2, np.where(r > len(prof), 1, 0)))
    o["ship"] = 1
    if vanes and fine():
        g = .40 * t
        k = (np.arange(vanes) + 1) / (vanes + 1) * 2 - 1
        if w >= h:
            boxes(name + "_v", [(x + i * (w - g), y + depth * .55, z) for i in k], [(.035, depth * .30, h - g * .9)] * vanes, [mats[1]])
        else:
            boxes(name + "_v", [(x, y + depth * .55, z + i * (h - g)) for i in k], [(w - g * .9, depth * .30, .035)] * vanes, [mats[1]])
    return o


def lens(name, r, mats, m=240, rings=3):
    """A great dark glass facing +Y at the origin, in a stepped metal seat (place it with move). mats: seat, glass."""
    R = [(-.5, r * .002), (-.5, r * 1.04), (.16, r * 1.04), (.20, r * 1.0), (.18, r * .95)]
    for k in range(rings):
        R += [(-.03 - k * .11, r * (.94 - k * .055)), (-.09 - k * .11, r * (.93 - k * .055))]
    e = R[-1]
    R += [(e[0] - .05 + .24 * (1 - (g / e[1]) ** 2), g) for g in np.linspace(e[1] * .995, .001, 24)]
    q = np.linspace(0, 2 * pi, m, endpoint=False)
    V = np.vstack([np.stack([g * np.cos(q), np.full(m, d), g * np.sin(q)], 1) for d, g in R])
    k = np.repeat(np.arange(len(R) - 1), m)
    o = put(name, V, grid_faces(len(R), m), mats, (k >= len(R) - 25).astype(int))
    o["ship"] = 1
    return o


def move(obs, fn):
    for o in obs if isinstance(obs, (list, tuple)) else [obs]:
        set_co(o, fn(co(o)))


def ship_parts():
    return [o for o in bpy.data.objects if o.get("ship")]
