# Builds the orbital station, the three satellites and one city miniature per house (the user, 2026-12-21: "We need
# to make concept art / models for a space station, satellites, and building miniatures to put on the planets to
# represent cities"). Concepts: art/concept/stations/ (06 station, 07 satellites, 08 cities) and art/concept/houses/
# (each house's city and colours). Houses and colours: DESIGN.md "Houses".
#
# Colour lives in textures, after build_goods.py: every part is given a ROLE (main plate, second plate, accent, trim,
# dark recess, glow, window, ground, special) and its UVs are laid into that role's swatch of a 4x4 palette (256 px).
# A house's look is just its palette: assets/models/stations/palettes/<house>.png (colour) and <house>_emit.png (only
# the glow and window swatches lit). Station and satellites are one mesh each, exported with the neutral sand palette;
# a house-coloured variant is the same glb with that house's two palette PNGs put on its material (albedo and
# emission textures), so 14 looks cost no extra meshes. Each city is its own mesh (the houses build differently) and
# is exported with its own house's palette inside.
#
# Units are metres like the fleet (ships 4-15 m): station ~48 m across, satellites ~5-8 m, city bases ~5 m across.
# Forward is -Z in Godot (exported Y-up); a city stands on its origin, a station and satellites are centred.
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P tools/build_stations.py
#   ... -- --look <dir>     also renders each from four sides and above (backfaces culled) to <dir>
#   ... -- --only city_karst,station    build only these
import bpy, bmesh, math, os, random, sys
import numpy as np
from mathutils import Vector, Matrix, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_ST = os.path.join(ROOT, "assets", "models", "stations")
OUT_CITY = os.path.join(ROOT, "assets", "models", "cities")
PAL_DIR = os.path.join(OUT_ST, "palettes")
ART = os.path.join(ROOT, "art", "stations")
TEX = 256
GRID = 4
SW = TEX // GRID

# ---- roles and palettes ----
ROLES = ["base", "base2", "accent", "trim", "dark", "glow", "window", "ground", "special"]
GLOWING = ("glow", "window")

# Each house: (base, base2, accent, trim, dark, glow, window, ground, special). Claude's picks after the house sheets.
# The four faction seats (ossuren, vael, karst, nacre) follow the cards' house colours (GoodsCard.SUITS; the user,
# 2026-12-23: "The blue should be deeper, and the pink more purple, the red more maroon"): deep on panels (base2),
# trim and special, the light metal on accents and glow, the sand or steel body (base) kept; Karst has no orange.
PALETTES = {
    "neutral":   [(0.74, 0.62, 0.45), (0.6, 0.5, 0.37), (0.56, 0.36, 0.22), (0.82, 0.64, 0.32), (0.17, 0.17, 0.18),
                  (1.0, 0.62, 0.22), (1.0, 0.8, 0.45), (0.78, 0.63, 0.43), (0.24, 0.32, 0.38)],
    "vael":      [(0.88, 0.9, 0.9), (0.06, 0.15, 0.6), (0.32, 0.48, 0.98), (0.12, 0.24, 0.7), (0.08, 0.1, 0.22),
                  (0.5, 0.66, 1.0), (0.75, 0.85, 1.0), (0.72, 0.76, 0.74), (0.32, 0.48, 0.98)],
    "ossuren":   [(0.88, 0.84, 0.72), (0.62, 0.43, 0.1), (0.95, 0.75, 0.36), (0.55, 0.38, 0.1), (0.24, 0.2, 0.17),
                  (1.0, 0.84, 0.42), (1.0, 0.78, 0.42), (0.8, 0.64, 0.42), (0.62, 0.43, 0.1)],
    "aurelline": [(0.93, 0.88, 0.76), (0.66, 0.14, 0.16), (0.78, 0.18, 0.2), (0.98, 0.76, 0.3), (0.28, 0.12, 0.1),
                  (1.0, 0.82, 0.4), (1.0, 0.85, 0.55), (0.8, 0.72, 0.56), (0.35, 0.5, 0.75)],
    "karst":     [(0.16, 0.16, 0.17), (0.36, 0.03, 0.07), (0.78, 0.3, 0.33), (0.5, 0.1, 0.14), (0.07, 0.07, 0.08),
                  (0.95, 0.28, 0.34), (1.0, 0.55, 0.55), (0.24, 0.22, 0.21), (0.45, 0.06, 0.1)],
    "verdane":   [(0.9, 0.86, 0.72), (0.72, 0.4, 0.26), (0.24, 0.48, 0.24), (0.55, 0.42, 0.26), (0.2, 0.24, 0.18),
                  (0.6, 1.0, 0.5), (0.95, 0.95, 0.6), (0.5, 0.42, 0.28), (0.4, 0.68, 0.5)],
    "sable":     [(0.14, 0.12, 0.18), (0.3, 0.24, 0.4), (0.45, 0.3, 0.65), (0.66, 0.68, 0.74), (0.06, 0.05, 0.08),
                  (0.62, 0.42, 1.0), (0.7, 0.55, 1.0), (0.3, 0.28, 0.32), (0.22, 0.18, 0.3)],
    "rhime":     [(0.9, 0.94, 0.98), (0.5, 0.56, 0.62), (0.45, 0.68, 0.9), (0.7, 0.76, 0.82), (0.2, 0.24, 0.3),
                  (0.75, 0.9, 1.0), (0.8, 0.92, 1.0), (0.86, 0.9, 0.95), (0.6, 0.82, 0.96)],
    "solenne":   [(0.96, 0.94, 0.88), (0.95, 0.72, 0.3), (1.0, 0.55, 0.15), (0.98, 0.8, 0.36), (0.32, 0.26, 0.2),
                  (1.0, 0.95, 0.75), (1.0, 0.9, 0.6), (0.9, 0.8, 0.55), (0.62, 0.7, 0.8)],
    "rusk":      [(0.55, 0.24, 0.16), (0.78, 0.65, 0.22), (0.25, 0.4, 0.45), (0.45, 0.42, 0.38), (0.1, 0.09, 0.08),
                  (1.0, 0.5, 0.12), (1.0, 0.7, 0.3), (0.5, 0.4, 0.3), (0.62, 0.38, 0.2)],
    "lirr":      [(0.88, 0.92, 0.95), (0.12, 0.12, 0.14), (0.72, 0.8, 0.9), (0.8, 0.48, 0.28), (0.08, 0.08, 0.1),
                  (0.85, 0.7, 1.0), (0.85, 0.95, 1.0), (0.3, 0.28, 0.3), (0.78, 0.9, 1.0)],
    "nacre":     [(0.95, 0.9, 0.88), (0.34, 0.1, 0.55), (0.88, 0.7, 1.0), (0.45, 0.18, 0.65), (0.18, 0.1, 0.24),
                  (0.86, 0.66, 1.0), (0.95, 0.88, 1.0), (0.86, 0.74, 0.62), (0.6, 0.3, 0.85)],
    "astrel":    [(0.86, 0.78, 0.6), (0.14, 0.2, 0.42), (0.22, 0.3, 0.6), (0.72, 0.5, 0.24), (0.12, 0.12, 0.16),
                  (0.45, 0.4, 1.0), (1.0, 0.85, 0.55), (0.72, 0.64, 0.5), (0.3, 0.4, 0.7)],
    "corith":    [(0.95, 0.94, 0.9), (0.1, 0.1, 0.11), (0.85, 0.82, 0.76), (0.95, 0.76, 0.3), (0.12, 0.11, 0.1),
                  (1.0, 0.88, 0.55), (1.0, 0.86, 0.55), (0.82, 0.78, 0.7), (0.35, 0.3, 0.25)],
}
HOUSES = [h for h in PALETTES if h != "neutral"]


def role_index(role):
    return ROLES.index(role)


def paint_palettes():
    """Paints <house>.png and <house>_emit.png for every palette. Plates get soft noise, a panel-line grid and a
    light-to-dark fall; windows are lit dots on dark; glow is a bright soft gradient."""
    os.makedirs(PAL_DIR, exist_ok=True)
    yy, xx = np.mgrid[0:SW, 0:SW].astype(np.float32)
    v = 1.0 - yy / (SW - 1)  # 1 at the swatch top
    rng = np.random.default_rng(7)
    grain = rng.random((TEX, TEX)).astype(np.float32)
    # a smooth noise field from blurred grain
    k = np.ones(5, np.float32) / 5
    smooth = grain.copy()
    for _ in range(3):
        smooth = np.apply_along_axis(lambda r: np.convolve(r, k, mode="same"), 0, smooth)
        smooth = np.apply_along_axis(lambda r: np.convolve(r, k, mode="same"), 1, smooth)
    smooth = (smooth - smooth.mean()) / (smooth.std() + 1e-6)
    paths = {}
    for house, cols in PALETTES.items():
        img = np.zeros((TEX, TEX, 3), np.float32)
        emit = np.zeros((TEX, TEX, 3), np.float32)
        for idx in range(GRID * GRID):
            sx, sy = idx % GRID, idx // GRID
            r0, c0 = sy * SW, sx * SW
            n = smooth[r0:r0 + SW, c0:c0 + SW]
            g = grain[r0:r0 + SW, c0:c0 + SW]
            if idx >= len(ROLES):
                img[r0:r0 + SW, c0:c0 + SW] = 0.5
                continue
            role = ROLES[idx]
            col = np.array(cols[idx], np.float32)
            if role == "window":
                lit = ((xx % 8 < 3) & (yy % 10 < 5)) & (g > 0.25)
                sw = np.where(lit[..., None], col, np.array(PALETTES[house][4]) * 0.8)
                img[r0:r0 + SW, c0:c0 + SW] = sw
                emit[r0:r0 + SW, c0:c0 + SW] = np.where(lit[..., None], col, 0.0)
                continue
            if role == "glow":
                light = 0.85 + 0.15 * v[..., None]
                img[r0:r0 + SW, c0:c0 + SW] = np.clip(col * light, 0, 1)
                emit[r0:r0 + SW, c0:c0 + SW] = np.clip(col * light, 0, 1)
                continue
            light = 0.8 + 0.3 * v + 0.07 * n + 0.04 * (g - 0.5)
            if role in ("base", "base2", "accent", "dark", "trim"):
                lines = ((xx % 16 < 1) | (yy % 21 < 1)).astype(np.float32)
                light = light * (1.0 - 0.22 * lines)
            if role == "ground":
                light = 0.85 + 0.1 * n + 0.08 * (g - 0.5)
            img[r0:r0 + SW, c0:c0 + SW] = np.clip(col[None, None, :] * light[..., None], 0, 1)
        paths[house] = (save_png(img, os.path.join(PAL_DIR, house + ".png")),
                        save_png(emit, os.path.join(PAL_DIR, house + "_emit.png")))
    return paths


def save_png(arr, path):
    name = os.path.basename(path)
    im = bpy.data.images.get(name) or bpy.data.images.new(name, TEX, TEX, alpha=False)
    rgba = np.ones((TEX, TEX, 4), np.float32)
    rgba[..., :3] = arr[::-1]  # Blender's pixel rows run bottom to top
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    return path


# ---- geometry ----
_parts = []  # (object, role) of the model being built


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _parts.clear()


def add(ob, role):
    _parts.append((ob, role))
    return ob


def from_bm(name, bm, role):
    me = bpy.data.meshes.new(name)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return add(ob, role)


def box(role, loc, size, rot_z=0.0, taper=1.0, name="box"):
    """A box size (x, y, z) standing on loc (its bottom centre); taper < 1 narrows the top."""
    bm = bmesh.new()
    sx, sy, sz = size[0] / 2, size[1] / 2, size[2]
    vs = []
    for z, t in ((0.0, 1.0), (sz, taper)):
        for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            vs.append(bm.verts.new((x * sx * t, y * sy * t, z)))
    for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
        bm.faces.new([vs[i] for i in f])
    m = Matrix.Translation(loc) @ Matrix.Rotation(rot_z, 4, "Z")
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return from_bm(name, bm, role)


def lathe(role, prof, loc=(0, 0, 0), seg=16, rot=None, name="lathe", phase=0.0):
    """A closed turned shape from (radius, height) points, bottom to top; ends with radius > 0 are capped."""
    bm = bmesh.new()
    rings = []
    for r, z in prof:
        if r <= 1e-6:
            rings.append([bm.verts.new((0, 0, z))])
        else:
            rings.append([bm.verts.new((r * math.cos(2 * math.pi * i / seg + phase),
                                        r * math.sin(2 * math.pi * i / seg + phase), z)) for i in range(seg)])
    for k in range(len(rings) - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(seg):
            j = (i + 1) % seg
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                bm.faces.new((a[0], b[j], b[i]))
            elif len(b) == 1:
                bm.faces.new((a[i], a[j], b[0]))
            else:
                bm.faces.new((a[i], a[j], b[j], b[i]))
    if len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if len(rings[-1]) > 1:
        bm.faces.new(rings[-1])
    m = Matrix.Translation(loc) @ (rot if rot is not None else Matrix.Identity(4))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return from_bm(name, bm, role)


def cyl(role, loc, r, h, seg=12, rot=None, top_r=None, name="cyl"):
    return lathe(role, [(r, 0.0), (r if top_r is None else top_r, h)], loc, seg, rot, name)


def cone(role, loc, r, h, seg=12, rot=None, name="cone"):
    return lathe(role, [(r, 0.0), (0.0, h)], loc, seg, rot, name)


def sphere(role, loc, r, seg=12, rings=6, squash=1.0, name="sphere"):
    prof = [(r * math.sin(math.pi * k / rings), -r * squash * math.cos(math.pi * k / rings)) for k in range(rings + 1)]
    return lathe(role, prof, loc, seg, None, name)


def dome(role, loc, r, seg=16, rings=5, h=None, name="dome"):
    h = r if h is None else h
    prof = [(r, 0.0)] + [(r * math.cos(0.5 * math.pi * k / rings), h * math.sin(0.5 * math.pi * k / rings))
                         for k in range(1, rings + 1)]
    return lathe(role, prof, loc, seg, None, name)


def ring(role, loc, R, r, seg=32, cs=8, rot=None, name="ring", sq=1.0):
    """A closed loop tube (no caps), R round, cross-section radius r (cs sides); sq squashes the section's height."""
    bm = bmesh.new()
    rows = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        c, s = math.cos(a), math.sin(a)
        row = []
        for j in range(cs):
            b = 2 * math.pi * j / cs + math.pi / cs
            rr = R + r * math.cos(b)
            row.append(bm.verts.new((rr * c, rr * s, r * sq * math.sin(b))))
        rows.append(row)
    for i in range(seg):
        a, b = rows[i], rows[(i + 1) % seg]
        for j in range(cs):
            k = (j + 1) % cs
            bm.faces.new((a[j], b[j], b[k], a[k]))
    m = Matrix.Translation(loc) @ (rot if rot is not None else Matrix.Identity(4))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return from_bm(name, bm, role)


def beam(role, a, b, w, name="beam"):
    """A square rod w thick from point a to point b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    rot = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    return cyl(role, a, w * 0.7071, d.length, seg=4, rot=rot, name=name)


def tiers(roles, loc, sizes, seg=8, phase=None, name="tier"):
    """Stacked prisms (radius, height) bottom to top, each with its own role; returns the top height."""
    z = loc[2]
    phase = math.pi / seg if phase is None else phase
    for (r, h), role in zip(sizes, roles):
        lathe(role, [(r, 0.0), (r, h)], (loc[0], loc[1], z), seg, None, name, phase)
        z += h
    return z


def ground(role, r, h=0.35, seed=1, seg=28, name="ground"):
    """The city's base: a low slab with an uneven rim, top at z = 0."""
    rnd = random.Random(seed)
    bm = bmesh.new()
    top, bot = [], []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        rr = r * (0.9 + 0.12 * rnd.random() + 0.05 * math.sin(3 * a + seed))
        top.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), 0.0)))
        bot.append(bm.verts.new((rr * 0.93 * math.cos(a), rr * 0.93 * math.sin(a), -h)))
    for i in range(seg):
        j = (i + 1) % seg
        bm.faces.new((bot[i], bot[j], top[j], top[i]))
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    return from_bm(name, bm, role)


def rx(a):
    return Matrix.Rotation(a, 4, "X")


def ry(a):
    return Matrix.Rotation(a, 4, "Y")


def rz(a):
    return Matrix.Rotation(a, 4, "Z")


# ---- the station (concept 06: a stepped fortress hub with a spoked ring) ----

def station():
    # hub: stepped octagonal tiers above and below a wide waist
    tiers(["base", "dark", "base", "base2", "base", "trim"], (0, 0, -1.0),
          [(9.0, 2.0), (8.2, 0.6), (7.6, 2.4), (6.0, 2.0), (4.4, 2.2), (2.2, 1.2)], seg=8)
    tiers(["base2", "base", "dark", "base"], (0, 0, -1.0), [(8.6, -2.0), (7.0, -2.2), (5.6, -0.6), (4.6, -2.4)], seg=8)
    cone("dark", (0, 0, -8.2), 3.4, -3.0, seg=8)
    # window bands round the hub
    for z, r in ((0.0, 9.02), (2.0, 7.62), (4.6, 6.02)):
        lathe("window", [(r, z + 0.35), (r, z + 0.95)], seg=8, phase=math.pi / 8)
    # spires on top
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        cone("trim", (3.2 * math.cos(a), 3.2 * math.sin(a), 7.4), 0.35, 4.5, seg=6)
    cone("trim", (0, 0, 8.4), 0.5, 7.0, seg=6)
    # the ring, off to the side as in the concept? Kept centred so the station reads from every side.
    R = 20.0
    ring("base", (0, 0, 0.6), R, 1.7, seg=40, cs=8, sq=0.8)
    ring("window", (0, 0, 0.6), R + 1.62, 0.35, seg=40, cs=4)
    for k in range(8):
        a = 2 * math.pi * k / 8
        c, s = math.cos(a), math.sin(a)
        # armoured ring sections
        box("base2", (R * c, R * s, -0.9), (4.2, 4.6, 3.0), rot_z=a)
        box("dark", ((R + 2.35) * c, (R + 2.35) * s, -0.3), (0.3, 2.8, 1.8), rot_z=a)
        if k % 2 == 0:  # spokes
            beam("base2", (8.6 * c, 8.6 * s, 0.6), ((R - 1.6) * c, (R - 1.6) * s, 0.6), 1.6)
            beam("dark", (8.6 * c, 8.6 * s, -0.4), ((R - 1.6) * c, (R - 1.6) * s, -0.4), 0.7)
        else:  # docking bays: open cradles out on the ring
            x, y = (R + 3.6) * c, (R + 3.6) * s
            box("dark", (x, y, -0.6), (5.0, 3.2, 2.4), rot_z=a)
            box("glow", ((R + 6.15) * c, (R + 6.15) * s, -0.1), (0.15, 2.2, 1.4), rot_z=a)
            for side in (-1, 1):
                px, py = x - s * side * 1.9, y + c * side * 1.9
                box("trim", (px, py, -0.9), (5.6, 0.5, 3.0), rot_z=a)
    # radiator fins under the hub
    for k in range(4):
        a = k * math.pi / 2
        box("dark", (11.5 * math.cos(a), 11.5 * math.sin(a), -2.6), (6.0, 0.25, 2.2), rot_z=a)
    # antenna mast under
    cyl("trim", (0, 0, -11.2), 0.25, -6.0, seg=6)
    sphere("glow", (0, 0, -17.4), 0.6, seg=8, rings=4)


# ---- satellites (concept 07) ----

def sat_body(core_r=1.0, h=2.2):
    tiers(["base", "dark", "base", "base2"], (0, 0, -h / 2), [(core_r, h * 0.35), (core_r * 0.92, h * 0.1),
                                                             (core_r, h * 0.35), (core_r * 0.7, h * 0.2)], seg=8)
    cone("base2", (0, 0, -h / 2), core_r * 0.8, -0.6, seg=8)
    lathe("window", [(core_r + 0.01, -0.1), (core_r + 0.01, 0.15)], seg=8, phase=math.pi / 8)


def panels(span=3.4, w=1.4, z=0.0, axis_rot=0.0):
    for side in (-1, 1):
        a = axis_rot
        c, s = math.cos(a), math.sin(a)
        beam("trim", (side * 1.0 * c, side * 1.0 * s, z), (side * 1.6 * c, side * 1.6 * s, z), 0.18)
        for k in range(2):
            d = 1.7 + k * (span / 2 + 0.1)
            box("special", (side * (d + span / 4) * c, side * (d + span / 4) * s, z - 0.04),
                (span / 2, w, 0.08), rot_z=a)
            box("trim", (side * (d + span / 4) * c, side * (d + span / 4) * s, z - 0.07), (span / 2 + 0.06, 0.08, 0.14),
                rot_z=a)


def dish(role, loc, r, depth, rot):
    """A shallow dish with thickness (closed lathe), opening along +Z of rot."""
    prof = [(0.12 * r, 0.0), (r, depth), (r * 1.02, depth + 0.06), (0.15 * r, 0.12)]
    return lathe(role, prof, loc, 16, rot)


def sat_comms():
    sat_body()
    panels(span=3.6, axis_rot=0.0)
    dish("base", (0.0, -1.05, 0.1), 1.3, 0.45, rx(math.pi / 2) @ rx(0.15))
    cone("trim", (0.0, -1.35, 0.15), 0.05, 0.9, seg=4, rot=rx(math.pi / 2))
    dish("base2", (0.0, 1.0, 0.6), 0.8, 0.3, rx(-math.pi / 2) @ rx(-0.4))
    for k in range(3):  # masts
        a = 2 * math.pi * k / 3 + 0.4
        cyl("trim", (0.5 * math.cos(a), 0.5 * math.sin(a), 1.0), 0.05, 2.2 + 0.6 * k, seg=4)
    cyl("dark", (0, 0, -1.7), 0.08, -1.6, seg=4)


def sat_beacon():
    sat_body(core_r=1.1, h=2.6)
    sphere("glow", (0, -1.0, 0.0), 0.75, seg=14, rings=7)
    lathe("trim", [(0.82, -0.12), (0.95, -0.12), (0.95, 0.12), (0.82, 0.12)], (0, -0.95, 0), 14, rx(math.pi / 2))
    rnd = random.Random(3)
    for k in range(10):  # spikes
        a = 2 * math.pi * k / 10
        e = rnd.uniform(-0.9, 0.9)
        d = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
        rot = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        cone("trim", d * 1.0, 0.1, 1.2 + 0.5 * rnd.random(), seg=4, rot=rot)
    panels(span=2.8, w=1.1, axis_rot=math.pi / 2)
    cone("base2", (0, 0, 1.3), 0.3, 1.6, seg=6)


def sat_survey():
    sat_body(core_r=0.95, h=2.0)
    panels(span=3.0, w=1.2, axis_rot=0.0)
    # lens barrels pointing down (toward the planet)
    for x, r in ((0.0, 0.45), (0.55, 0.22), (-0.55, 0.22)):
        cyl("dark", (x, -0.3, -1.4), r, -0.9, seg=10)
        cyl("special", (x, -0.3, -2.3), r * 0.8, -0.05, seg=10)
    # sensor booms
    for a, l in ((0.6, 3.0), (2.6, 2.4), (4.4, 2.0)):
        d = Vector((math.cos(a), math.sin(a), 0.35)).normalized()
        beam("trim", d * 0.9, d * (0.9 + l), 0.12)
        sphere("glow", d * (0.95 + l), 0.16, seg=6, rings=3)
    box("base2", (0, 0.9, -0.5), (0.9, 0.8, 0.9))


# ---- city miniatures, one per house (each concept's city: art/concept/houses/<n>_<house>.png) ----

def city_vael():
    ground("ground", 2.6, seed=1)
    for (x, y, r) in ((-0.6, 0.3, 0.95), (0.9, -0.4, 0.6), (0.6, 1.2, 0.45)):
        lathe("base", [(r * 1.15, 0.0), (r * 1.15, 0.18)], (x, y, 0), 16)
        dome("special", (x, y, 0.18), r, seg=16, rings=5)
        lathe("trim", [(r * 1.02, 0.18), (r * 1.02, 0.24)], (x, y, 0), 16)
    # still pools on terraces
    for (x, y, z, r) in ((-1.3, -1.0, 0.0, 0.55), (0.0, -1.5, 0.25, 0.45), (1.5, 0.6, 0.12, 0.4)):
        lathe("base2", [(r + 0.12, 0.0), (r + 0.12, z + 0.1)], (x, y, 0), 12)
        lathe("accent", [(r, z + 0.1), (r, z + 0.12)], (x, y, 0), 12)
    # aqueduct: piers and a channel
    for k in range(5):
        box("base", (-2.0 + k * 0.6, 1.6 - k * 0.1, 0), (0.12, 0.2, 0.7 - 0.05 * k))
    beam("base2", (-2.1, 1.65, 0.72), (0.4, 1.2, 0.5), 0.22)
    cyl("base", (-0.6, 0.3, 1.1), 0.05, 0.6, seg=6)


def city_ossuren():
    ground("ground", 2.6, seed=2)
    # the crawler: a hide dome on legs, ribs over it
    dome("base2", (0, 0, 0.7), 1.2, seg=16, rings=5, h=0.9)
    lathe("dark", [(1.25, 0.55), (1.25, 0.72)], (0, 0, 0), 16)
    for k in range(5):
        a = -0.6 + 0.3 * k
        rot = rz(math.pi / 2) @ rx(math.pi / 2)
        ring("base", (0, -0.9 + 0.45 * k, 0.7), 1.25 - 0.18 * abs(k - 2), 0.07, seg=20, cs=6, rot=rot, sq=1.0)
    for k in range(6):  # legs
        a = 2 * math.pi * k / 6 + 0.3
        c, s = math.cos(a), math.sin(a)
        beam("base", (1.0 * c, 1.0 * s, 0.65), (1.7 * c, 1.7 * s, 0.4), 0.12)
        beam("base", (1.7 * c, 1.7 * s, 0.4), (1.9 * c, 1.9 * s, 0.0), 0.1)
    box("accent", (0, -1.15, 0.75), (0.6, 0.15, 0.3))
    box("window", (0, -1.22, 0.8), (0.45, 0.04, 0.15))
    # tents round it
    for (x, y) in ((-1.9, 0.9), (1.8, 1.1), (-1.2, -1.9)):
        cone("accent", (x, y, 0), 0.35, 0.5, seg=6)
        cyl("base", (x, y, 0.45), 0.03, 0.25, seg=4)


def city_aurelline():
    ground("ground", 2.6, seed=3)
    tiers(["base", "base"], (0, 0, 0), [(2.0, 0.2), (1.7, 0.15)], seg=8)
    z = 0.35
    lathe("base", [(0.85, z), (0.85, z + 0.6)], seg=16)
    lathe("window", [(0.86, z + 0.25), (0.86, z + 0.4)], seg=16)
    dome("trim", (0, 0, z + 0.6), 0.85, seg=16, rings=6, h=1.0)
    cone("trim", (0, 0, z + 1.55), 0.12, 0.6, seg=6)
    for k in range(16):  # colonnade
        a = 2 * math.pi * k / 16
        cyl("base", (1.45 * math.cos(a), 1.45 * math.sin(a), z), 0.06, 0.55, seg=6)
    ring("base2", (0, 0, z + 0.6), 1.45, 0.1, seg=32, cs=4, sq=0.6)
    for k in range(4):  # gilded spires and small domes
        a = math.pi / 4 + k * math.pi / 2
        x, y = 1.85 * math.cos(a), 1.85 * math.sin(a)
        cyl("base", (x, y, 0.2), 0.18, 0.9, seg=8)
        cone("trim", (x, y, 1.1), 0.18, 0.8, seg=8)
        b = a + math.pi / 4
        dome("accent", (1.1 * math.cos(b), 1.1 * math.sin(b), z), 0.3, seg=12, rings=4)


def city_karst():
    ground("ground", 2.6, seed=4)
    rnd = random.Random(4)
    for k in range(9):  # slag-black blocks
        a = 2 * math.pi * k / 9
        d = 1.1 + 0.8 * rnd.random()
        box("base", (d * math.cos(a), d * math.sin(a), 0), (0.6 + 0.4 * rnd.random(), 0.5 + 0.3 * rnd.random(),
                                                             0.3 + 0.5 * rnd.random()), rot_z=a)
    for (x, y, r, h) in ((0.0, 0.0, 0.55, 1.6), (0.8, 0.5, 0.35, 1.1), (-0.7, 0.6, 0.4, 1.3)):  # smelters
        cyl("base2", (x, y, 0), r, h, seg=10, top_r=r * 0.8)
        lathe("glow", [(r * 0.92, h * 0.35), (r * 0.92, h * 0.45)], (x, y, 0), 10)
        lathe("accent", [(r * 0.85, h), (r * 0.85, h + 0.08)], (x, y, 0), 10)
    for (x, y, h) in ((-0.2, -0.8, 2.3), (0.3, -0.7, 2.0), (1.4, -0.4, 1.6)):  # chimneys
        cyl("dark", (x, y, 0), 0.13, h, seg=8)
        lathe("accent", [(0.15, h - 0.25), (0.15, h - 0.15)], (x, y, 0), 8)
        cyl("glow", (x, y, h), 0.09, 0.03, seg=8)
    box("dark", (-1.3, -0.9, 0), (0.7, 0.4, 0.2))
    box("glow", (-1.3, -1.11, 0.05), (0.5, 0.02, 0.08))


def city_verdane():
    ground("ground", 2.6, seed=5)
    z = 0.0
    for k, (w, h) in enumerate(((3.0, 0.3), (2.4, 0.3), (1.8, 0.3), (1.2, 0.3), (0.7, 0.25))):  # ziggurat
        box("base" if k % 2 == 0 else "base2", (0, 0, z), (w, w, h))
        box("accent", (0, 0, z + h), (w - 0.08, w - 0.08, 0.04))
        z += h
    dome("special", (0, 0, z), 0.32, seg=12, rings=4)
    for (x, y, r) in ((-1.9, 0.6, 0.45), (1.8, -0.9, 0.4), (0.9, 1.9, 0.35)):  # greenhouse domes
        lathe("base2", [(r + 0.06, 0), (r + 0.06, 0.1)], (x, y, 0), 12)
        dome("special", (x, y, 0.1), r, seg=12, rings=4)
    for k in range(4):  # stairs up the front
        box("base", (0, -1.55 + 0.3 * k, 0), (0.4, 0.3, 0.3 * (k + 1) * 0.9))


def city_sable():
    ground("ground", 2.6, seed=6)
    for (x, y, w, h) in ((0.0, 0.2, 0.55, 3.2), (-0.8, -0.4, 0.4, 2.2), (0.8, -0.3, 0.35, 1.9), (0.3, 1.0, 0.3, 1.6),
                         (-0.6, 0.9, 0.28, 1.4)):  # obelisks
        box("base", (x, y, 0), (w, w, h), rot_z=0.3, taper=0.55)
        box("accent", (x, y, h * 0.7), (w * 0.68, w * 0.68, 0.05), rot_z=0.3)
    rnd = random.Random(6)
    for k in range(10):  # antenna forest
        a = rnd.uniform(0, 2 * math.pi)
        d = rnd.uniform(1.4, 2.2)
        h = rnd.uniform(0.7, 1.5)
        cyl("trim", (d * math.cos(a), d * math.sin(a), 0), 0.025, h, seg=4)
        sphere("glow", (d * math.cos(a), d * math.sin(a), h), 0.05, seg=6, rings=3)
    box("dark", (0, 0.2, 0), (1.6, 1.6, 0.25), rot_z=0.3)


def city_rhime():
    ground("ground", 2.6, seed=7)
    for (x, y, r) in ((0.0, 0.0, 0.8), (-1.2, 0.8, 0.5), (1.1, 0.9, 0.45)):  # low domes
        dome("base", (x, y, 0), r, seg=14, rings=4, h=r * 0.6)
        lathe("window", [(r * 0.97, 0.06), (r * 0.97, 0.12)], (x, y, 0), 14)
    for (x, y, a) in ((-1.0, -1.2, 0.2), (1.2, -1.0, -0.4)):  # half-buried bunkers
        box("base2", (x, y, 0), (0.9, 0.6, 0.3), rot_z=a, taper=0.75)
        box("window", (x, y, 0.12), (0.92, 0.62, 0.06), rot_z=a)
    rnd = random.Random(7)
    for k in range(7):  # ice spires
        a = rnd.uniform(0, 2 * math.pi)
        d = rnd.uniform(1.4, 2.2)
        cone("special", (d * math.cos(a), d * math.sin(a), 0), rnd.uniform(0.12, 0.25), rnd.uniform(0.7, 1.6), seg=6)
    cyl("trim", (0, 0, 0.45), 0.05, 1.2, seg=6)
    sphere("glow", (0, 0, 1.68), 0.08, seg=6, rings=3)


def city_solenne():
    ground("ground", 2.6, seed=8)
    cone("base", (0, 0.2, 0), 1.0, 1.4, seg=4)
    cone("trim", (0, 0.2, 1.1), 0.22, 0.3, seg=4)
    for (x, y, r) in ((-1.1, -0.6, 0.45), (1.0, -0.7, 0.4)):
        cone("base", (x, y, 0), r, r * 1.3, seg=4)
        cone("trim", (x, y, r * 1.0), r * 0.23, r * 0.3, seg=4)
    for (x, y, h) in ((-0.9, 1.1, 1.9), (1.1, 0.9, 1.6), (0.1, -1.4, 1.3)):  # solar towers
        cyl("base", (x, y, 0), 0.12, h, seg=8, top_r=0.07)
        lathe("trim", [(0.17, h), (0.17, h + 0.08)], (x, y, 0), 8)
        sphere("glow", (x, y, h + 0.2), 0.12, seg=8, rings=4)
    for k in range(16):  # mirror field
        a = 2 * math.pi * k / 16
        d = 2.05 + 0.25 * (k % 2)
        box("special", (d * math.cos(a), d * math.sin(a), 0.15), (0.3, 0.05, 0.22), rot_z=a + math.pi / 2)
        cyl("dark", (d * math.cos(a), d * math.sin(a), 0), 0.02, 0.15, seg=4)


def city_rusk():
    ground("ground", 2.6, seed=9)
    rnd = random.Random(9)
    roles = ["base", "base2", "accent", "base", "trim"]
    for k in range(16):  # stacked containers
        x = rnd.uniform(-1.7, 1.7)
        y = rnd.uniform(-1.6, 1.0)
        if x * x + y * y > 3.6:
            continue
        stack = rnd.randint(1, 3)
        a = rnd.choice((0.0, math.pi / 2)) + rnd.uniform(-0.1, 0.1)
        for s in range(stack):
            box(roles[(k + s) % len(roles)], (x, y, 0.25 * s), (0.55, 0.25, 0.25), rot_z=a)
    # a gutted hulk on its side
    lathe("dark", [(0.5, 0.0), (0.6, 0.4), (0.6, 1.8), (0.3, 2.4)], (-0.4, 1.6, 0.45), 8, ry(math.pi / 2) @ rz(0.2))
    for k in range(4):
        ring("base", (0.1 + 0.4 * k, 1.6, 0.45), 0.62, 0.05, seg=10, cs=4, rot=ry(math.pi / 2))
    box("window", (0.4, 1.0, 0.55), (0.8, 0.05, 0.08))
    # crane
    beam("trim", (1.6, -0.6, 0), (1.6, -0.6, 1.5), 0.08)
    beam("trim", (1.6, -0.6, 1.5), (0.6, -0.5, 1.4), 0.06)
    sphere("glow", (1.6, -0.6, 1.55), 0.06, seg=6, rings=3)


def hex_crystal(role, loc, r, h, tilt=(0, 0)):
    rot = rx(tilt[0]) @ ry(tilt[1])
    return lathe(role, [(r, 0.0), (r, h), (0.0, h + r * 1.6)], loc, 6, rot)


def city_lirr():
    ground("ground", 2.6, seed=10)
    lathe("base2", [(1.6, 0), (1.5, 0.25)], seg=6)
    hex_crystal("special", (0, 0, 0.25), 0.35, 2.4)
    rnd = random.Random(10)
    for k in range(8):
        a = 2 * math.pi * k / 8
        d = 0.6 + 0.4 * rnd.random()
        hex_crystal("base" if k % 2 else "special", (d * math.cos(a), d * math.sin(a), 0.25), 0.15 + 0.1 * rnd.random(),
                    0.8 + 1.0 * rnd.random(), (0.25 * math.sin(a), -0.25 * math.cos(a)))
    for k in range(3):  # prism halls with copper ribs
        a = 2 * math.pi * k / 3 + 0.5
        x, y = 1.9 * math.cos(a), 1.9 * math.sin(a)
        lathe("special", [(0.4, 0), (0.4, 0.3), (0.0, 0.75)], (x, y, 0), 3, rz(a))
        lathe("trim", [(0.44, 0), (0.44, 0.06)], (x, y, 0), 3, rz(a))
    for k in range(6):
        a = 2 * math.pi * k / 6
        beam("trim", (1.55 * math.cos(a), 1.55 * math.sin(a), 0.25), (0.5 * math.cos(a), 0.5 * math.sin(a), 1.2), 0.05)


def city_nacre():
    ground("ground", 2.6, seed=11)
    # a spiral shell dome
    prof = [(1.0 * (1 - k / 10) ** 0.8, 1.3 * (k / 10) ** 0.9) for k in range(10)] + [(0.0, 1.35)]
    lathe("base", prof, (0, 0, 0), 16)
    for k in range(5):
        z = 0.15 + 0.22 * k
        r = 1.0 * (1 - z / 1.3) ** 0.8
        ring("base2", (0, 0, z), r + 0.02, 0.05, seg=24, cs=4)
    rnd = random.Random(11)
    for k in range(5):  # coral towers, branching
        a = 2 * math.pi * k / 5 + 0.3
        x, y = 1.75 * math.cos(a), 1.75 * math.sin(a)
        h = rnd.uniform(1.0, 1.7)
        cyl("accent", (x, y, 0), 0.14, h, seg=8, top_r=0.08)
        for b in range(2):
            ba = a + (b - 0.5) * 1.6
            d = Vector((math.cos(ba) * 0.6, math.sin(ba) * 0.6, 0.8)).normalized()
            beam("accent", (x, y, h * (0.45 + 0.2 * b)), Vector((x, y, h * (0.45 + 0.2 * b))) + d * 0.5, 0.08)
        sphere("glow", (x, y, h), 0.08, seg=6, rings=3)
    for k in range(3):  # grown arches
        a = 2 * math.pi * k / 3 + 1.2
        ring("special", (1.15 * math.cos(a), 1.15 * math.sin(a), 0.0), 0.35, 0.07, seg=14, cs=5,
             rot=rz(a) @ rx(math.pi / 2))
    box("window", (0, -0.86, 0.25), (0.4, 0.15, 0.25))


def city_astrel():
    ground("ground", 2.6, seed=12)
    tiers(["base", "base2"], (0, 0, 0), [(1.6, 0.25), (1.3, 0.2)], seg=12)
    for (x, y, r) in ((0.0, 0.2, 0.7), (-1.6, -0.8, 0.4), (1.5, -0.9, 0.38)):  # observatories
        z = 0.45 if (x, y) == (0.0, 0.2) else 0.0
        lathe("base", [(r, z), (r, z + 0.35)], (x, y, 0), 16)
        dome("base2", (x, y, z + 0.35), r, seg=16, rings=5)
        box("dark", (x, y - r * 0.25, z + 0.4), (r * 0.25, r * 1.6, r * 0.95))  # the slit
    # orrery: rings and planets on a post
    cyl("trim", (1.2, 1.3, 0), 0.05, 1.1, seg=6)
    sphere("glow", (1.2, 1.3, 1.25), 0.15, seg=10, rings=5)
    for k, R in enumerate((0.4, 0.62)):
        ring("trim", (1.2, 1.3, 1.25), R, 0.025, seg=24, cs=4, rot=rx(0.4 + 0.5 * k))
        sphere("accent", (1.2 + R, 1.3, 1.25), 0.06, seg=6, rings=3)
    for (x, y, h) in ((-1.1, 1.2, 2.2), (-1.9, 0.3, 1.5)):  # bronze towers
        cyl("trim", (x, y, 0), 0.18, h, seg=8, top_r=0.12)
        lathe("window", [(0.165, h * 0.6), (0.165, h * 0.7)], (x, y, 0), 8)
        cone("base2", (x, y, h), 0.2, 0.4, seg=8)


def city_corith():
    ground("ground", 2.6, seed=13)
    z = 0.0
    for k, (w, h) in enumerate(((2.6, 0.3), (2.0, 0.3), (1.5, 0.35), (1.0, 0.35))):  # white ziggurat palace
        box("base", (0, 0.3, z), (w, w, h))
        box("base2" if k % 2 == 0 else "trim", (0, 0.3, z + h), (w + 0.02, w + 0.02, 0.05))
        z += h + 0.05
    box("base", (0, 0.3, z), (0.6, 0.6, 0.5), taper=0.7)
    cone("trim", (0, 0.3, z + 0.5), 0.15, 0.6, seg=4)
    box("window", (0, 0.3 - 0.51, 0.35), (0.6, 0.02, 0.15))
    # processional avenue with pillars, out to the south
    box("base2", (0, -1.8, 0), (0.6, 1.8, 0.04))
    for k in range(4):
        for side in (-1, 1):
            cyl("base", (side * 0.4, -1.1 - 0.42 * k, 0), 0.06, 0.55, seg=6)
            cone("trim", (side * 0.4, -1.1 - 0.42 * k, 0.55), 0.07, 0.12, seg=6)
    for (x, y) in ((-1.7, 0.9), (1.7, 0.9)):  # side ziggurats
        box("base", (x, y, 0), (0.8, 0.8, 0.3))
        box("base", (x, y, 0.3), (0.55, 0.55, 0.3))
        box("trim", (x, y, 0.6), (0.3, 0.3, 0.12))


# station() is v1, retired (art/stations/retired_v1/): the capital station is built by tools/build_capital_station.py.
# Build v1 again only by name (--only station_v1); it writes station_v1.glb, never over the live station.glb.
MODELS = {"station_v1": (station, "st"), "sat_comms": (sat_comms, "st"), "sat_beacon": (sat_beacon, "st"),
          "sat_survey": (sat_survey, "st")}
for _h in HOUSES:
    MODELS["city_" + _h] = (globals()["city_" + _h], _h)


# ---- UVs, materials, checks, export ----

def swatch_uvs(ob, role):
    """Lays the part's UVs into its role's swatch: box projection on the part's own bounds."""
    idx = role_index(role)
    sx, sy = idx % GRID, idx // GRID
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv = me.uv_layers.active.data
    cos = [v.co for v in me.vertices]
    lo = Vector((min(c.x for c in cos), min(c.y for c in cos), min(c.z for c in cos)))
    hi = Vector((max(c.x for c in cos), max(c.y for c in cos), max(c.z for c in cos)))
    ext = hi - lo
    pad = 3.0 / SW
    for poly in me.polygons:
        n = poly.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        a, b = [(1, 2), (0, 2), (0, 1)][ax]
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            u = (co[a] - lo[a]) / max(1e-4, ext[a])
            v = (co[b] - lo[b]) / max(1e-4, ext[b])
            uv[li].uv = ((sx + pad + u * (1 - 2 * pad)) / GRID, 1.0 - (sy + pad + (1 - v) * (1 - 2 * pad)) / GRID)


def inside_out(ob):
    """Closed part: signed volume must be positive. Returns True if the part looks inside out."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    if any(e.is_boundary for e in bm.edges):
        bm.free()
        print("OPEN PART %s" % ob.name)
        return True
    vol = 0.0
    for f in bm.faces:
        vs = [v.co for v in f.verts]
        for i in range(1, len(vs) - 1):
            vol += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
    bm.free()
    return vol < 0


def fix_winding(ob):
    """Make each closed part's faces consistent and outward; returns 1 if it still fails."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    if inside_out(ob):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(ob.data)
        bm.free()
    if inside_out(ob):
        print("WINDING? %s" % ob.name)
        return 1
    return 0


def palette_material(house, paths):
    m = bpy.data.materials.new("pal_" + house)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(paths[house][0], check_existing=True)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    em = nt.nodes.new("ShaderNodeTexImage")
    em.image = bpy.data.images.load(paths[house][1], check_existing=True)
    nt.links.new(em.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0
    bsdf.inputs["Roughness"].default_value = 0.7
    return m


def look(name, out_dir, size):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.show_backface_culling = True
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x = 360
    sc.render.resolution_y = 360
    sc.render.film_transparent = False
    cam = bpy.data.objects.new("lookcam", bpy.data.cameras.new("lookcam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 50
    t = Vector((0, 0, size * 0.25 if name.startswith("city") else 0.0))
    dist = size * 2.4
    views = [(-90, 0.35), (0, 0.35), (90, 0.35), (180, 0.35), (-90, 1.45)]
    for k, (a, el) in enumerate(views):
        r = math.radians(a)
        cam.location = t + Vector((dist * math.cos(r) * math.cos(el), dist * math.sin(r) * math.cos(el),
                                   dist * math.sin(el)))
        cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out_dir, "%s_%d.png" % (name, k))
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def build(name, paths, look_dir):
    fn, kind = MODELS[name]
    reset()
    fn()
    obs = [o for o, r in _parts]
    bad = 0
    for o, role in _parts:
        bad += fix_winding(o)
        swatch_uvs(o, role)
    house = "neutral" if kind == "st" else kind
    pm = palette_material(house, paths)
    for o in obs:
        o.data.materials.clear()
        o.data.materials.append(pm)
        for p in o.data.polygons:
            p.use_smooth = False
    # join into one mesh: one draw call in game
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    ob.data.name = name
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    dims = ob.dimensions
    out = OUT_CITY if name.startswith("city") else OUT_ST
    os.makedirs(out, exist_ok=True)
    os.makedirs(ART, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), use_selection=True, export_apply=True,
                              export_yup=True, export_image_format="AUTO")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, name + ".blend"))
    print("MODEL %s parts %d tris %d size %.1f x %.1f x %.1f m, winding warnings %d" %
          (name, len(obs), tris, dims.x, dims.y, dims.z, bad))
    if look_dir:
        os.makedirs(look_dir, exist_ok=True)
        look(name, look_dir, max(dims.x, dims.y, dims.z))
    return bad


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    look_dir = argv[argv.index("--look") + 1] if "--look" in argv else ""
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else [m for m in MODELS if m != "station_v1"]
    reset()
    paths = paint_palettes()
    bad = 0
    for name in only:
        if name == "palettes":  # --only palettes: repaint the palette PNGs and build nothing
            continue
        bad += build(name, paths, look_dir)
    print("STATIONS DONE models %d, winding warnings %d" % (len(only), bad))


main()
