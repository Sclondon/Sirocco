# The shipyard's part kit: modular ship parts that snap together (the user, 2026-12-22: "a separate system where we
# can build modular space ships (still in this style), with real components like weapons, bodys, engines etc").
# Style after the fleet and the house ships: "jodorowsky and villeneuve dune aesthetic, a more brutalist, otherworldly
# vibe": weathered concrete slabs, stepped plates, ribs, bronze clamps, red-lit recesses, violet crystal lights.
#
# One glb per part in shipyard/parts/<id>.glb, all in one editable shipyard/art/parts.blend.
# Joint standard (DESIGN.md "Shipyard: modular ships"):
#   - every part has ONE plug, an Empty named <id>__plug_<type>_<size> at the part's origin; its local +Z (Blender)
#     points OUT of the part toward whatever it attaches to, local -Y is the "ref" (which way is up / forward for it);
#   - sockets are Empties <id>__sock_<type>_<size>_<n>[_R], same axes, sitting on a raised octagonal pad;
#     _R sockets are on the right (+X); their left twins are made by reflection in Godot (mirrored pairs);
#   - types: body, engine, weapon, cockpit, wing, utility; sizes S, M, L (octagons 0.42 / 0.72 / 1.12 m round);
#   - a plug fits a socket of the same type and size; the child's bronze collar (16% wider than the pad) sits flush
#     on the pad and hides the seam;
#   - glow points <id>__glow_<n> (engine nozzles), muzzle points <id>__muzzle_<n> (guns, +Y of the empty = way out).
# Exported Y-up: Blender +Y (forward) becomes Godot -Z, the game's nose.
# Colour: UV1 samples one texel of the part role's swatch in shipyard/parts/palette.png (4x4 swatches, 64 px) and
# palette_emit.png; the panel detail (shipyard/parts/panel_detail.png, tiling) is laid on in Godot on UV2 by world box
# projection of the assembled ship, so every part carries the same plates at the same scale.
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P shipyard/tools/build_parts.py
import bpy, bmesh, math, os, struct, zlib, sys
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
YARD = os.path.dirname(HERE)
OUT = os.path.join(YARD, "parts")
ART = os.path.join(YARD, "art")

# ---------------------------------------------------------------- palette
ROLES = {  # role: (albedo, emission)
    "hull": ((0.50, 0.49, 0.47), None),       # weathered concrete
    "hull2": ((0.34, 0.335, 0.33), None),      # darker slabs
    "bone": ((0.66, 0.64, 0.6), None),       # pale caps and plates
    "metal": ((0.37, 0.27, 0.19), None),      # bronze clamps and ribs
    "copper": ((0.58, 0.30, 0.16), None),
    "steel": ((0.20, 0.20, 0.21), None),      # pads, nozzles
    "dark": ((0.07, 0.065, 0.06), None),      # necks, bores
    "recess": ((0.22, 0.05, 0.035), (0.55, 0.09, 0.04)),  # red-lit slots
    "glow": ((1.0, 0.78, 0.5), (1.0, 0.62, 0.3)),         # engine throats
    "crystal": ((0.55, 0.42, 0.95), (0.55, 0.4, 1.0)),    # violet lights
    "stripe": ((0.62, 0.38, 0.22), None),     # faint orange stripe
    "window": ((0.95, 0.66, 0.36), (0.85, 0.52, 0.22)),   # lit slits
}
ROLE_LIST = list(ROLES.keys())
PAL, GRID = 64, 4
SW = PAL // GRID


def role_uv(role):
    i = ROLE_LIST.index(role)
    sx, sy = i % GRID, i // GRID
    return ((sx * SW + SW / 2) / PAL, 1.0 - (sy * SW + SW / 2) / PAL)


def write_png(arr, path):
    """8-bit PNG from a float array (h, w) or (h, w, 3), rows top to bottom."""
    a = (np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8)
    if a.ndim == 2:
        ct, a3 = 0, a
    else:
        ct, a3 = 2, a.reshape(a.shape[0], -1)
    h, w = a.shape[0], a.shape[1]
    raw = b"".join(b"\x00" + a3[r].tobytes() for r in range(h))

    def chunk(t, data):
        c = struct.pack(">I", len(data)) + t + data
        return c + struct.pack(">I", zlib.crc32(t + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ct, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def make_palettes():
    alb = np.zeros((PAL, PAL, 3), np.float32)
    emi = np.zeros((PAL, PAL, 3), np.float32)
    for i, r in enumerate(ROLE_LIST):
        sx, sy = i % GRID, i // GRID
        a, e = ROLES[r]
        alb[sy * SW:(sy + 1) * SW, sx * SW:(sx + 1) * SW] = a
        if e:
            emi[sy * SW:(sy + 1) * SW, sx * SW:(sx + 1) * SW] = e
    write_png(alb, os.path.join(OUT, "palette.png"))
    write_png(emi, os.path.join(OUT, "palette_emit.png"))


def make_detail(res=512, tile_m=6.0):
    """Tiling greyscale plate map, one tile = tile_m metres: plates of a few sizes on a 0.5 m grid, dark seams,
    plate-to-plate tone, rivet rows, grain and sand streaks. Multiplied over the palette in Godot."""
    rng = np.random.default_rng(7)
    n = 8  # 8 x 8 cells of 0.5 m
    owner = -np.ones((n, n), int)
    pid = 0
    for y in range(n):
        for x in range(n):
            if owner[y, x] >= 0:
                continue
            w, h = [(1, 1), (2, 1), (1, 2), (2, 2), (4, 1), (2, 1)][rng.integers(6)]
            ww = 1
            while ww < w and x + ww < n and owner[y, x + ww] < 0:
                ww += 1
            hh = 1
            while hh < h and y + hh < n and all(owner[y + hh, x + i] < 0 for i in range(ww)):
                hh += 1
            owner[y:y + hh, x:x + ww] = pid
            pid += 1
    px = np.arange(res) / res * n
    X, Y = np.meshgrid(px, px)
    cx, cy = np.floor(X).astype(int) % n, np.floor(Y).astype(int) % n
    own = owner[cy, cx]
    # seams where the owner changes to the right or below (tiling: wrap)
    seam = np.zeros((res, res), np.float32)
    k = res // n
    for d in (1, 2):
        e = (own != np.roll(own, -d, 1)) | (own != np.roll(own, -d, 0))
        seam = np.maximum(seam, e.astype(np.float32) * (1.0 if d == 1 else 0.5))
        e2 = (own != np.roll(own, d, 1)) | (own != np.roll(own, d, 0))
        seam = np.maximum(seam, e2.astype(np.float32) * (0.7 if d == 1 else 0.3))
    tone = (np.sin(own * 12.9898 + 3.1) * 43758.5453) % 1.0

    def tnoise(f, seed):
        """Periodic value noise with f cells per tile."""
        g = np.random.default_rng(seed).random((f, f))
        u = np.arange(res) / res * f
        U, V = np.meshgrid(u, u)
        i0, j0 = np.floor(U).astype(int), np.floor(V).astype(int)
        fu, fv = U - i0, V - j0
        fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
        a, b = g[j0 % f, i0 % f], g[j0 % f, (i0 + 1) % f]
        c, d2 = g[(j0 + 1) % f, i0 % f], g[(j0 + 1) % f, (i0 + 1) % f]
        return a + (b - a) * fu + (c - a) * fv + (a - b - c + d2) * fu * fv

    grain = tnoise(64, 1) * 0.5 + tnoise(128, 2) * 0.5
    mott = tnoise(8, 3) * 0.6 + tnoise(16, 4) * 0.4
    streak = tnoise(32, 5)
    # streaks: stretch vertically by sampling a 1D-ish noise
    s1 = np.random.default_rng(6).random(64)
    col = s1[(np.arange(res) * 64 // res)]
    streaks = np.clip((col[None, :] - 0.55) * 3.0, 0, 1) * (0.5 + 0.5 * tnoise(4, 8))
    # rivets along some plate edges
    riv = np.zeros((res, res), np.float32)
    step = k // 4
    yy, xx = np.mgrid[0:res, 0:res]
    near_edge = (np.roll(seam, 3, 0) > 0.6) & ((xx % step) == step // 2)
    riv[near_edge] = 1.0
    d = 0.92 + 0.08 * tone
    d *= 1.0 - 0.3 * seam
    d *= 1.0 - 0.18 * riv
    d *= 0.9 + 0.12 * grain
    d *= 0.93 + 0.1 * mott
    d *= 1.0 - 0.1 * streaks
    d = np.clip(d, 0, 1)
    write_png(d, os.path.join(OUT, "panel_detail.png"))
    return float(d.mean())


# ---------------------------------------------------------------- geometry
CUR = []  # (object, role) of the part being built


def obj(name, bm, role):
    me = bpy.data.meshes.new(name)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    CUR.append((ob, role))
    return ob


def loft(role, sections, name="loft", closed_loop=False):
    """Solid through point rings (same count), capped at both ends (or joined into a loop)."""
    bm = bmesh.new()
    rings = [[bm.verts.new(p) for p in s] for s in sections]
    n = len(sections[0])
    pairs = list(zip(rings, rings[1:]))
    if closed_loop:
        pairs.append((rings[-1], rings[0]))
    for a, b in pairs:
        for j in range(n):
            k = (j + 1) % n
            bm.faces.new((a[j], a[k], b[k], b[j]))
    if not closed_loop:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return obj(name, bm, role)


def V(*a):
    return Vector(a)


def rect(w, h, ch):
    ch = max(0.02, min(ch, w * 0.45, h * 0.45))
    a, b = w / 2, h / 2
    return [(a - ch, -b), (a, -b + ch), (a, b - ch), (a - ch, b), (-a + ch, b), (-a, b - ch), (-a, -b + ch), (-a + ch, -b)]


def slab(role, origin, D, A, B, secs, name="slab"):
    """Lofted slab along axis D from origin: secs = [(d, w, h, off_b, ch[, off_a])], chamfered rectangles in the
    plane (A wide, B tall)."""
    O, D, A, B = Vector(origin), Vector(D), Vector(A), Vector(B)
    rings = []
    for s in secs:
        d, w, h, ob, ch = s[:5]
        oa = s[5] if len(s) > 5 else 0.0
        c = O + D * d + B * ob + A * oa
        rings.append([c + A * x + B * y for x, y in rect(w, h, ch)])
    return loft(role, rings, name)


def box(role, c, half, ch=0.04, name="box"):
    """Axis box (Blender axes) chamfered on the four edges along Y."""
    c = Vector(c)
    return slab(role, c - V(0, half[1], 0), V(0, 1, 0), V(1, 0, 0), V(0, 0, 1),
                [(0, 2 * half[0], 2 * half[2], 0, ch), (2 * half[1], 2 * half[0], 2 * half[2], 0, ch)], name)


def frame(D, A=None):
    """Two in-plane axes for a ring round axis D, the first along A where given."""
    D = Vector(D).normalized()
    if A is None:
        A = V(0, 0, 1) if abs(D.z) < 0.9 else V(0, 1, 0)
    A = (Vector(A) - D * D.dot(A)).normalized()
    return D, A, D.cross(A)


def oprism(role, c, D, rings, seg=8, A=None, name="prism"):
    """Octagonal (seg-sided) solid along D from centre c: rings = [(d, r)], flats facing A."""
    D, A, B = frame(D, A)
    c = Vector(c)
    ph = math.pi / seg
    out = []
    for d, r in rings:
        out.append([c + D * d + (A * math.cos(ph + 2 * math.pi * i / seg) + B * math.sin(ph + 2 * math.pi * i / seg)) * r
                    for i in range(seg)])
    return loft(role, out, name)


def lathe(role, c, D, prof, seg=12, A=None, name="lathe"):
    """Closed profile [(r, d)] spun round axis D: a ring solid (nozzle bells)."""
    D, A, B = frame(D, A)
    c = Vector(c)
    ph = math.pi / seg
    rings = []
    for i in range(seg):
        a = ph + 2 * math.pi * i / seg
        rd = A * math.cos(a) + B * math.sin(a)
        rings.append([c + rd * r + D * d for r, d in prof])
    return loft(role, rings, name, closed_loop=True)


def rod(role, a, b, w, name="rod"):
    a, b = Vector(a), Vector(b)
    return oprism(role, a, b - a, [(0, w / 2), ((b - a).length, w / 2)], seg=4, name=name)


# ---------------------------------------------------------------- joints
PAD_R = {"S": 0.42, "M": 0.72, "L": 1.12}
PAD_UP = 0.06
JOINTS = []  # (name, kind, data) for the part being built


def axes_matrix(pos, out, ref):
    """Empty matrix: local +Z = out, local -Y = ref (so Godot's basis.y = out, basis.z = ref after the Y-up turn)."""
    out = Vector(out).normalized()
    ref = (Vector(ref) - out * out.dot(ref)).normalized()
    y = -ref
    x = y.cross(out)
    m = Matrix((x, y, out)).transposed().to_4x4()
    m.translation = Vector(pos)
    return m


def pad(size, pos, out, ref):
    oprism("steel", Vector(pos), out, [(-0.3, PAD_R[size]), (PAD_UP, PAD_R[size])], A=ref, name="pad")
    oprism("dark", Vector(pos), out, [(PAD_UP - 0.01, PAD_R[size] * 0.55), (PAD_UP + 0.005, PAD_R[size] * 0.55)], A=ref,
           name="padmark")


def sockets(part, rows):
    """rows: (type, size, n, right, pos, out, ref). Pads for each spot (and its mirror) plus the Empties."""
    spots = {}
    for t, s, n, right, pos, out, ref in rows:
        key = (round(pos[0], 3), round(pos[1], 3), round(pos[2], 3))
        cur = spots.get(key)
        if cur is None or PAD_R[s] > PAD_R[cur[0]]:
            spots[key] = (s, pos, out, ref, right)
        name = "%s__sock_%s_%s_%d%s" % (part, t, s, n, "_R" if right else "")
        p = Vector(pos) + Vector(out).normalized() * PAD_UP
        JOINTS.append((name, axes_matrix(p, out, ref)))
    for s, pos, out, ref, right in spots.values():
        pad(s, pos, out, ref)
        if right:
            mp = V(-pos[0], pos[1], pos[2])
            mo = V(-out[0], out[1], out[2])
            mr = V(-ref[0], ref[1], ref[2])
            pad(s, mp, mo, mr)


def plug(part, t, s, out, ref):
    """The part's plug at its origin, with the collar that sits on the parent's pad."""
    JOINTS.append(("%s__plug_%s_%s" % (part, t, s), axes_matrix(V(0, 0, 0), out, ref)))
    inward = -Vector(out)
    R = PAD_R[s]
    oprism("steel", V(0, 0, 0), inward, [(-0.02, R * 1.16), (0.12, R * 1.16)], A=ref, name="collar")
    oprism("metal", V(0, 0, 0), inward, [(0.02, R * 1.2), (0.08, R * 1.2)], A=ref, name="collarband")
    oprism("dark", V(0, 0, 0), inward, [(0.11, R * 0.94), (0.3, R * 0.94)], A=ref, name="neck")


def point(part, kind, n, pos, out=(0, 1, 0), ref=(0, 0, 1)):
    JOINTS.append(("%s__%s_%d" % (part, kind, n), axes_matrix(pos, out, ref)))


def sym(fn):
    fn(1.0)
    fn(-1.0)


X, Y, Z = V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)
O = V(0, 0, 0)


# ---------------------------------------------------------------- the parts
def hull_spine():
    """Long keel slab, 9 m: stepped dorsal plates with bronze ribs, rear sponsons for small engines, a keel blade."""
    p = "hull_spine"
    plug(p, "body", "M", Y, Z)
    slab("hull", O, -Y, X, Z, [(0.1, 1.7, 1.5, 0, 0.2), (1.0, 2.2, 1.8, 0.05, 0.3), (7.6, 2.4, 1.9, 0.05, 0.35),
                                (9.0, 2.0, 1.6, 0, 0.3)], "keel")
    slab("hull2", O, -Y, X, Z, [(1.6, 1.4, 0.3, 1.12, 0.08), (2.4, 1.8, 0.3, 1.15, 0.1), (7.4, 1.8, 0.3, 1.15, 0.1),
                                 (7.9, 1.4, 0.3, 1.12, 0.08)], "plate1")
    slab("bone", O, -Y, X, Z, [(2.9, 0.8, 0.26, 1.4, 0.06), (3.3, 1.1, 0.26, 1.42, 0.08), (6.2, 1.1, 0.26, 1.42, 0.08),
                                (6.6, 0.8, 0.26, 1.4, 0.06)], "plate2")
    for d in (3.5, 4.3, 5.1, 5.9):
        box("metal", (0, -d, 1.45), (0.62, 0.07, 0.2), 0.03, "rib")
    box("recess", (0, -4.7, 1.56), (0.25, 1.1, 0.02), 0.01, "slot")

    def side(s):
        slab("hull2", O, -Y, X, Z, [(5.0, 0.5, 0.55, -0.35, 0.1, 1.3 * s), (6.0, 0.9, 0.9, -0.35, 0.18, 1.35 * s),
                                     (8.7, 0.9, 0.9, -0.35, 0.18, 1.35 * s)], "sponson")
        box("stripe", (1.81 * s, -7.2, -0.2), (0.02, 1.2, 0.05), 0.01, "stripe")
        box("recess", (1.81 * s, -7.2, -0.48), (0.02, 1.0, 0.07), 0.01, "vent")
        box("metal", (1.35 * s, -6.1, -0.35), (0.5, 0.1, 0.5), 0.05, "clamp")
        box("hull2", (1.2 * s, -1.9, -0.3), (0.1, 0.6, 0.35), 0.05, "cheek")
        for i in range(3):
            box("window", (1.22 * s + 0.08 * s, -1.55 - i * 0.32, 0.45), (0.02, 0.1, 0.05), 0.01, "win")
    sym(side)
    box("hull2", (0, -6.5, -1.15), (0.16, 1.8, 0.35), 0.06, "keelblade")
    sockets(p, [
        ("cockpit", "M", 0, False, O, Y, Z), ("weapon", "M", 0, False, O, Y, Z),
        ("body", "M", 0, False, V(0, -9.0, 0), -Y, Z), ("engine", "M", 0, False, V(0, -9.0, 0), -Y, Z),
        ("engine", "S", 0, True, V(1.35, -8.7, -0.35), -Y, Z),
        ("wing", "M", 0, True, V(1.14, -3.4, 0.2), X, Z),
        ("weapon", "S", 0, False, V(0, -2.0, 1.3), Z, Y),
        ("cockpit", "S", 0, False, V(0, -7.15, 1.3), Z, Y),
        ("utility", "S", 0, False, V(0, -2.4, -0.9), -Z, Y),
    ])


def hull_wedge():
    """Broad arrowhead, 7 m long, 5 m across: a raised spine, stepped wing plates, three engine places aft."""
    p = "hull_wedge"
    plug(p, "body", "M", Y, Z)
    slab("hull", O, -Y, X, Z, [(0.1, 1.6, 1.4, 0, 0.2), (1.8, 3.0, 1.45, 0, 0.3), (5.4, 5.0, 1.5, -0.05, 0.3),
                                (7.0, 5.2, 1.45, -0.05, 0.25)], "wedge")
    slab("hull2", O, -Y, X, Z, [(0.6, 0.8, 0.4, 0.85, 0.1), (1.6, 1.3, 0.5, 0.92, 0.12), (6.6, 1.3, 0.5, 0.92, 0.12),
                                 (6.9, 1.0, 0.4, 0.88, 0.1)], "ridge")
    for d in (1.8, 2.5, 3.2, 3.9):
        box("metal", (0, -d, 1.19), (0.55, 0.08, 0.05), 0.02, "rib")

    def side(s):
        slab("bone", O, -Y, X, Z, [(5.3, 1.0, 0.18, 0.78, 0.05, 1.45 * s), (6.8, 1.2, 0.18, 0.78, 0.05, 1.45 * s)], "wplate")
        box("stripe", (0.66 * s, -3.6, 0.95), (0.02, 1.6, 0.05), 0.01, "stripe")
        box("recess", (2.38 * s, -7.03, 0.35), (0.12, 0.03, 0.12), 0.02, "vent")
        box("recess", (2.38 * s, -7.03, -0.4), (0.12, 0.03, 0.12), 0.02, "vent")
        box("metal", (0.9 * s, -1.2, 0.0), (0.06, 0.5, 0.65), 0.02, "clamp")
        rod("metal", (0.75 * s, -0.6, 0.62), (1.9 * s, -4.4, 0.62), 0.1, "edge")
    sym(side)
    sockets(p, [
        ("cockpit", "M", 0, False, O, Y, Z), ("weapon", "M", 0, False, O, Y, Z),
        ("body", "M", 0, False, V(0, -7.0, -0.05), -Y, Z), ("engine", "M", 0, False, V(0, -7.0, -0.05), -Y, Z),
        ("engine", "M", 1, True, V(1.9, -7.0, -0.05), -Y, Z),
        ("wing", "M", 0, True, V(2.52, -6.2, -0.05), X, Z),
        ("weapon", "S", 0, True, V(1.5, -4.6, 0.62), Z, Y),
        ("cockpit", "S", 0, False, V(0, -5.4, 1.17), Z, Y),
        ("utility", "S", 0, False, V(0, -3.2, -0.72), -Z, Y),
    ])


def hull_block():
    """Heavy carrier block, 6 m long, 4.6 across: two stepped tiers, bronze bands, a big engine place and four small."""
    p = "hull_block"
    plug(p, "body", "M", Y, Z)
    slab("hull", O, -Y, X, Z, [(0.1, 3.2, 2.6, 0, 0.35), (0.7, 4.4, 3.2, 0, 0.45), (5.3, 4.6, 3.4, 0, 0.5),
                                (6.0, 4.2, 3.1, 0, 0.45)], "block")
    slab("hull2", O, -Y, X, Z, [(1.0, 1.6, 0.35, 1.84, 0.08), (1.4, 2.0, 0.35, 1.85, 0.1), (4.6, 2.0, 0.35, 1.85, 0.1),
                                 (5.0, 1.6, 0.35, 1.84, 0.08)], "tier1")
    slab("bone", O, -Y, X, Z, [(1.6, 1.2, 0.3, 2.15, 0.08), (4.4, 1.2, 0.3, 2.15, 0.08)], "tier2")
    for d in (3.0, 3.5, 4.0):
        box("metal", (0, -d, 2.36), (0.66, 0.07, 0.08), 0.02, "rib")
    for d in (0.95, 5.6):
        slab("metal", O, -Y, X, Z, [(d - 0.13, 4.72, 3.52, 0, 0.5), (d + 0.13, 4.72, 3.52, 0, 0.5)], "band")
    box("recess", (0, -0.98, 1.6), (1.0, 0.02, 0.06), 0.01, "slit")

    def side(s):
        for i in range(4):
            box("window", (0.5 * s + 0.25 * s * i, 0.11, 0.95), (0.08, 0.02, 0.05), 0.01, "win")
        box("recess", (2.31 * s, -4.0, 1.2), (0.02, 0.5, 0.05), 0.01, "vent")
        box("stripe", (2.31 * s, -1.6, -0.2), (0.02, 0.5, 0.9), 0.01, "stripe")
        box("hull2", (1.6 * s, -1.6, -1.72), (0.55, 0.7, 0.1), 0.04, "skid")
    sym(side)
    sockets(p, [
        ("cockpit", "M", 0, False, O, Y, Z), ("weapon", "M", 0, False, O, Y, Z),
        ("body", "M", 0, False, V(0, -6.0, 0), -Y, Z), ("engine", "L", 0, False, V(0, -6.0, 0), -Y, Z),
        ("engine", "S", 0, True, V(1.55, -6.0, 1.0), -Y, Z), ("engine", "S", 1, True, V(1.55, -6.0, -1.0), -Y, Z),
        ("wing", "M", 0, True, V(2.27, -3.0, 0.3), X, Z),
        ("utility", "S", 0, True, V(2.29, -4.6, -0.8), X, Y),
        ("weapon", "S", 0, True, V(1.45, -3.4, 1.7), Z, Y),
        ("cockpit", "S", 0, False, V(0, -2.2, 2.3), Z, Y),
    ])


def engine_bell():
    p = "engine_bell"
    plug(p, "engine", "L", Y, Z)
    oprism("hull2", O, -Y, [(0.12, 1.18), (1.5, 1.26)], name="housing")
    for k in range(8):
        a = k * math.pi / 4
        d = V(math.cos(a), 0, math.sin(a))
        c = d * 1.33 + V(0, -0.85, 0)
        t = V(-math.sin(a), 0, math.cos(a))
        bm_c = c
        slab("metal", bm_c, -Y, t, d, [(-0.55, 0.09, 0.26, 0, 0.02), (0.55, 0.09, 0.26, 0, 0.02)], "fin")
    oprism("metal", O, -Y, [(1.45, 1.3), (1.62, 1.3)], name="lip")
    lathe("steel", O, -Y, [(1.06, 1.5), (1.36, 2.85), (1.24, 2.92), (0.84, 1.62)], seg=12, name="bell")
    oprism("glow", O, -Y, [(1.55, 0.88), (1.66, 0.88)], seg=12, name="throat")
    oprism("dark", O, -Y, [(1.2, 0.3), (1.7, 0.3)], name="spike")
    point(p, "glow", 0, V(0, -2.5, 0), -Y, Z)


def engine_twin():
    p = "engine_twin"
    plug(p, "engine", "M", Y, Z)
    slab("hull", O, -Y, X, Z, [(0.1, 1.5, 1.15, 0, 0.15), (1.6, 1.7, 1.2, 0, 0.18), (1.9, 1.6, 1.1, 0, 0.15)], "block")
    for x in (-0.4, 0.0, 0.4):
        box("metal", (x, -1.0, 0.8), (0.04, 0.6, 0.22), 0.015, "radiator")
    box("stripe", (0, -1.0, -0.61), (0.5, 0.6, 0.02), 0.01, "stripe")

    def noz(s):
        c = V(0.42 * s, 0, 0)
        lathe("steel", c, -Y, [(0.3, 1.85), (0.47, 2.55), (0.41, 2.62), (0.24, 1.95)], seg=10, name="nozzle")
        oprism("glow", c, -Y, [(1.9, 0.27), (1.99, 0.27)], seg=10, name="throat")
        box("recess", (0.79 * s, -1.2, 0.0), (0.02, 0.35, 0.18), 0.01, "vent")
    sym(noz)
    point(p, "glow", 0, V(-0.42, -2.4, 0), -Y, Z)
    point(p, "glow", 1, V(0.42, -2.4, 0), -Y, Z)


def engine_pod():
    p = "engine_pod"
    plug(p, "engine", "S", Y, Z)
    oprism("hull", O, -Y, [(0.1, 0.4), (1.9, 0.4), (2.1, 0.34)], name="can")
    oprism("metal", O, -Y, [(0.3, 0.46), (0.5, 0.46)], name="ring")
    oprism("metal", O, -Y, [(1.2, 0.45), (1.36, 0.45)], name="ring")
    box("recess", (0, -0.85, 0.37), (0.06, 0.3, 0.02), 0.01, "slot")
    lathe("steel", O, -Y, [(0.24, 2.05), (0.4, 2.62), (0.34, 2.68), (0.18, 2.15)], seg=10, name="nozzle")
    oprism("glow", O, -Y, [(2.1, 0.21), (2.17, 0.21)], seg=10, name="throat")
    point(p, "glow", 0, V(0, -2.45, 0), -Y, Z)


def weapon_lance():
    """Spinal lance on the nose: a 5.7 m barrel in bronze clamps, a violet charge in the muzzle."""
    p = "weapon_lance"
    plug(p, "weapon", "M", -Y, Z)
    slab("hull2", O, Y, X, Z, [(0.1, 1.3, 1.1, 0, 0.2), (1.4, 1.1, 0.9, 0, 0.2)], "breech")
    oprism("hull", O, Y, [(1.4, 0.38), (5.2, 0.3)], name="barrel")
    for d in (2.2, 3.2, 4.2):
        oprism("metal", O, Y, [(d, 0.43), (d + 0.18, 0.43)], name="clamp")
    rod("bone", (0, 1.3, 0.52), (0, 4.9, 0.36), 0.12, "rail")
    rod("bone", (0, 1.3, 0.52), (0, 1.3, 0.3), 0.12, "post")
    oprism("steel", O, Y, [(5.2, 0.42), (5.75, 0.42)], name="muzzle")
    oprism("crystal", O, Y, [(5.6, 0.2), (5.8, 0.2)], name="charge")

    def side(s):
        box("recess", (0.56 * s, 0.75, 0.0), (0.02, 0.4, 0.12), 0.01, "vent")
        slab("hull2", O, Y, X, Z, [(1.2, 0.18, 0.3, -0.45, 0.04, 0.42 * s), (3.4, 0.14, 0.2, -0.36, 0.04, 0.3 * s)], "prong")
    sym(side)
    point(p, "muzzle", 0, V(0, 5.85, 0), Y, Z)


def weapon_turret():
    p = "weapon_turret"
    plug(p, "weapon", "S", -Z, Y)
    oprism("steel", O, Z, [(0.1, 0.55), (0.28, 0.55)], A=Y, name="ring")
    slab("hull", O, Y, X, Z, [(-0.5, 0.9, 0.42, 0.52, 0.1), (0.35, 1.0, 0.5, 0.55, 0.12), (0.65, 0.7, 0.36, 0.52, 0.1)], "housing")
    box("metal", (0, -0.1, 0.83), (0.3, 0.25, 0.05), 0.02, "sight")

    def gun(s):
        oprism("hull2", V(0.2 * s, 0, 0.53), Y, [(0.5, 0.08), (1.55, 0.07)], A=Z, name="barrel")
        oprism("metal", V(0.2 * s, 0, 0.53), Y, [(1.4, 0.1), (1.6, 0.1)], A=Z, name="tip")
        box("recess", (0.51 * s, 0.0, 0.55), (0.02, 0.2, 0.06), 0.01, "vent")
    sym(gun)
    point(p, "muzzle", 0, V(-0.2, 1.65, 0.53), Y, Z)
    point(p, "muzzle", 1, V(0.2, 1.65, 0.53), Y, Z)


def weapon_rack():
    p = "weapon_rack"
    plug(p, "weapon", "S", -Z, Y)
    box("steel", (0, 0, 0.3), (0.2, 0.35, 0.2), 0.04, "pylon")
    slab("hull", O, Y, X, Z, [(-0.8, 0.9, 0.5, 0.66, 0.08), (0.6, 0.9, 0.5, 0.66, 0.08)], "rack")
    for y in (-0.45, 0.25):
        slab("metal", O, Y, X, Z, [(y - 0.06, 0.98, 0.58, 0.66, 0.09), (y + 0.06, 0.98, 0.58, 0.66, 0.09)], "strap")
    n = 0
    for x in (-0.22, 0.22):
        for z in (0.54, 0.78):
            oprism("recess", V(x, 0, z), Y, [(0.55, 0.09), (0.64, 0.09)], A=Z, name="tube")
            point(p, "muzzle", n, V(x, 0.66, z), Y, Z)
            n += 1


def cockpit_visor():
    """The head: a blunt wedge with a lit slit under a heavy brow, two prongs below."""
    p = "cockpit_visor"
    plug(p, "cockpit", "M", -Y, Z)
    slab("hull", O, Y, X, Z, [(0.1, 1.6, 1.3, 0, 0.22), (1.2, 1.7, 1.25, 0.08, 0.25), (2.3, 1.1, 0.75, 0.12, 0.2),
                               (2.6, 0.7, 0.45, 0.1, 0.12)], "head")
    box("hull2", (0, 1.55, 0.58), (0.78, 0.5, 0.09), 0.04, "brow")
    box("window", (0, 1.62, 0.44), (0.68, 0.42, 0.04), 0.02, "slit")
    box("metal", (0, 0.55, 0.0), (0.88, 0.1, 0.5), 0.04, "clamp")

    def side(s):
        slab("hull2", O, Y, X, Z, [(1.0, 0.24, 0.32, -0.5, 0.05, 0.45 * s), (3.3, 0.16, 0.2, -0.42, 0.04, 0.42 * s)], "prong")
        box("metal", (0.45 * s, 2.4, -0.42), (0.14, 0.06, 0.15), 0.02, "band")
        box("recess", (0.83 * s, 1.0, -0.2), (0.02, 0.3, 0.07), 0.01, "vent")
    sym(side)


def cockpit_spire():
    """A bridge tower on top: stepped octagons, a band of lit windows, a violet crystal crown."""
    p = "cockpit_spire"
    plug(p, "cockpit", "S", -Z, Y)
    oprism("hull", O, Z, [(0.1, 0.52), (0.7, 0.48)], A=Y, name="t1")
    oprism("hull2", O, Z, [(0.7, 0.4), (1.1, 0.37)], A=Y, name="t2")
    oprism("window", O, Z, [(1.1, 0.35), (1.22, 0.35)], A=Y, name="band")
    oprism("bone", O, Z, [(1.22, 0.33), (1.55, 0.3)], A=Y, name="t3")
    oprism("crystal", O, Z, [(1.55, 0.26), (1.85, 0.06)], A=Y, name="crown")
    oprism("metal", O, Z, [(0.62, 0.53), (0.74, 0.53)], A=Y, name="clamp")
    box("hull2", (0, 0.45, 0.95), (0.25, 0.22, 0.12), 0.04, "visor")
    box("window", (0, 0.68, 0.97), (0.18, 0.02, 0.04), 0.01, "slit")
    rod("metal", (0.18, -0.15, 1.5), (0.18, -0.15, 2.4), 0.05, "mast")


def fin_blade():
    """A swept, drooping blade (right side; the left is its mirror)."""
    p = "fin_blade"
    plug(p, "wing", "M", -X, Z)
    slab("hull2", O, X, Y, Z, [(0.1, 1.5, 0.9, 0, 0.15), (0.5, 1.5, 0.9, 0, 0.15)], "root")
    slab("hull", O, X, Y, Z, [(0.3, 2.6, 0.42, 0.0, 0.1, -0.3), (1.2, 2.4, 0.36, -0.05, 0.1, -0.7),
                               (3.4, 1.2, 0.22, -0.25, 0.06, -1.8), (3.7, 0.8, 0.2, -0.28, 0.05, -2.0)], "blade")
    slab("metal", O, X, Y, Z, [(0.5, 0.14, 0.3, -0.01, 0.03, 0.96), (3.45, 0.12, 0.16, -0.26, 0.03, -1.25)], "edge")
    slab("stripe", O, X, Y, Z, [(0.7, 0.18, 0.39, -0.01, 0.03, -0.15), (3.0, 0.14, 0.24, -0.19, 0.03, -1.3)], "stripe")
    box("recess", (0.3, -0.75, 0.0), (0.02, 0.35, 0.22), 0.01, "vent")
    sockets(p, [("weapon", "S", 0, False, V(3.0, -1.6, -0.13), Z, Y)])


def pod_sensor():
    p = "pod_sensor"
    plug(p, "utility", "S", Z, Y)
    box("steel", (0, 0, -0.45), (0.13, 0.3, 0.32), 0.04, "strut")
    oprism("hull", V(0, 0, -0.95), Y, [(-0.9, 0.24), (-0.7, 0.34), (0.5, 0.34), (0.62, 0.28)], A=Z, name="pod")
    oprism("metal", V(0, 0, -0.95), Y, [(-0.1, 0.38), (0.06, 0.38)], A=Z, name="band")
    oprism("crystal", V(0, 0, -0.95), Y, [(0.62, 0.2), (0.85, 0.08)], A=Z, name="lens")
    box("hull2", (0, -0.85, -0.95), (0.03, 0.15, 0.42), 0.01, "tailfin")


PARTS = [hull_spine, hull_wedge, hull_block, engine_bell, engine_twin, engine_pod, weapon_lance, weapon_turret,
         weapon_rack, cockpit_visor, cockpit_spire, fin_blade, pod_sensor]


# ---------------------------------------------------------------- checks
def signed_volume(me):
    vol = 0.0
    for poly in me.polygons:
        vs = [me.vertices[i].co for i in poly.vertices]
        for i in range(1, len(vs) - 1):
            vol += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
    return vol


def fix_shell(ob):
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    open_edges = sum(1 for e in bm.edges if e.is_boundary)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    if signed_volume(me) < 0:
        for poly in me.polygons:
            poly.flip()
        me.update()
    return open_edges


def inside_out(ob):
    """Faces of a closed shell whose outward ray leaves the skin an odd number of times."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    bad = 0
    for f in bm.faces:
        if f.calc_area() < 1e-9:
            continue
        votes = 0
        for lean in (Vector((0, 0, 0)), Vector((0.13, 0.07, 0.0)), Vector((-0.05, 0.11, 0.09))):
            way = (f.normal + lean - f.normal * f.normal.dot(lean)).normalized()
            at = f.calc_center_median() + f.normal * 2e-5
            hits = 0
            while hits < 40:
                h = tree.ray_cast(at, way)
                if h[0] is None:
                    break
                hits += 1
                at = h[0] + way * 2e-5
            votes += hits % 2
        if votes >= 2:
            bad += 1
    bm.free()
    return bad


def glb_nodes(path):
    import json
    with open(path, "rb") as f:
        data = f.read()
    ln = struct.unpack("<I", data[12:16])[0]
    js = json.loads(data[20:20 + ln])
    return [n.get("name", "") for n in js["nodes"]]


def export_material():
    m = bpy.data.materials.get("shipyard_part") or bpy.data.materials.new("shipyard_part")
    if m.node_tree and any(n.type == "TEX_IMAGE" for n in m.node_tree.nodes):
        return m
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.join(OUT, "palette.png"), check_existing=True)
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    em = nt.nodes.new("ShaderNodeTexImage")
    em.image = bpy.data.images.load(os.path.join(OUT, "palette_emit.png"), check_existing=True)
    em.interpolation = "Closest"
    nt.links.new(em.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0
    bsdf.inputs["Roughness"].default_value = 0.75
    return m


def build_part(fn):
    global CUR, JOINTS
    CUR, JOINTS = [], []
    name = fn.__name__
    fn()
    open_total, bad_total = 0, 0
    for ob, role in CUR:
        open_total += fix_shell(ob)
        b = inside_out(ob)
        if b:
            print("INSIDE OUT %s %s faces %d" % (name, ob.name, b))
        bad_total += b
        uvl = ob.data.uv_layers.new(name="UVMap")
        u = role_uv(role)
        for l in uvl.data:
            l.uv = u
        for poly in ob.data.polygons:
            poly.use_smooth = False
    bpy.ops.object.select_all(action="DESELECT")
    for ob, _ in CUR:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = CUR[0][0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    ob.data.name = name
    ob.data.materials.clear()
    ob.data.materials.append(export_material())
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    empties = []
    for jn, m in JOINTS:
        e = bpy.data.objects.new(jn, None)
        e.empty_display_type = "ARROWS"
        e.empty_display_size = 0.4
        bpy.context.scene.collection.objects.link(e)
        e.matrix_world = m
        e.parent = ob
        empties.append(e)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    for e in empties:
        e.select_set(True)
    glb = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=glb, use_selection=True, export_apply=True, export_yup=True,
                              export_materials="NONE", export_extras=False)
    d = ob.dimensions
    print("PART %-14s tris %5d  %.1f x %.1f x %.1f m  shells %d open edges %d inside-out faces %d  joints %d" % (
        name, tris, d.x, d.y, d.z, len(CUR), open_total, bad_total, len(JOINTS)))
    return ob, empties, tris, bad_total, open_total


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(ART, exist_ok=True)
    make_palettes()
    print("DETAIL mean %.3f" % make_detail())
    only = None
    if "--" in sys.argv:
        a = sys.argv[sys.argv.index("--") + 1:]
        if a:
            only = set(a)
    total_bad = 0
    built = []
    for i, fn in enumerate(PARTS):
        if only and fn.__name__ not in only:
            continue
        ob, empties, tris, bad, opn = build_part(fn)
        total_bad += bad + (1 if opn else 0)
        # spread them out in the .blend so they can be looked at side by side
        off = Vector(((i % 5) * 8.0, -(i // 5) * 12.0, 0))
        ob.location += off
        built.append(fn.__name__)
    if not only:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "parts.blend"))
    print("PARTS DONE %d built, problems %d" % (len(built), total_bad))


main()
