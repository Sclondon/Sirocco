"""Makes a game ship out of one built with tools/ship_hull_kit.py. The detailed ship ("high") and a light one ("low") stand
on the same hull curves; plates, seams, trenches and paint are baked from the first into the maps of the second. Exports
what tools/ship_bake.py does for the other ships, for tools/ship_import.sh:
  assets/models/ships/<name>.glb      the ship in parts        <name>_far.glb   the same as one mesh
and keeps <name>.blend (parts, painted), <name>_film.blend (the detailed ship on the same pivots, for films) in the art folder.
A ship's script (build_nacre2.py) gives: high(grp) making the detailed objects inside `with grp("Part"):`, and low(L)
describing the parts as grids. Everything in design metres, nose +Y; "k" scales it to the game's size at the end.

Halves that are mirror images share their place in the maps: a grid added with twin=<key> takes the layout of the grid of
that key, and only the first is baked."""
import bpy, bmesh, os, sys, math, contextlib
import numpy as np
from mathutils import Vector

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import ship_hull_kit as kit
import ship_bake as sb
from ship_hull_kit import at, curve, full, pi

ROOT = os.path.dirname(TOOLS)
SHIPS = os.path.join(ROOT, "assets", "models", "ships")
N = 2048


class Low:
    """The light ship: parts, each a pile of grids of points with their own layout in metres."""

    def __init__(self):
        self.parts, self.order, self.keys = {}, [], {}
        self.now = None

    def part(self, name, pivot=(0, 0, 0), parent=None):
        self.parts[name] = dict(pivot=np.array(pivot, float), parent=parent, grids=[])
        self.order.append(name)
        self.now = self.parts[name]

    def grid(self, P, key, twin=False, share=1.0, uv=None):
        """P (n, m, 3). share: how much of the maps it gets for its size. twin: wears the layout of the grid `key`."""
        P = np.asarray(P, float)
        n, m = P.shape[:2]
        if uv is None:  # metres along the rows' middles, metres across each row, from its middle
            mid = P.mean(1)
            u = np.r_[0, np.cumsum(np.maximum(np.linalg.norm(np.diff(P, axis=0), axis=2).mean(1), .004))]
            v = np.concatenate([np.zeros((n, 1)), np.cumsum(np.linalg.norm(np.diff(P, axis=1), axis=2), 1)], 1)
            v = v - v[:, -1:] / 2
            flat = v.max() < 1e-6
            uv = np.stack([np.repeat(u[:, None], m, 1), v + (np.linspace(-.01, .01, m) if flat else 0)], -1)
        if not twin:
            assert key not in self.keys, key
            self.keys[key] = len(self.keys)
        self.now["grids"].append((P, uv * math.sqrt(share), self.keys[key], twin))

    # ---- shapes
    def loft(self, key, K, ys, na=10, bow=0., stern=0., wells=(None, None), sides=((1, "s"), (-1, "s")), twin=False, share=1., off=0.):
        """The hull of the station table K: its two sides as strips, top to bottom; ends flat or open wells.
        sides: (sd, which strip of the maps); two sides of one letter are mirror images."""
        ys = np.asarray(ys, float)
        yy = [r[0] for r in full(K)]
        y0, y1 = min(yy), max(yy)
        C = curve(K, ys)
        cen = np.stack([C[:, 6], ys, C[:, 3]], 1)
        sc = np.ones(len(ys))
        if bow:
            t = np.clip((ys - (y1 - bow)) / bow, 0, 1)
            sc *= np.sqrt(np.clip(1 - t ** 2, 0, 1)) * .98 + .02
        if stern:
            t = np.clip(((y0 + stern) - ys) / stern, 0, 1)
            sc *= np.sqrt(np.clip(1 - t ** 2, 0, 1)) * .98 + .02
        a = np.linspace(0, 1, na + 1)
        seen = set()
        for sd, s in sides:
            Y, A = np.repeat(ys, na + 1), np.tile(a, len(ys))
            P, Nn, _, _ = at(K, Y, A, sd)
            P = (P + Nn * off).reshape(len(ys), na + 1, 3)
            P[:, 0, 0] = P[:, -1, 0] = C[:, 6]
            P = cen[:, None] + (P - cen[:, None]) * sc[:, None, None]
            tw = twin or s in seen
            self.grid(P, key + s, tw, share)
            for end, w, way in ((0, wells[0], 1), (-1, wells[1], -1)):
                ring = P[end]
                c = cen[end]
                if w:
                    r = np.linalg.norm((ring - c)[:, [0, 2]], axis=1).min()
                    rim = c + (ring - c) * (1 - w[0] / r)
                    rows = [ring, rim, c + (rim - c) * .96 + [0, way * w[1], 0], np.repeat((c + [0, way * w[1], 0])[None], na + 1, 0)]
                    self.grid(np.stack(rows[:2]), key + s + "rim%d" % way, tw, share)
                    self.grid(np.stack(rows[1:]), key + s + "well%d" % way, tw, share * .25)
                else:
                    self.grid(np.stack([ring, np.repeat(c[None], na + 1, 0)]), key + s + "cap%d" % way, tw, share * .5)
            seen.add(s)

    def shell(self, key, K, ys, edges, thick, off, na=8, under=.12, sides=((1, "s"), (-1, "s")), twin=False, share=1.):
        """A standing-off armour plate as the kit's shell() makes it: outside, rim and underside. Plates that go over the
        top (edges give a0 = 0) come as two halves meeting there."""
        yy = [r[0] for r in full(K)]
        y0, y1 = min(yy), max(yy)
        ys = np.asarray(ys, float)
        u = (ys - y0) / (y1 - y0)
        lip = thick * .55
        seen = set()
        for sd, s in sides:
            a0, a1 = [np.broadcast_to(np.asarray(e, float), u.shape) for e in edges(u, sd)]
            over = np.allclose(a0, 0)
            Yg, Ag, H = [], [], []
            for i, y in enumerate(ys):
                per = perimeter(K, y)
                W = (a1[i] - a0[i]) * per
                g = np.linspace(0, W, na - (1 if over else 2) + 1)
                e = [0.] + ([] if over else [min(lip, W * .2)]) + list(g[1:-1]) + [max(W - lip, W * .8), W]
                e = np.array(e)
                d = np.minimum(np.inf if over else e, W - e)
                d = np.minimum(d, min(y - y0, y1 - y))
                H.append(.35 + .65 * np.sqrt(np.clip(1 - (1 - np.clip(d / (thick * .8), 0, 1)) ** 2, 0, 1)))
                Ag.append(a0[i] + e / per)
                Yg.append(np.full(len(e), y))
            Yg, Ag, H = np.array(Yg), np.array(Ag), np.array(H)
            P, Nn, _, _ = at(K, Yg.ravel(), Ag.ravel(), sd)
            P, Nn = P.reshape(*Yg.shape, 3), Nn.reshape(*Yg.shape, 3)
            if over:
                P[:, 0, 0] = curve(K, ys)[:, 6]
                Nn[:, 0, 0] = 0
            top = P + Nn * (off + thick * H)[..., None]
            bot = P + Nn * off
            tw = twin or s in seen
            self.grid(top, key + s, tw, share)
            self.grid(bot[:, ::-1], key + s + "under", tw, share * under)
            for nm, A_, B_ in (("e1", top[:, -1], bot[:, -1]), ("b0", top[0], bot[0]), ("b1", top[-1], bot[-1])) + (() if over else (("e0", top[:, 0], bot[:, 0]),)):
                self.grid(np.stack([A_, B_], 1), key + s + nm, tw, share)
            seen.add(s)

    def lathe(self, key, prof, c=(0, 0, 0), seg=20, squash=1., power=2., wh=None, twin=False, share=1., halves=False):
        """Rings along Y: prof (y, r). power / wh: a rounded box of half sizes wh instead, r then being taken off its edge
        (a lip of even width). halves: left is the mirror of right."""
        q = np.linspace(-pi / 2, pi / 2, seg // 2 + 1) if halves else np.linspace(0, 2 * pi, seg + 1)
        prof = np.asarray(prof, float)

        def ring(q):
            co_, si = np.cos(q), np.sin(q)
            if power != 2:
                co_, si = np.sign(co_) * np.abs(co_) ** (2 / power), np.sign(si) * np.abs(si) ** (2 / power)
            rows = []
            for y, r in prof:
                if wh:
                    t = min(wh)
                    gx, gz = (wh[0] - (1 - r) * t, wh[1] - (1 - r) * t) if r > 0 else (0, 0)
                else:
                    gx, gz = r, r * squash
                rows.append(np.stack([c[0] + gx * co_, np.full(len(q), c[1] + y), c[2] + gz * si], 1))
            return np.stack(rows)
        P = ring(q)
        self.grid(P, key, twin, share)
        if halves:
            M = P * [-1, 1, 1] + [2 * c[0], 0, 0]
            self.grid(M, key, True, share)

    def box(self, key, c, h, axes=None, twin=False, share=1., taper=1.):
        """A plain block: centre, half sizes, its axes in rows; taper narrows its far (third axis) end."""
        R = np.eye(3) if axes is None else np.asarray(axes, float)
        ring = np.array([(-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1)], float)
        rows = []
        for z, k in ((-1, 0), (-1, 1), (1, taper), (1, 0)):
            rows.append(np.c_[ring * k * np.array(h[:2]), np.full(5, z * h[2])] @ R + np.asarray(c, float))
        self.grid(np.stack(rows), key, twin, share)


def perimeter(K, y):
    X, Z, L = kit.section(curve(K, np.array([y])))
    return L[0, -1]


def mesh_of(part, name, only_first=False):
    """A part as a mesh; loops keep which point of which grid they are (attribute "key")."""
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    kl = bm.loops.layers.int.new("key")
    tl = bm.faces.layers.int.new("twin")
    for P, uv, gid, twin in part["grids"]:
        if only_first and twin:
            continue
        n, m = P.shape[:2]
        vs = [[bm.verts.new(P[i, j] - part["pivot"]) for j in range(m)] for i in range(n)]
        for i in range(n - 1):
            for j in range(m - 1):
                idx = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                f = bm.faces.new([vs[a][b] for a, b in idx])
                f[tl] = int(twin)
                f.smooth = True
                for l, (a, b) in zip(f.loops, idx):
                    l[uvl].uv = uv[a, b] + (gid * 50., 0)
                    l[kl] = gid * 1000000 + a * 1000 + b
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=2e-4)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    # each loose body the right way out
    left = set(bm.faces)
    while left:
        st = [left.pop()]
        piece = list(st)
        while st:
            for e in st.pop().edges:
                for g in e.link_faces:
                    if g in left:
                        left.discard(g)
                        st.append(g)
                        piece.append(g)
        vol = sum(f.verts[0].co.dot(f.verts[i].co.cross(f.verts[i + 1].co)) for f in piece for i in range(1, len(f.verts) - 1))
        if vol < 0:
            bmesh.ops.reverse_faces(bm, faces=piece)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.set_sharp_from_angle(angle=math.radians(38))
    return me


def link(name, me):
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


class Groups:
    """Notes which detailed objects belong to which part."""

    def __init__(self):
        self.of = {}

    @contextlib.contextmanager
    def __call__(self, part):
        was = set(bpy.data.objects)
        yield
        for o in set(bpy.data.objects) - was:
            self.of.setdefault(part, []).append(o.name)


def emissive(kind, img):
    """Every material turned into a lamp that shows one thing: its paint, its glow, or the crevices round a point."""
    for m in bpy.data.materials:
        if not m.use_nodes:
            continue
        nt = m.node_tree
        out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
        bs = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bs is None:
            continue
        em = next((n for n in nt.nodes if n.type == "EMISSION"), None) or nt.nodes.new("ShaderNodeEmission")
        for l in list(em.inputs[0].links):
            nt.links.remove(l)
        em.inputs[1].default_value = 1
        glow = bs.inputs["Emission Strength"].default_value > 0
        if kind == "color":
            b = bs.inputs["Base Color"]
            if b.links:
                nt.links.new(b.links[0].from_socket, em.inputs[0])
            else:
                em.inputs[0].default_value = b.default_value
        elif kind == "glow":
            em.inputs[0].default_value = bs.inputs["Emission Color"].default_value if glow else (0, 0, 0, 1)
        elif kind == "crev":
            a = next((n for n in nt.nodes if n.type == "AMBIENT_OCCLUSION"), None) or nt.nodes.new("ShaderNodeAmbientOcclusion")
            a.samples = 16
            a.inputs["Distance"].default_value = .16
            nt.links.new(a.outputs["AO"], em.inputs[0])
        nt.links.new((bs if kind == "normal" else em).outputs[0], out.inputs[0])


def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= .0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - .055)


def finish(T):
    """T: name, art, high, low, k (scale to the game), shift (then moved), glow(ctx) -> emission, look(ctx) -> colour,
    far_drop, far_ratio, film (detail of the film version), detail."""
    name, art, k, shift = T["name"], T["art"], T["k"], np.array(T.get("shift", (0, 0, 0)), float)
    os.makedirs(art, exist_ok=True)
    sb.ART[0] = art
    sc = None

    def fresh():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        return bpy.context.scene
    L = Low()
    T["low"](L)

    def place(P):
        return P * k + shift

    # ------------------------------------------------------------ the film's version: detailed, on the same pivots
    if T.get("do_film"):
        sc = fresh()
        kit.CFG["detail"] = T.get("film", .7)
        g = Groups()
        T["high"](g, False)
        rt = bpy.data.objects.new(name, None)
        sc.collection.objects.link(rt)
        piv = {}
        for p in L.order:
            e = bpy.data.objects.new(p, None)
            e.empty_display_size = .4
            sc.collection.objects.link(e)
            piv[p] = e
        for p in L.order:
            par = L.parts[p]["parent"]
            piv[p].parent = piv[par] if par else rt
            piv[p].location = Vector(L.parts[p]["pivot"] - (L.parts[par]["pivot"] if par else 0))
        for p, names in g.of.items():
            for n in names:
                o = bpy.data.objects[n]
                o.data.transform(__import__("mathutils").Matrix.Translation(-Vector(L.parts[p]["pivot"])))
                o.parent = piv[p]
        rt.scale = (k, k, k)
        rt.location = Vector(shift)
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, name + "_film.blend"), compress=True)
        print("FILM", name, sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH"), "faces")
        kit.CFG["detail"] = 1.
        if T.get("film_only"):
            return

    # ------------------------------------------------------------ layout: the first of each pair, laid out together
    sc = fresh()
    first = [link("b_" + p, mesh_of(L.parts[p], "b_" + p, True)) for p in L.order]
    first = [o for o in first if len(o.data.polygons)]
    bpy.ops.object.select_all(action="DESELECT")
    for o in first:
        o.select_set(True)
    bpy.context.view_layer.objects.active = first[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(udim_source="CLOSEST_UDIM", rotate=True, scale=True, margin_method="FRACTION", margin=.003, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    lay = {}
    area = 0.
    for o in first:
        me = o.data
        uv = np.empty(len(me.loops) * 2, np.float32)
        me.uv_layers[0].data.foreach_get("uv", uv)
        ks = np.empty(len(me.loops), np.int32)
        me.attributes["key"].data.foreach_get("value", ks)
        uv = uv.reshape(-1, 2)
        for i, q in enumerate(ks):
            lay[int(q)] = uv[i]
        for p in me.polygons:
            q = uv[list(p.loop_indices)]
            area += abs(np.sum(q[:, 0] * np.roll(q[:, 1], -1) - np.roll(q[:, 0], -1) * q[:, 1])) / 2
    print("LAYOUT used %.2f" % area)

    def image(nm, fill=(0, 0, 0, 0)):
        img = bpy.data.images.new(nm, N, N, alpha=True, float_buffer=True)
        img.colorspace_settings.name = "Non-Color"
        img.pixels.foreach_set(np.tile(np.array(fill, np.float32), N * N))
        return img

    def read(img):
        a = np.empty(N * N * 4, np.float32)
        img.pixels.foreach_get(a)
        return a.reshape(N, N, 4)[::-1]

    target = bpy.data.materials.new("target")
    target.use_nodes = True
    tn = target.node_tree
    ti = tn.nodes.new("ShaderNodeTexImage")
    tn.nodes.active = ti
    for o in first:
        o.data.materials.clear()
        o.data.materials.append(target)
    sc.render.engine = "CYCLES"
    pr = bpy.context.preferences.addons["cycles"].preferences
    pr.compute_device_type = "OPTIX"
    pr.get_devices()
    for q in pr.devices:
        q.use = q.type == "OPTIX"
    sc.cycles.device = "GPU"
    bk = sc.render.bake
    bk.margin = 0

    # (SHIP_CACHE=<folder> keeps what is baked; SHIP_REPAINT=1 with it paints again from there, for a change of look() alone)
    cache = os.path.join(os.environ.get("SHIP_CACHE", ""), name + "_bakes.npz")
    if os.environ.get("SHIP_REPAINT") and os.path.exists(cache):
        z = np.load(cache)
        got, soft, pos, on = {q: z[q] for q in ("color", "glow", "crev", "normal")}, z["soft"], z["pos"], z["on"]
        print("REPAINT from", cache)
    else:
        # soft shade from the ship's own shape, on the light ship as it stands, with its left side there too
        whole = {p: link("w_" + p, mesh_of(L.parts[p], "w_" + p)) for p in L.order if p not in T.get("no_shade", ())}
        shade = bpy.data.materials.new("shade")
        shade.use_nodes = True
        for o in list(whole.values()):
            o.data.materials.append(shade)
            o.location = Vector(L.parts[o.name[2:]]["pivot"])
        for o in first:
            o.location = Vector(L.parts[o.name[2:]]["pivot"])
        bs = next(n for n in tn.nodes if n.type == "BSDF_PRINCIPLED")
        ao = tn.nodes.new("ShaderNodeAmbientOcclusion")
        ao.samples = 32
        ao.inputs["Distance"].default_value = T.get("ao", .7)
        em = tn.nodes.new("ShaderNodeEmission")
        tn.links.new(ao.outputs["AO"], em.inputs[0])
        out = next(n for n in tn.nodes if n.type == "OUTPUT_MATERIAL")
        tn.links.new(em.outputs[0], out.inputs[0])
        for o in first:  # (its own whole twin stands where it does: pushed out a hair so they do not shade each other)
            w = whole.get(o.name[2:])
            if w:
                m = w.modifiers.new("in", "DISPLACE")
                m.strength = -.004
                m.mid_level = 0
        im = image("ao")
        ti.image = im
        sc.cycles.samples = 8
        bk.use_selected_to_active = False
        bk.use_clear = False
        bpy.ops.object.select_all(action="DESELECT")
        for o in first:
            o.select_set(True)
        bpy.context.view_layer.objects.active = first[0]
        bpy.ops.object.bake(type="EMIT")
        a = read(im)
        on = a[..., 3] > .5
        soft = np.where(on, a[..., 0], 1)
        pos_im = image("pos")
        ti.image = pos_im
        ge = tn.nodes.new("ShaderNodeNewGeometry")
        tn.links.new(ge.outputs["Position"], em.inputs[0])
        sc.cycles.samples = 1
        bpy.ops.object.bake(type="EMIT")
        pos = read(pos_im)[..., :3]
        for o in whole.values():
            bpy.data.objects.remove(o)

        # ------------------------------------------------------------ paint and relief, part by part side by side
        kit.CFG["detail"] = T.get("detail", 1.)
        g = Groups()
        T["high"](g, True)
        for i, o in enumerate(first):
            p = o.name[2:]
            far = Vector((30. * i, 0, 0))
            o.location = Vector(L.parts[p]["pivot"]) + far
            for n in g.of.get(p, []):
                bpy.data.objects[n].location = far
            if p not in g.of:
                print("NO HIGH for", p)
        joined = first[0]
        bpy.ops.object.select_all(action="DESELECT")
        for o in first:
            o.select_set(True)
        bpy.context.view_layer.objects.active = joined
        bpy.ops.object.join()
        bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
        highs = [bpy.data.objects[n] for ns in g.of.values() for n in ns]
        # (one object: the bake draws the whole scene again for every one it reads from)
        bpy.ops.object.select_all(action="DESELECT")
        for o in highs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = highs[0]
        bpy.ops.object.join()
        highs = [bpy.context.view_layer.objects.active]
        bk.use_selected_to_active = True
        bk.cage_extrusion = T.get("cage", .13)
        bk.max_ray_distance = T.get("ray", .75)
        got = {}
        for kind, fill, smp in (("color", (0, 0, 0, 0), 4), ("glow", (0, 0, 0, 0), 4), ("crev", (0, 0, 0, 0), 4), ("normal", (.5, .5, 1, 0), 4)):
            im = image("b_" + kind, fill)
            ti.image = im
            tn.nodes.active = ti
            emissive(kind, im)
            nt_out = next(n for n in tn.nodes if n.type == "OUTPUT_MATERIAL")
            tn.links.new((bs if kind == "normal" else em).outputs[0], nt_out.inputs[0])
            sc.cycles.samples = smp
            bpy.ops.object.select_all(action="DESELECT")
            for o in highs:
                o.select_set(True)
            joined.select_set(True)
            bpy.context.view_layer.objects.active = joined
            bpy.ops.object.bake(type="NORMAL" if kind == "normal" else "EMIT")
            got[kind] = read(im).copy()
            print("BAKED", kind, "%.2f" % got[kind][..., 3].mean(), flush=True)
        if os.environ.get("SHIP_CACHE"):
            np.savez(cache, soft=soft, pos=pos, on=on, **got)

    c = sb.Ctx()
    c.on = on
    hit = got["color"][..., 3] > .5
    print("MISSED texels %.4f" % ((on & ~hit).sum() / on.sum()))
    c.color, c.glow = got["color"][..., :3], got["glow"][..., :3]
    c.crev, c.ao, c.pos = got["crev"][..., 0], soft, pos
    c.hit = hit
    col = sb.spread(np.where(hit[..., None], c.color, 0), hit & on, 6)
    c.color = np.where(hit[..., None], c.color, col)
    img, emi = T["look"](c)
    color = sb.save(name + "_color", sb.shrink(sb.spread(srgb(img), on), 2), 1024)
    emit = sb.save(name + "_emit", sb.shrink(sb.spread(srgb(emi), on), 8), 256)
    nr = np.where((got["normal"][..., 3:] > .5) & on[..., None], got["normal"][..., :3], (.5, .5, 1.)) * 2 - 1
    nr[..., :2] *= T.get("relief", 1.)
    nr = sb.shrink(sb.spread(nr.astype(np.float32), on), 4)
    nr /= np.maximum(np.linalg.norm(nr, axis=2, keepdims=True), 1e-6)
    normal = sb.save(name + "_normal", nr * .5 + .5, 512, True)

    # ------------------------------------------------------------ the ship itself, painted, in parts
    images = [os.path.join(art, name + s + ".png") for s in ("_color", "_emit", "_normal")]
    sc = fresh()
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Metallic"].default_value = T.get("metallic", .1)
    bs.inputs["Roughness"].default_value = T.get("rough", .75)
    bs.inputs["Emission Strength"].default_value = 1.
    for path, sock in zip(images, ("Base Color", "Emission Color", None)):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(path)
        if sock:
            nt.links.new(t.outputs[0], bs.inputs[sock])
        else:
            t.image.colorspace_settings.name = "Non-Color"
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(t.outputs[0], nm.inputs["Color"])
            nt.links.new(nm.outputs[0], bs.inputs["Normal"])
    rt = bpy.data.objects.new(name, None)
    sc.collection.objects.link(rt)
    obs = {}
    from mathutils import Matrix
    for p in L.order:
        me = mesh_of(L.parts[p], p)
        ks = np.empty(len(me.loops), np.int32)
        me.attributes["key"].data.foreach_get("value", ks)
        uv = np.array([lay[int(q)] for q in ks], np.float32)
        me.uv_layers[0].data.foreach_set("uv", uv.ravel())
        me.attributes.remove(me.attributes["key"])
        me.attributes.remove(me.attributes["twin"])
        me.transform(Matrix.Scale(k, 4))
        me.materials.append(m)
        obs[p] = link(p, me)
    for p in L.order:
        par = L.parts[p]["parent"]
        obs[p].parent = obs[par] if par else rt
        d = (L.parts[p]["pivot"] - L.parts[par]["pivot"]) * k if par else place(L.parts[p]["pivot"])
        obs[p].location = Vector(d)
    tri = sum(len(q.vertices) - 2 for o in obs.values() for q in o.data.polygons)
    bpy.context.view_layer.update()
    P = np.vstack([np.array([o.matrix_world @ v.co for v in o.data.vertices]) for n, o in obs.items() if not n.startswith(tuple(T["far_drop"]))])
    print("SHIP", name, "triangles", tri, "parts", len(obs), "low", np.round(P.min(0), 3), "high", np.round(P.max(0), 3))
    for n in sorted(obs):
        print("  PART", n, sum(len(q.vertices) - 2 for q in obs[n].data.polygons), "at", [round(x, 2) for x in obs[n].matrix_world.translation])
    bpy.context.preferences.filepaths.save_version = 0
    for i in bpy.data.images:
        if i.filepath:
            i.filepath = "//" + os.path.basename(i.filepath)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, name + ".blend"), compress=True)
    kw = dict(export_format="GLB", export_apply=False, export_normals=True, export_yup=True, export_animations=False)
    f = os.path.join(SHIPS, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=f, export_image_format="JPEG", export_jpeg_quality=92, export_image_quality=T.get("jpeg", 75), **kw)
    print("EXPORT", f, os.path.getsize(f))

    # ------------------------------------------------------------ one mesh, for ships that are not yours
    for n in list(obs):
        if n.startswith(tuple(T["far_drop"])):
            bpy.data.objects.remove(obs.pop(n))
    ms = list(obs.values())
    for o in ms:
        w = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = w
    bpy.ops.object.select_all(action="DESELECT")
    for o in ms:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs["Hull"]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    sb.cull_far(ob)
    if T.get("far_ratio"):
        sb.thin_far(ob, T["far_ratio"])
        # (on thin plates the shading is sometimes taken over from the other face: those corners get their own face's back)
        me = ob.data
        ns = [tuple(q.vector) for q in me.corner_normals]
        turned = 0
        for q in me.polygons:
            for li in q.loop_indices:
                if Vector(ns[li]).dot(q.normal) < .15:
                    ns[li] = tuple(q.normal)
                    turned += 1
        me.normals_split_custom_set(ns)
        print("FAR corners put right", turned)
    f = os.path.join(SHIPS, name + "_far.glb")
    bpy.ops.export_scene.gltf(filepath=f, use_selection=True, export_materials="NONE", **kw)
    print("EXPORT", f, os.path.getsize(f))
