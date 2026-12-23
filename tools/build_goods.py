# The goods models shown as holograms in the market (v2; the user, 2026-12-22: "the commodity models need to be
# better too, we need 3 types of spice from teh 3 spice planets as well, of different grades"). Each good is a real
# object of this world, told apart by its shape first:
#   water  a ribbed travel flask with a window showing the water, strapped, a drop over it
#   spice  (Ochre, the common grade) coarse orange grains heaped in a rough open clay bowl, a scoop in it
#   rose   (Ember, the finer grade) fine magenta powder in a tall glazed urn with handles, its lid lifted
#   azure  (Cerule, the rarest) one glowing iridescent pinch in a gold reliquary: a cage of arches on a pedestal
#   ore    rough ore lumps in a small iron mine cart
#   silk   a bolt of patterned silk on its spindle, a length unrolled down to the floor
#   parts  two meshing gears on a bracket
#   glass  a cluster of hexagonal glass crystals out of a rock
#   relics an ancient stone mask with gold inlay on a stand
#   crate  (any good without a model) a ribbed cargo canister
# One family: about 1 m tall, standing on the origin, front toward -Y in Blender (+Z in Godot, the market camera's
# side), smooth shapes, a few hundred to ~2,500 triangles each. Colour lives in ONE shared 256 px texture,
# assets/models/goods/goods_palette.png (the game's hologram shader reads it by that path; the glbs carry no image):
# a 4x4 grid of 64 px painted panels (clay, grains, glaze, gold, stone, the mask's face, silk, water, leather, metal,
# brass, wood, glass) with one cell of 16 plain swatches. The panels hold the fine detail (grain, glaze bands, the
# face, the water line, rivets), so the shapes stay light. v1 (build_goods_v1.py, primitives on a swatch palette)
# is retired in art/goods/retired_v1/.
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P tools/build_goods.py
#   ... -- --look <dir>   also renders each from six sides and a close view, a sheet of all, and old beside new
#   ... -- --only water,spice
# Shapes, colours and sizes are Claude's picks.
import bpy, bmesh, math, os, random, sys
import numpy as np
from mathutils import Matrix, Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "goods")
ART = os.path.join(ROOT, "art", "goods")
OLD = os.path.join(ART, "retired_v1")
PALETTE = os.path.join(OUT, "goods_palette.png")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
LOOK = ARGS[ARGS.index("--look") + 1] if "--look" in ARGS else None
ORDER = ["water", "spice", "rose", "azure", "ore", "silk", "parts", "glass", "relics", "crate"]
ONLY = ARGS[ARGS.index("--only") + 1].split(",") if "--only" in ARGS else ORDER

# ---------------------------------------------------------------- the texture
TEX, CELL = 256, 64
PANELS = ["clay", "grain_o", "grain_m", "grain_a", "glaze", "gold", "rock", "mask", "silk", "water", "leather",
          "metal", "brass", "wood", "glass"]  # cells 0-14; cell 15 holds the swatches
# plain swatches (sRGB, as painted)
SWATCH = {"dark": (0.12, 0.11, 0.1), "black": (0.04, 0.04, 0.045), "gold": (0.95, 0.74, 0.3),
          "brass": (0.78, 0.6, 0.3), "steel": (0.62, 0.64, 0.66), "wood": (0.45, 0.28, 0.15),
          "leather_d": (0.33, 0.2, 0.12), "water": (0.42, 0.74, 1.0), "orange": (0.96, 0.52, 0.12),
          "magenta": (0.92, 0.3, 0.72), "azure": (0.45, 0.85, 1.0), "plum": (0.36, 0.12, 0.3),
          "stone": (0.7, 0.66, 0.58), "teal": (0.35, 0.85, 0.82), "red": (0.85, 0.2, 0.12), "cream": (0.93, 0.88, 0.76)}
SW_ORDER = list(SWATCH)


def cell_rect(k):
    """A cell's (u0, v0) corner in UV (v up); cells fill rows from the top of the image."""
    cx, cy = k % 4, k // 4
    return cx * 0.25, 1.0 - (cy + 1) * 0.25


def panel_uv(name, u, v):
    u0, v0 = cell_rect(PANELS.index(name))
    pad = 2.0 / TEX
    u = min(1.0, max(0.0, u))
    v = min(1.0, max(0.0, v))
    return (u0 + pad + u * (0.25 - 2 * pad), v0 + pad + v * (0.25 - 2 * pad))


def sw_uv(name):
    u0, v0 = cell_rect(15)
    k = SW_ORDER.index(name)
    return (u0 + ((k % 4) * 16 + 8) / TEX, v0 + ((k // 4) * 16 + 8) / TEX)


def _smooth_noise(rng, h, w, passes=2, k=5):
    n = rng.random((h, w)).astype(np.float32)
    kk = np.ones(k, np.float32) / k
    for _ in range(passes):
        n = np.apply_along_axis(lambda r: np.convolve(np.concatenate([r[-k:], r, r[:k]]), kk, "same")[k:-k], 0, n)
        n = np.apply_along_axis(lambda r: np.convolve(np.concatenate([r[-k:], r, r[:k]]), kk, "same")[k:-k], 1, n)
    return (n - n.mean()) / (n.std() + 1e-6)


def paint():
    """The whole texture, rows top to bottom as in the PNG."""
    rng = np.random.default_rng(11)
    img = np.zeros((TEX, TEX, 3), np.float32)
    yy, xx = np.mgrid[0:CELL, 0:CELL].astype(np.float32)
    u = (xx + 0.5) / CELL
    v = 1.0 - (yy + 0.5) / CELL  # 1 at the top of the panel

    def put(name, a):
        k = PANELS.index(name)
        cx, cy = k % 4, k // 4
        img[cy * CELL:(cy + 1) * CELL, cx * CELL:(cx + 1) * CELL] = np.clip(a, 0, 1)

    def col(c):
        return np.array(c, np.float32)[None, None, :]

    n1 = _smooth_noise(rng, CELL, CELL)
    n2 = _smooth_noise(rng, CELL, CELL, 1, 3)
    g = rng.random((CELL, CELL)).astype(np.float32)
    # clay: rough terracotta, blotches and grit, a darker foot
    put("clay", col((0.72, 0.42, 0.26)) * (0.86 + 0.07 * n1 + 0.08 * (g - 0.5))[..., None] * (0.8 + 0.25 * v)[..., None])

    # grains: coarse (big lumpy grains in oranges with dark gaps), fine (smooth powder), iridescent (bands)
    def grains(n, cols, rmin, rmax):
        """Coarse grains: n round lumps of random size and colour scattered over a dark bed, lit from the top left."""
        out = np.zeros((CELL, CELL, 3), np.float32) + np.array(cols[-1], np.float32) * 0.5
        rr = np.random.default_rng(3)
        for _ in range(n):
            cx, cy, rad = rr.random() * CELL, rr.random() * CELL, rr.uniform(rmin, rmax)
            c = np.array(cols[rr.integers(len(cols))], np.float32)
            dx, dy = xx + 0.5 - cx, yy + 0.5 - cy
            d = np.sqrt(dx * dx + dy * dy) / rad
            m = d < 1.0
            lit = np.clip(1.05 - 0.35 * d - 0.25 * (dx + dy) / rad, 0.55, 1.25)
            out = np.where(m[..., None], c * lit[..., None], out)
        return out

    put("grain_o", grains(260, [(0.98, 0.56, 0.14), (0.88, 0.4, 0.08), (1.0, 0.7, 0.25), (0.7, 0.3, 0.06)], 1.6, 3.6))
    put("grain_m", col((0.93, 0.32, 0.74)) * (0.95 + 0.05 * n2 + 0.05 * (g - 0.5))[..., None])
    hue = (u * 1.3 + v * 0.8 + 0.25 * n1) % 1.0
    irid = np.stack([0.35 + 0.35 * np.cos(2 * np.pi * (hue + 0.55)), 0.65 + 0.3 * np.cos(2 * np.pi * (hue + 0.2)),
                     0.95 + 0.05 * np.cos(2 * np.pi * hue)], -1)
    put("grain_a", irid * (0.9 + 0.25 * (g > 0.93))[..., None])
    # glaze: a deep plum glaze with gold bands and a fine diamond frieze between them (mapped round the urn, v up it)
    glaze = col((0.38, 0.1, 0.32)) * (0.9 + 0.08 * n1)[..., None]
    band = ((np.abs(v - 0.56) < 0.025) | (np.abs(v - 0.74) < 0.025) | (np.abs(v - 0.1) < 0.03) | (v > 0.95))
    dia = (np.abs(((u * 16) % 1.0) - 0.5) + np.abs(((v - 0.585) / 0.13) % 1.0 - 0.5) < 0.32) & (v > 0.59) & (v < 0.71)
    glaze = np.where((band | dia)[..., None], col((0.95, 0.74, 0.32)), glaze)
    put("glaze", glaze)
    # gold: bright with engraved lines
    eng = (np.abs(((u * 8 + 0.3 * np.sin(v * 12)) % 1.0) - 0.5) < 0.05) | (np.abs(((v * 6) % 1.0) - 0.5) < 0.04)
    put("gold", col((0.96, 0.75, 0.3)) * (0.95 + 0.08 * n2)[..., None] * np.where(eng, 0.72, 1.0)[..., None])
    # rock: grey-brown with cracks and copper and gold flecks (the ore)
    rock = col((0.45, 0.4, 0.37)) * (0.85 + 0.12 * n1 + 0.08 * (g - 0.5))[..., None]
    crack = np.abs(n2) < 0.08
    rock = np.where(crack[..., None], rock * 0.55, rock)
    fleck = _smooth_noise(np.random.default_rng(9), CELL, CELL, 1, 3)
    rock = np.where((fleck > 1.4)[..., None], col((0.95, 0.66, 0.25)), rock)
    rock = np.where(((fleck < -1.6) & (g > 0.3))[..., None], col((0.85, 0.42, 0.22)), rock)
    put("rock", rock)
    # the mask's face (front view, u across, v up): pale stone, almond eye slits, a brow, a long nose, a mouth slit,
    # gold inlay round the eyes and a mark on the brow, cracks
    x = (u - 0.5) * 2
    y = (v - 0.5) * 2
    face = col((0.82, 0.77, 0.66)) * (0.9 + 0.07 * n1 + 0.04 * (g - 0.5))[..., None]
    for sx in (-1, 1):
        ex, ey = x - sx * 0.36, y - 0.12
        eye = (ex / 0.22) ** 2 + (ey / 0.07) ** 2
        face = np.where((eye < 1.0)[..., None], col((0.05, 0.04, 0.04)), face)
        face = np.where(((eye > 1.15) & (eye < 1.9))[..., None], col((0.95, 0.72, 0.28)), face)
    brow = (np.abs(y - 0.3 - 0.12 * np.abs(x)) < 0.03) & (np.abs(x) < 0.7)
    face = np.where(brow[..., None], face * 0.7, face)
    nose = (np.abs(x) < 0.04 + 0.05 * np.clip(-y, 0, 1)) & (y < 0.15) & (y > -0.3)
    face = np.where(nose[..., None], face * 0.82, face)
    mouth = (np.abs(y + 0.5) < 0.025) & (np.abs(x) < 0.22)
    face = np.where(mouth[..., None], col((0.08, 0.06, 0.05)), face)
    mark = ((x / 0.08) ** 2 + ((y - 0.55) / 0.11) ** 2 < 1.0)
    face = np.where(mark[..., None], col((0.95, 0.72, 0.28)), face)
    crk = (np.abs(x - 0.55 + 0.25 * y + 0.05 * np.sin(y * 20)) < 0.015) & (y < 0.0)
    face = np.where(crk[..., None], face * 0.45, face)
    put("mask", face)
    # silk: magenta with pink and gold stripes and a diamond motif, repeating round the bolt
    s = col((0.78, 0.16, 0.5)) * (0.95 + 0.04 * n2)[..., None]
    stripes = ((v * 4) % 1.0)
    s = np.where((np.abs(stripes - 0.15) < 0.05)[..., None], col((0.98, 0.72, 0.85)), s)
    s = np.where((np.abs(stripes - 0.24) < 0.025)[..., None], col((0.96, 0.76, 0.3)), s)
    dm = (np.abs(((u * 8) % 1.0) - 0.5) + np.abs(((v * 4) % 1.0) - 0.62) < 0.18)
    s = np.where(dm[..., None], col((0.52, 0.1, 0.4)), s)
    put("silk", s)
    # water window: water to 70% with a bright wavy surface line and bubbles, pale glass above
    lvl = 0.7 + 0.02 * np.sin(u * 2 * np.pi * 3)
    wcol = col((0.2, 0.55, 0.95)) * (0.75 + 0.35 * v)[..., None]
    w = np.where((v < lvl)[..., None], wcol, col((0.7, 0.86, 0.95)))
    w = np.where((np.abs(v - lvl) < 0.025)[..., None], col((0.85, 0.97, 1.0)), w)
    bub = np.zeros_like(u, bool)
    rb = np.random.default_rng(4)
    for _ in range(7):
        bx, by, br = rb.random(), rb.random() * 0.55 + 0.05, 0.02 + rb.random() * 0.025
        bub |= np.abs(np.hypot(u - bx, v - by) - br) < 0.008
    w = np.where(bub[..., None], col((0.8, 0.95, 1.0)), w)
    put("water", w)
    # leather: tan with stitching along top and bottom
    lt = col((0.6, 0.4, 0.24)) * (0.85 + 0.08 * n1 + 0.06 * (g - 0.5))[..., None]
    st = ((np.abs(v - 0.08) < 0.02) | (np.abs(v - 0.92) < 0.02)) & (((u * 24) % 1.0) < 0.55)
    put("leather", np.where(st[..., None], col((0.9, 0.82, 0.62)), lt))
    # metal: dark iron plate with rivets and edge wear
    m = col((0.36, 0.36, 0.38)) * (0.88 + 0.06 * n2 + 0.05 * (g - 0.5))[..., None]
    riv = (np.hypot(((u * 6) % 1.0) - 0.5, (v % 0.25) / 0.25 - 0.85) < 0.12)
    m = np.where(riv[..., None], col((0.62, 0.62, 0.64)), m)
    m = np.where(((v > 0.94) | (v < 0.05))[..., None], col((0.6, 0.6, 0.62)), m)
    put("metal", m)
    # brass: brushed (streaks along u)
    br = _smooth_noise(np.random.default_rng(5), CELL, CELL, 1, 9)
    put("brass", col((0.82, 0.62, 0.3)) * (0.9 + 0.06 * br[::1, ::1] + 0.04 * np.sin(v * 90))[..., None])
    # wood: plank grain
    wd = (0.5 + 0.5 * np.sin(u * 30 + 3 * n1)) * 0.15
    put("wood", col((0.5, 0.31, 0.16)) * (0.85 + wd + 0.05 * (g - 0.5))[..., None])
    # glass: teal, deep at the root to pale at the tip, with inner streaks
    gl = col((0.1, 0.45, 0.5)) * (1 - v)[..., None] + col((0.75, 1.0, 0.96)) * v[..., None]
    streak = np.abs(np.sin(u * 2 * np.pi * 3 + v * 2)) > 0.96
    put("glass", np.where(streak[..., None], gl * 1.25, gl))
    # the swatch cell
    cx, cy = 3, 3
    for k, name in enumerate(SW_ORDER):
        r0 = cy * CELL + (3 - k // 4) * 16
        c0 = cx * CELL + (k % 4) * 16
        img[r0:r0 + 16, c0:c0 + 16] = SWATCH[name]
    return img


def save_palette():
    a = paint()
    im = bpy.data.images.new("goods_palette", TEX, TEX, alpha=False)
    rgba = np.ones((TEX, TEX, 4), np.float32)
    rgba[..., :3] = a[::-1]  # Blender's rows run bottom to top
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw = PALETTE
    im.file_format = "PNG"
    im.save()
    return PALETTE


# ---------------------------------------------------------------- geometry
_parts = []


def reset():
    global _parts
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _parts = []


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def new_bm():
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    return bm


def signed_volume(faces):
    v = 0.0
    for f in faces:
        vs = [x.co for x in f.verts]
        for i in range(1, len(vs) - 1):
            v += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
    return v


def outward(bm, faces):
    if signed_volume(faces) < 0:
        bmesh.ops.reverse_faces(bm, faces=faces)


def uv_faces(bm, faces, kind, mat=None, box=None):
    """kind: "s:<swatch>", "c:<panel>" (round the local Z axis, v up it), "f:<panel>" (planar: local x across,
    local z up), "y:<panel>" (planar: local x across, local y up), "l:<panel>" (local z along u, angle round as v).
    box: (lo, hi) local bounds for the panel's 0..1."""
    uvl = bm.loops.layers.uv.active
    inv = mat.inverted() if mat is not None else Matrix.Identity(4)
    m, name = kind.split(":")
    if m == "s":
        for f in faces:
            for l in f.loops:
                l[uvl].uv = sw_uv(name)
        return
    lo, hi = box
    for f in faces:
        qs = [inv @ l.vert.co for l in f.loops]
        if m in "cl":
            axis_val = [q.z for q in qs]
            ang = [(math.atan2(q.y, q.x) / (2 * math.pi)) % 1.0 for q in qs]
            if max(ang) - min(ang) > 0.5:
                ang = [a + 1.0 if a < 0.5 else a for a in ang]
            for l, a, z in zip(f.loops, ang, axis_val):
                t = (z - lo.z) / max(1e-6, hi.z - lo.z)
                a = a / 1.08  # the seam face reaches past 1
                l[uvl].uv = panel_uv(name, a, t) if m == "c" else panel_uv(name, t, a)
        else:
            for l, q in zip(f.loops, qs):
                a = (q.x - lo.x) / max(1e-6, hi.x - lo.x)
                b = ((q.z - lo.z) / max(1e-6, hi.z - lo.z)) if m == "f" else ((q.y - lo.y) / max(1e-6, hi.y - lo.y))
                l[uvl].uv = panel_uv(name, a, b)


def revolve(bm, prof, seg, mat=Matrix.Identity(4), phase=0.0, closed=False, jitter=0.0, seed=0):
    """A solid of revolution about local Z: prof [(r, z, kind)], kind painting the band from this point to the
    next. jitter: rough, hand-made wobble of the radius."""
    rnd = random.Random(seed)
    zs = [p[1] for p in prof]
    rmax = max(p[0] for p in prof)
    box = (Vector((-rmax, -rmax, min(zs))), Vector((rmax, rmax, max(zs))))
    rings = []
    for r, z, _ in prof:
        if r < 1e-7:
            rings.append([bm.verts.new(mat @ Vector((0, 0, z)))])
        else:
            ring = []
            for i in range(seg):
                a = phase + 2 * math.pi * i / seg
                rr = r * (1 + jitter * (noise.noise(Vector((math.cos(a) * 2.3, math.sin(a) * 2.3, z * 5 + seed))) +
                                        0.4 * (rnd.random() - 0.5)))
                ring.append(bm.verts.new(mat @ Vector((rr * math.cos(a), rr * math.sin(a), z))))
            rings.append(ring)
    faces = []
    n = len(prof) if closed else len(prof) - 1
    for j in range(n):
        a, b = rings[j], rings[(j + 1) % len(prof)]
        fs = []
        for i in range(seg):
            i2 = (i + 1) % seg
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                fs.append(bm.faces.new((a[0], b[i2], b[i])))
            elif len(b) == 1:
                fs.append(bm.faces.new((a[i], a[i2], b[0])))
            else:
                fs.append(bm.faces.new((a[i], a[i2], b[i2], b[i])))
        uv_faces(bm, fs, prof[j][2], mat, box)
        faces += fs
    outward(bm, faces)
    return faces


def aim(p0, d, up=(0, 0, 1)):
    d = Vector(d).normalized()
    q = d.to_track_quat("Z", "Y")
    return Matrix.Translation(Vector(p0)) @ q.to_matrix().to_4x4()


def rod(bm, p0, p1, r0, r1, seg, kind):
    p0, p1 = Vector(p0), Vector(p1)
    L = (p1 - p0).length
    return revolve(bm, [(0, 0, kind), (r0, 0, kind), (r1, L, kind), (0, L, kind)], seg, aim(p0, p1 - p0))


def torus(bm, R, r, seg, cs, kind, mat=Matrix.Identity(4), arc=1.0, squash=1.0):
    """A ring about local Z (arc < 1: a closed bent bar over that share of the turn, its ends capped)."""
    full = arc >= 0.999
    n = seg if full else seg + 1
    rings = []
    for i in range(n):
        a = 2 * math.pi * arc * i / seg
        c = Vector((math.cos(a), math.sin(a), 0))
        rings.append([bm.verts.new(mat @ (c * (R + r * math.cos(2 * math.pi * k / cs)) +
                                          Vector((0, 0, r * squash * math.sin(2 * math.pi * k / cs)))))
                      for k in range(cs)])
    fs = []
    for i in range(n if full else n - 1):
        A, B = rings[i], rings[(i + 1) % n]
        for k in range(cs):
            k2 = (k + 1) % cs
            fs.append(bm.faces.new((A[k], A[k2], B[k2], B[k])))
    if not full:
        fs.append(bm.faces.new(rings[0]))
        fs.append(bm.faces.new(list(reversed(rings[-1]))))
    uv_faces(bm, fs, kind)
    outward(bm, fs)
    return fs


def lump(bm, centre, size, kind, seed, subdiv=1, rough=0.25):
    """A rough rock: a pushed-about ico sphere."""
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
    rnd = random.Random(seed)
    c = Vector(centre)
    vmap = {}
    for v in tmp.verts:
        k = 1 + rough * (noise.noise(v.co * 1.7 + Vector((seed, 0, 0))) + 0.5 * (rnd.random() - 0.5))
        p = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) * k
        vmap[v] = bm.verts.new(c + p)
    fs = [bm.faces.new([vmap[v] for v in f.verts]) for f in tmp.faces]
    tmp.free()
    box = (c - Vector(size) * 1.3, c + Vector(size) * 1.3)
    uv_faces(bm, fs, kind, None, box) if not kind.startswith("s:") else uv_faces(bm, fs, kind)
    outward(bm, fs)
    return fs


def extrude(bm, poly, y0, y1, kind_face, kind_side, mat=Matrix.Identity(4), box=None):
    """A closed prism from a polygon in local (x, z), run along local Y from y0 to y1."""
    a = [bm.verts.new(mat @ Vector((x, y0, z))) for x, z in poly]
    b = [bm.verts.new(mat @ Vector((x, y1, z))) for x, z in poly]
    caps = [bm.faces.new(a), bm.faces.new(list(reversed(b)))]
    n = len(poly)
    sides = [bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for i in range(n)]
    xs = [p[0] for p in poly]
    zs = [p[1] for p in poly]
    bx = box or (Vector((min(xs), min(y0, y1), min(zs))), Vector((max(xs), max(y0, y1), max(zs))))
    uv_faces(bm, caps, kind_face, mat, bx)
    uv_faces(bm, sides, kind_side, mat, bx)
    res = bmesh.ops.triangulate(bm, faces=caps, quad_method="BEAUTY", ngon_method="EAR_CLIP")
    outward(bm, list(res["faces"]) + sides)
    return sides


def sweep(bm, path, width, thick, kind):
    """A thin band (cloth) along a path of points, its width across local X, with thickness: a closed solid.
    u along the path, v across."""
    path = [Vector(p) for p in path]
    rings = []
    total = sum((b - a).length for a, b in zip(path[:-1], path[1:]))
    acc = 0.0
    ts = [0.0]
    for a, b in zip(path[:-1], path[1:]):
        acc += (b - a).length
        ts.append(acc / total)
    for k, p in enumerate(path):
        t = (path[min(k + 1, len(path) - 1)] - path[max(k - 1, 0)]).normalized()
        side = Vector((1, 0, 0))
        nrm = side.cross(t).normalized()
        w = width / 2
        rings.append([bm.verts.new(p + side * sx * w + nrm * nz * thick / 2) for sx, nz in ((-1, 1), (1, 1), (1, -1),
                                                                                            (-1, -1))])
    uvl = bm.loops.layers.uv.active
    fs = []
    for k in range(len(rings) - 1):
        A, B = rings[k], rings[k + 1]
        for q in range(4):
            f = bm.faces.new((A[q], A[(q + 1) % 4], B[(q + 1) % 4], B[q]))
            fs.append(f)
            for l in f.loops:
                i = (A + B).index(l.vert)
                tt = ts[k] if i < 4 else ts[k + 1]
                across = 0.0 if (i % 4) in (0, 3) else 1.0
                l[uvl].uv = panel_uv(kind, across, 1.0 - tt)
    end = [bm.faces.new(rings[0]), bm.faces.new(list(reversed(rings[-1])))]
    uv_faces(bm, end, "s:magenta")
    outward(bm, fs + end)
    return fs


def finish(name, bm, sharp=48):
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(sharp))
    _parts.append(ob)
    return ob


# ---------------------------------------------------------------- the goods
def water():
    bm = new_bm()
    # the flask: a ribbed leather body, a window band showing the water, a brass shoulder, neck and cap
    revolve(bm, [(0, 0.0, "c:leather"), (0.26, 0.0, "c:leather"), (0.33, 0.04, "c:leather"), (0.37, 0.14, "c:leather"),
                 (0.38, 0.22, "c:water"), (0.38, 0.5, "c:leather"), (0.36, 0.6, "c:brass"), (0.3, 0.7, "c:brass"),
                 (0.17, 0.78, "c:brass"), (0.12, 0.82, "s:brass"), (0.12, 0.86, "s:dark"), (0, 0.86, "s:dark")], 20)
    # the window band, set a hair proud so its painted water sits in its own band
    revolve(bm, [(0, 0.2, "s:brass"), (0.395, 0.2, "s:brass"), (0.395, 0.23, "c:water"), (0.385, 0.235, "c:water"),
                 (0.385, 0.485, "s:brass"), (0.395, 0.49, "s:brass"), (0.395, 0.52, "s:brass"), (0, 0.52, "s:brass")], 20)
    # cap with a ring pull
    revolve(bm, [(0, 0.84, "s:brass"), (0.15, 0.84, "s:brass"), (0.16, 0.9, "s:brass"), (0.13, 0.94, "s:brass"),
                 (0, 0.95, "s:brass")], 12)
    torus(bm, 0.07, 0.016, 12, 5, "s:brass", Matrix.Translation((0, 0, 1.0)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    # straps: two bands and a carrying loop over the shoulder
    for z in (0.1, 0.58):
        torus(bm, 0.37 if z < 0.3 else 0.355, 0.022, 20, 4, "s:leather_d", Matrix.Translation((0, 0, z)), squash=1.6)
    torus(bm, 0.36, 0.025, 14, 4, "s:leather_d", Matrix.Translation((0, 0, 0.58)) @ Matrix.Rotation(math.pi / 2, 4, "X"),
          arc=0.5, squash=1.0)
    # a drop of water over it
    revolve(bm, [(0, 1.02, "s:water"), (0.055, 1.05, "s:water"), (0.07, 1.09, "s:water"), (0.05, 1.13, "s:water"),
                 (0.02, 1.17, "s:water"), (0, 1.2, "s:water")], 10)
    finish("water", bm)


def spice():
    """The common grade: coarse orange grains heaped high in a rough open clay bowl, spilled, a wooden scoop."""
    bm = new_bm()
    revolve(bm, [(0, 0.0, "c:clay"), (0.3, 0.0, "c:clay"), (0.44, 0.08, "c:clay"), (0.54, 0.22, "c:clay"),
                 (0.58, 0.34, "c:clay"), (0.55, 0.37, "c:clay"), (0.5, 0.3, "c:clay"), (0.4, 0.14, "c:clay"),
                 (0, 0.1, "c:clay")], 18, jitter=0.05, seed=2)
    # the heap: lumpy, well over the rim
    prof = [(0.53, 0.3, "f:grain_o")]
    for k in range(1, 7):
        t = k / 7
        prof.append((0.53 * (1 - t) ** 0.8, 0.3 + 0.36 * math.sin(t * math.pi / 2) ** 1.2, "f:grain_o"))
    prof.append((0, 0.68, "f:grain_o"))
    prof = [(0, 0.2, "f:grain_o")] + prof
    revolve(bm, prof, 18, jitter=0.09, seed=5)
    # grains spilled at the foot
    rnd = random.Random(8)
    for k in range(7):
        a = rnd.uniform(-1.9, -0.6)
        d = rnd.uniform(0.6, 0.78)
        lump(bm, (d * math.cos(a), d * math.sin(a), 0.035), (0.05, 0.045, 0.035), "s:orange", 30 + k, subdiv=1, rough=0.3)
    # a wooden scoop pushed into the heap
    p0 = Vector((0.12, -0.05, 0.5))
    d = Vector((0.55, 0.2, 0.6)).normalized()
    rod(bm, p0, p0 + d * 0.62, 0.028, 0.024, 6, "s:wood")
    revolve(bm, [(0, -0.07, "s:wood"), (0.09, -0.06, "s:wood"), (0.1, 0.02, "s:wood"), (0.07, 0.03, "s:wood"),
                 (0, 0.0, "s:wood")], 10, aim(p0 - d * 0.02, -d))
    finish("spice", bm)


def rose():
    """The finer grade: fine magenta powder in a tall glazed urn with two handles, the lid lifted off it."""
    bm = new_bm()
    revolve(bm, [(0, 0.0, "c:glaze"), (0.17, 0.0, "c:glaze"), (0.19, 0.03, "c:glaze"), (0.12, 0.09, "c:glaze"),
                 (0.2, 0.18, "c:glaze"), (0.3, 0.32, "c:glaze"), (0.33, 0.45, "c:glaze"), (0.3, 0.58, "c:glaze"),
                 (0.2, 0.68, "c:glaze"), (0.14, 0.74, "c:glaze"), (0.14, 0.78, "c:glaze"), (0.19, 0.8, "c:glaze"),
                 (0.19, 0.83, "s:gold"), (0.15, 0.83, "s:gold"), (0, 0.78, "s:gold")], 24)
    # the powder: a smooth fine cone filling the mouth
    revolve(bm, [(0, 0.79, "c:grain_m"), (0.155, 0.8, "c:grain_m"), (0.12, 0.86, "c:grain_m"),
                 (0.05, 0.9, "c:grain_m"), (0, 0.91, "c:grain_m")], 16)
    # two handles from shoulder to neck
    for sx in (-1, 1):
        m = Matrix.Translation((sx * 0.25, 0, 0.62)) @ Matrix.Rotation(math.pi / 2, 4, "X") @ \
            Matrix.Rotation(math.radians(-40 if sx > 0 else 220), 4, "Z")
        torus(bm, 0.1, 0.022, 10, 6, "s:gold", m, arc=0.55)
    # the lid, lifted and tipped back off the mouth: a dome with a finial
    lm = Matrix.Translation((0.0, -0.12, 1.0)) @ Matrix.Rotation(math.radians(-28), 4, "X")
    revolve(bm, [(0, -0.01, "s:gold"), (0.2, -0.01, "s:gold"), (0.2, 0.02, "c:glaze"), (0.17, 0.07, "c:glaze"),
                 (0.08, 0.11, "s:gold"), (0.03, 0.13, "s:gold"), (0.05, 0.17, "s:gold"), (0, 0.2, "s:gold")], 20, lm)
    finish("rose", bm)


def azure():
    """The rarest: one glowing iridescent pinch held in a gold reliquary, a cage of arches over a pedestal."""
    bm = new_bm()
    revolve(bm, [(0, 0.0, "s:plum"), (0.36, 0.0, "c:gold"), (0.38, 0.05, "c:gold"), (0.3, 0.09, "c:gold"),
                 (0.3, 0.13, "s:plum"), (0.2, 0.16, "c:gold"), (0.12, 0.24, "c:gold"), (0.12, 0.32, "c:gold"),
                 (0.26, 0.36, "c:gold"), (0.27, 0.4, "c:gold"), (0, 0.41, "c:gold")], 8, phase=math.pi / 8)
    # a small cushion and the pinch, floating, a fine halo round it
    revolve(bm, [(0, 0.4, "s:plum"), (0.12, 0.41, "s:plum"), (0.13, 0.44, "s:plum"), (0.08, 0.46, "s:plum"),
                 (0, 0.46, "s:plum")], 12)
    revolve(bm, [(0, 0.5, "c:grain_a"), (0.06, 0.52, "c:grain_a"), (0.085, 0.57, "c:grain_a"), (0.06, 0.62, "c:grain_a"),
                 (0, 0.64, "c:grain_a")], 12)
    torus(bm, 0.14, 0.009, 20, 4, "s:azure", Matrix.Translation((0, 0, 0.57)) @ Matrix.Rotation(0.35, 4, "X"))
    # four arches from the rim up to a crown, a spire and a finial stone on top
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        m = Matrix.Translation((0, 0, 0.4)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
        torus(bm, 0.25, 0.018, 12, 5, "s:gold", m, arc=0.24)  # short of the top, so the four ends never meet
    revolve(bm, [(0, 0.62, "c:gold"), (0.05, 0.63, "c:gold"), (0.06, 0.68, "c:gold"), (0.03, 0.72, "c:gold"),
                 (0.012, 0.88, "c:gold"), (0, 0.9, "c:gold")], 8)
    revolve(bm, [(0, 0.88, "s:azure"), (0.035, 0.9, "s:azure"), (0.035, 0.93, "s:azure"), (0, 0.96, "s:azure")], 6)
    finish("azure", bm)


def ore():
    """Rough ore lumps in a small iron mine cart."""
    bm = new_bm()
    # the tub: a square tapered bin with walls (a turned shape on four sides)
    q = math.pi / 4
    revolve(bm, [(0, 0.16, "c:metal"), (0.34, 0.16, "c:metal"), (0.5, 0.56, "c:metal"), (0.53, 0.6, "s:steel"),
                 (0.47, 0.6, "s:steel"), (0.32, 0.22, "s:dark"), (0, 0.22, "s:dark")], 4, phase=q)
    # axles and wheels
    for y in (-0.2, 0.2):
        rod(bm, (-0.36, y, 0.11), (0.36, y, 0.11), 0.03, 0.03, 6, "s:steel")
        for x in (-0.3, 0.3):
            m = Matrix.Translation((x + (0.03 if x > 0 else -0.03), y, 0.11)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
            revolve(bm, [(0, -0.04, "s:dark"), (0.11, -0.04, "s:dark"), (0.11, 0.04, "s:steel"), (0.05, 0.05, "s:steel"),
                         (0, 0.05, "s:steel")], 12, m)
    # the ore, heaped over the rim
    for k, (x, y, z, s) in enumerate([(0.0, 0.0, 0.6, 0.2), (-0.2, 0.1, 0.56, 0.15), (0.2, -0.08, 0.57, 0.16),
                                       (0.1, 0.2, 0.55, 0.13), (-0.12, -0.16, 0.58, 0.13), (0.05, -0.02, 0.76, 0.12)]):
        lump(bm, (x, y, z), (s, s * 0.9, s * 0.8), "f:rock", 50 + k, subdiv=1, rough=0.3)
    finish("ore", bm)


def silk():
    """A bolt of patterned silk on its spindle, resting on two blocks, a length unrolled down to the floor."""
    bm = new_bm()
    R, L = 0.24, 0.78
    m = Matrix.Translation((-L / 2, 0, 0.34)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
    revolve(bm, [(0, 0.0, "s:magenta"), (R, 0.0, "c:silk"), (R, L, "s:magenta"), (0, L, "s:magenta")], 20, m)
    # the spindle with turned knobs
    rod(bm, (-0.52, 0, 0.34), (0.52, 0, 0.34), 0.035, 0.035, 8, "s:wood")
    for sx in (-1, 1):
        mm = Matrix.Translation((sx * 0.52, 0, 0.34)) @ Matrix.Rotation(sx * math.pi / 2, 4, "Y")
        revolve(bm, [(0, 0.0, "s:wood"), (0.06, 0.0, "s:wood"), (0.07, 0.04, "s:gold"), (0.04, 0.08, "s:gold"),
                     (0, 0.09, "s:gold")], 10, mm)
    # two wooden blocks it rests on
    for x in (-0.3, 0.3):
        extrude(bm, [(-0.06, 0.0), (0.06, 0.0), (0.06, 0.12), (-0.06, 0.12)], -0.16, 0.16, "y:wood", "y:wood",
                Matrix.Translation((x, 0, 0)))
    # the unrolled length: off the front of the roll, down and out across the floor in a soft fold
    pts = []
    for k in range(7):  # over the front of the roll, from the top round to the front
        a = math.pi * 0.5 * k / 6
        pts.append((0, -(R + 0.012) * math.sin(a), 0.34 + (R + 0.012) * math.cos(a)))
    for k in range(1, 8):  # down to the floor and out with a little ripple
        t = k / 7
        y = -(R + 0.012) - 0.32 * t ** 1.4
        z = max(0.012, 0.34 * (1 - t) ** 1.6) + 0.02 * math.sin(t * 9) * (1 - t)
        pts.append((0, y, z))
    sweep(bm, pts, 0.62, 0.016, "silk")
    finish("silk", bm)


def gear_poly(r, teeth, depth, phase=0.0):
    pts = []
    for k in range(teeth):
        a0 = phase + 2 * math.pi * k / teeth
        step = 2 * math.pi / teeth
        for f, rr in ((0.0, r - depth), (0.18, r - depth), (0.3, r), (0.62, r), (0.74, r - depth)):
            a = a0 + f * step
            pts.append((rr * math.cos(a), rr * math.sin(a)))
    return pts


def parts():
    """Two meshing gears on a bracket."""
    bm = new_bm()
    # the base and the two uprights
    extrude(bm, [(-0.42, 0.0), (0.42, 0.0), (0.42, 0.08), (-0.42, 0.08)], -0.22, 0.22, "f:metal", "f:metal")
    for x in (-0.1, 0.32):
        h = 0.5 if x < 0 else 0.3
        extrude(bm, [(-0.05, 0.08), (0.05, 0.08), (0.04, h + 0.06), (-0.04, h + 0.06)], 0.1, 0.16, "f:metal",
                "f:metal", Matrix.Translation((x, 0, 0)))
    # the big gear (axis along Y) and the small one meshing with it
    for (x, z, r, n, d, ph, y0) in ((-0.1, 0.5, 0.34, 14, 0.06, 0.0, -0.06), (0.32, 0.3, 0.17, 7, 0.05, 0.2, -0.05)):
        m = Matrix.Translation((x, 0, z))
        poly = [(px, pz) for px, pz in gear_poly(r, n, d, ph)]
        extrude(bm, poly, y0, y0 + 0.1, "f:brass", "s:brass", m, (Vector((-r, -0.1, -r)), Vector((r, 0.1, r))))
        rm = m @ Matrix.Rotation(-math.pi / 2, 4, "X")
        revolve(bm, [(0, -0.09, "s:steel"), (r * 0.3, -0.09, "s:steel"), (r * 0.3, -0.05, "s:steel"),
                     (r * 0.22, -0.04, "s:dark"), (r * 0.22, 0.1, "s:steel"), (0.035, 0.12, "s:steel"),
                     (0, 0.12, "s:steel")], 10, rm)
    finish("parts", bm)


def glass():
    """A cluster of hexagonal glass crystals out of a rock."""
    bm = new_bm()
    lump(bm, (0, 0, 0.07), (0.38, 0.32, 0.1), "f:rock", 61, subdiv=2, rough=0.2)
    for (h, r, tx, ty, x, y) in ((0.82, 0.13, 0.0, 0.0, 0.0, 0.0), (0.56, 0.1, 0.35, -0.25, 0.16, -0.06),
                                 (0.5, 0.09, -0.4, -0.15, -0.16, -0.04), (0.38, 0.075, 0.2, 0.45, 0.06, 0.14),
                                 (0.33, 0.07, -0.3, 0.4, -0.12, 0.12), (0.26, 0.06, 0.55, 0.1, 0.24, 0.06)):
        m = Matrix.Translation((x, y, 0.08)) @ Matrix.Rotation(tx, 4, "Y") @ Matrix.Rotation(ty, 4, "X")
        revolve(bm, [(0, -0.05, "c:glass"), (r, -0.05, "c:glass"), (r, h, "c:glass"), (0, h + r * 1.6, "c:glass")], 6,
                m, phase=0.3)
    finish("glass", bm)


def relics():
    """An ancient stone mask with gold inlay, on a stand."""
    bm = new_bm()
    revolve(bm, [(0, 0.0, "c:rock"), (0.24, 0.0, "c:rock"), (0.24, 0.07, "s:gold"), (0.2, 0.09, "c:rock"),
                 (0.2, 0.14, "c:rock"), (0, 0.14, "c:rock")], 4, phase=math.pi / 4)
    rod(bm, (0, 0.02, 0.14), (0, 0.02, 0.32), 0.03, 0.03, 6, "s:gold")
    # the mask: the front of a long ellipsoid shell, thick; its face painted on (u across, v up)
    W, D, H, cz = 0.3, 0.16, 0.42, 0.66
    segs, rows = 16, 14
    outer, inner = [], []
    for j in range(rows + 1):
        th = -math.pi / 2 + math.pi * j / rows
        row_o, row_i = [], []
        for i in range(segs + 1):
            ph = -math.pi * 0.5 + math.pi * i / segs  # the front half, -90..90 round the front
            x = W * math.cos(th) * math.sin(ph)
            y = -D * math.cos(th) * math.cos(ph)
            z = cz + H * math.sin(th) * (1.0 + 0.08 * (math.sin(th) > 0))
            row_o.append(bm.verts.new((x, y, z)))
            row_i.append(bm.verts.new((x * 0.88, y * 0.75 + 0.02, cz + (z - cz) * 0.92)))
        outer.append(row_o)
        inner.append(row_i)
    uvl = bm.loops.layers.uv.active
    fs = []
    for j in range(rows):
        for i in range(segs):
            for grid, flip in ((outer, False), (inner, True)):
                q = (grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i])
                if flip:
                    q = tuple(reversed(q))
                try:
                    f = bm.faces.new(q)
                except ValueError:
                    continue
                fs.append(f)
                for l in f.loops:
                    if grid is outer:
                        l[uvl].uv = panel_uv("mask", 0.5 + l.vert.co.x / (2 * W), 0.5 + (l.vert.co.z - cz) / (2 * H * 1.04))
                    else:
                        l[uvl].uv = sw_uv("stone")
    # close the rim between outer and inner
    def rim(a, b):
        for k in range(len(a) - 1):
            try:
                f = bm.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
            except ValueError:
                continue
            fs.append(f)
            for l in f.loops:
                l[uvl].uv = sw_uv("stone")
    rim([outer[j][0] for j in range(rows + 1)], [inner[j][0] for j in range(rows + 1)])
    rim([outer[j][segs] for j in range(rows + 1)], [inner[j][segs] for j in range(rows + 1)])
    bmesh.ops.remove_doubles(bm, verts=[v for r in outer + inner for v in r], dist=1e-6)
    fs = [f for f in fs if f.is_valid]
    bmesh.ops.recalc_face_normals(bm, faces=fs)
    outward(bm, fs)
    # a gold crest over the brow
    torus(bm, 0.2, 0.02, 12, 5, "s:gold", Matrix.Translation((0, -0.02, cz + 0.2)) @ Matrix.Rotation(math.pi / 2, 4, "X")
          @ Matrix.Rotation(math.radians(20), 4, "Z"), arc=0.39)
    finish("relics", bm, sharp=60)


def crate():
    """A ribbed cargo canister with a handle: the stand-in for any good without its own model."""
    bm = new_bm()
    prof = [(0, 0.0, "c:metal"), (0.3, 0.0, "c:metal"), (0.34, 0.04, "c:metal")]
    for z in (0.1, 0.36, 0.62):
        prof += [(0.34, z, "s:orange"), (0.37, z + 0.01, "s:orange"), (0.37, z + 0.06, "s:orange"),
                 (0.34, z + 0.07, "c:metal")]
    prof += [(0.34, 0.76, "c:metal"), (0.28, 0.8, "s:steel"), (0.12, 0.82, "s:steel"), (0, 0.82, "s:steel")]
    revolve(bm, prof, 8, phase=math.pi / 8)
    torus(bm, 0.12, 0.02, 10, 5, "s:steel", Matrix.Translation((0, 0, 0.82)) @ Matrix.Rotation(math.pi / 2, 4, "X"),
          arc=0.5)
    finish("crate", bm)


GOODS = {"water": water, "spice": spice, "rose": rose, "azure": azure, "ore": ore, "silk": silk, "parts": parts,
         "glass": glass, "relics": relics, "crate": crate}


# ---------------------------------------------------------------- checks, export
def check(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    seen, bad, opened, pieces = set(), 0, 0, 0
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, isl = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop()
            isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        pieces += 1
        if any(not e.is_manifold for g in isl for e in g.edges):
            opened += 1
            continue
        if signed_volume(isl) < 0:
            bad += 1
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    bm.free()
    d = ob.dimensions
    print("GOOD %s pieces %d inside-out %d open %d tris %d size %.2f x %.2f x %.2f" %
          (ob.name, pieces, bad, opened, tris, d.x, d.y, d.z))
    return bad


def material():
    m = bpy.data.materials.new("goods_palette")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(PALETTE, check_existing=True)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.55
    return m


def build(name):
    reset()
    GOODS[name]()
    ob = _parts[0]
    bad = check(ob)
    ob.data.materials.append(material())
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_apply=True,
                              export_yup=True, export_image_format="NONE")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, name + ".blend"))
    return bad


# ---------------------------------------------------------------- pictures
def studio(w, h):
    s = bpy.context.scene
    try:
        s.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        s.render.engine = "BLENDER_EEVEE"
    s.render.resolution_x, s.render.resolution_y = w, h
    wd = bpy.data.worlds.new("w")
    s.world = wd
    wd.use_nodes = True
    wd.node_tree.nodes["Background"].inputs[0].default_value = (0.16, 0.13, 0.11, 1)
    for nm, rot, en in (("sun", (50, 0, -35), 3.4), ("fill", (70, 0, 140), 1.0), ("rim", (-60, 0, 200), 1.4)):
        l = link(bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN")))
        l.data.energy = en
        l.rotation_euler = [math.radians(a) for a in rot]
    s.view_settings.view_transform = "Standard"


def cam_at(loc, target, ortho=None, lens=50):
    s = bpy.context.scene
    if s.camera is None:
        s.camera = link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    c = s.camera
    if ortho:
        c.data.type = "ORTHO"
        c.data.ortho_scale = ortho
    else:
        c.data.type = "PERSP"
        c.data.lens = lens
    c.location = Vector(loc)
    c.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def grid(paths, cols, out):
    ims = []
    for p in paths:
        im = bpy.data.images.load(p)
        w, h = im.size
        ims.append(np.array(im.pixels[:], np.float32).reshape(h, w, 4))
        bpy.data.images.remove(im)
    h, w = ims[0].shape[:2]
    rows = (len(ims) + cols - 1) // cols
    big = np.zeros((rows * h, cols * w, 4), np.float32)
    big[..., 3] = 1
    for k, a in enumerate(ims):
        r, c = k // cols, k % cols
        big[(rows - 1 - r) * h:(rows - r) * h, c * w:(c + 1) * w] = a
    im = bpy.data.images.new("grid", cols * w, rows * h)
    im.pixels.foreach_set(big.ravel())
    im.filepath_raw = out
    im.file_format = "PNG"
    im.save()


def views(name):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(ART, name + ".blend"))
    studio(300, 300)
    t = Vector((0, 0, 0.5))
    d = 3.4
    shots = []
    tmp = os.path.join(LOOK, "_" + name)
    os.makedirs(tmp, exist_ok=True)
    for k, off in enumerate([(0, -d, 0.9), (d, 0, 0.9), (0, d, 0.9), (-d, 0, 0.9), (0.01, -0.3, d), (0.01, -0.3, -d)]):
        cam_at(t + Vector(off), t, lens=50)
        p = os.path.join(tmp, "%d.png" % k)
        render(p)
        shots.append(p)
    cam_at(t + Vector((1.0, -1.7, 0.6)), t + Vector((0, 0, 0.05)), lens=50)
    p = os.path.join(tmp, "close.png")
    render(p)
    shots.append(p)
    grid(shots, 7, os.path.join(LOOK, name + "_views.png"))


def sheet():
    """All the goods, new (top) and old (under), from the market camera's side and height."""
    reset()
    studio(1800, 420)
    old_img = bpy.data.images.load(os.path.join(OLD, "goods_palette.png"))
    oldm = bpy.data.materials.new("old")
    oldm.use_nodes = True
    bs = next(n for n in oldm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    tx = oldm.node_tree.nodes.new("ShaderNodeTexImage")
    tx.image = old_img
    tx.interpolation = "Closest"
    oldm.node_tree.links.new(tx.outputs["Color"], bs.inputs["Base Color"])
    newm = material()
    for k, name in enumerate(ORDER):
        for row, (path, m) in enumerate(((os.path.join(OUT, name + ".glb"), newm),
                                        (os.path.join(OLD, name + ".glb"), oldm))):
            if not os.path.exists(path):
                continue
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=path)
            for o in set(bpy.data.objects) - before:
                if o.type == "MESH":
                    o.data.materials.clear()
                    o.data.materials.append(m)
                if o.parent is None:
                    o.location = Vector((k * 1.6 - 7.2, 0, 0 if row == 0 else -1.7))
    # the market camera looks down 14 degrees from the front (-Y in Blender)
    a = math.radians(14)
    cam_at((0, -40 * math.cos(a), 40 * math.sin(a) - 0.3), (0, 0, -0.3), ortho=17.0)
    render(os.path.join(LOOK, "goods_old_new.png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(ART, exist_ok=True)
    save_palette()
    bad = 0
    for name in ONLY:
        bad += build(name)
    print("GOODS DONE inside-out %d" % bad)
    if LOOK:
        os.makedirs(LOOK, exist_ok=True)
        for name in ONLY:
            views(name)
        sheet()


main()
