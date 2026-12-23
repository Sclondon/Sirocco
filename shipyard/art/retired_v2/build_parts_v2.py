# The shipyard's part kit, v2 (the user, 2026-12-22: "a separate system where we can build modular space ships (still
# in this style), with real components like weapons, bodys, engines etc"; the coordinator's review of v1: generic
# low-poly military parts, blocky up close, flat stickers -> work from the fleet and house ships: monumental plain
# masses, strange curves against sheer slabs, deep shadowed openings, tiny windows for scale, softened edges, a
# baked texture with shadowed corners and wear). v1 is retired in shipyard/art/retired_v1/.
#
# Redone in v2: hull_spine (long keel), hull_wedge (now a crescent), engine_bell, weapon_lance, cockpit_visor,
# fin_blade (a sickle vane). The other seven keep their v1 shapes for now but share v2's bevels, smoothing and bake.
#
# Joint standard (DESIGN.md "Shipyard: modular ships"), unchanged from v1:
#   - every part has ONE plug, an Empty <id>__plug_<type>_<size> at the part's origin; local +Z (Blender) points OUT of
#     the part toward its parent, local -Y is the "ref" (up, or forward for things on top and sides);
#   - sockets are Empties <id>__sock_<type>_<size>_<n>[_R], same axes, each on a plain raised cap (the pad) that the
#     child's collar covers; _R sockets are on the right (+X), their left twins are made by reflection in Godot;
#   - types body, engine, weapon, cockpit, wing, utility; sizes S, M, L (octagons 0.42 / 0.72 / 1.12 m round);
#   - glow points <id>__glow_<n> (nozzles), muzzles <id>__muzzle_<n> (+Y of the empty = way out).
# Colour: ONE atlas for every part (shipyard/parts/parts_albedo.png + parts_emit.png, 2048 px, UV1), baked here with
# Cycles from all parts at once: role colour x ambient occlusion x plate seams (one panel scale, in metres) x edge
# wear x grime; tiny lit windows painted on "winband" faces, grille lines on "grille" faces.
# Each part's occupied space is written as a voxel grid (shipyard/parts/<id>.vox.json, Godot axes, 0.2 m) so the
# builder can refuse a socket where the part would run into another.
# Exported Y-up: Blender +Y (forward) becomes Godot -Z, the game's nose.
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P shipyard/tools/build_parts.py
import bpy, bmesh, math, os, struct, zlib, sys, json, base64
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
YARD = os.path.dirname(HERE)
OUT = os.path.join(YARD, "parts")
ART = os.path.join(YARD, "art")
ATLAS = 2048
VOX = 0.2
SPREAD = 30.0  # metres between parts while they are baked together

# ---------------------------------------------------------------- roles
ROLE_LIST = ["hull", "hull2", "bone", "metal", "copper", "steel", "dark", "recess", "glow", "crystal", "stripe",
             "window", "winband", "grille"]
ALBEDO = {
    "hull": (0.70, 0.62, 0.50), "hull2": (0.52, 0.46, 0.39), "bone": (0.80, 0.75, 0.66),
    "metal": (0.40, 0.31, 0.22), "copper": (0.48, 0.29, 0.17), "steel": (0.24, 0.23, 0.22),
    "dark": (0.05, 0.045, 0.04), "recess": (0.10, 0.03, 0.02), "glow": (1.0, 0.82, 0.6),
    "crystal": (0.6, 0.5, 0.95), "stripe": (0.58, 0.36, 0.22), "window": (0.9, 0.66, 0.4),
    "winband": (0.045, 0.04, 0.035), "grille": (0.14, 0.125, 0.11),
}
EMIT = {"recess": (0.45, 0.07, 0.03), "glow": (1.0, 0.62, 0.3), "crystal": (0.55, 0.4, 1.0),
        "window": (0.85, 0.52, 0.22)}
WIN_EMIT = (0.95, 0.62, 0.3)
PANELLED = {"hull", "hull2", "bone", "stripe"}
REMAP_V1 = {"recess": "grille", "stripe": "hull2"}  # v1 parts' flat stickers read as vents now

# ---------------------------------------------------------------- state of the part being built
CUR = []      # objects (one closed shell each)
JOINTS = []   # (name, matrix)
PART_I = 0
BEV = 0.06    # bevel width for big shells
V1 = False


def write_png(arr, path):
    """8-bit PNG from a float array (h, w) or (h, w, 3), rows top to bottom."""
    a = (np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8)
    ct = 0 if a.ndim == 2 else 2
    h, w = a.shape[0], a.shape[1]
    a2 = a.reshape(h, -1)
    raw = b"".join(b"\x00" + a2[r].tobytes() for r in range(h))

    def chunk(t, data):
        c = struct.pack(">I", len(data)) + t + data
        return c + struct.pack(">I", zlib.crc32(t + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ct, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


# ---------------------------------------------------------------- geometry
def obj(name, bm, role, bevel=True):
    if V1:
        role = REMAP_V1.get(role, role)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel and BEV > 0 and len(bm.verts) > 4:
        lo = Vector((min(v.co.x for v in bm.verts), min(v.co.y for v in bm.verts), min(v.co.z for v in bm.verts)))
        hi = Vector((max(v.co.x for v in bm.verts), max(v.co.y for v in bm.verts), max(v.co.z for v in bm.verts)))
        m = min(hi - lo)
        if m > 0.1:
            w = min(BEV, m * 0.16)
            segs = 2 if m > 0.45 else 1
            edges = [e for e in bm.edges if e.is_manifold and e.calc_face_angle(0) > math.radians(38)]
            if edges:
                before = bm.copy()
                bmesh.ops.bevel(bm, geom=edges, offset=w, offset_type="OFFSET", segments=segs, profile=0.5,
                                affect="EDGES", clamp_overlap=True)
                bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
                if bm.calc_volume(signed=True) < 0:
                    bmesh.ops.reverse_faces(bm, faces=bm.faces)
                t = bm.copy()
                bmesh.ops.triangulate(t, faces=t.faces)
                t.normal_update()
                bad = inside_out(t, BVHTree.FromBMesh(t)) if any(e.is_boundary for e in t.edges) is False else 1
                t.free()
                if bad:
                    # the bevel folded this shell somewhere (tapered ends): keep it sharp instead
                    bm.free()
                    bm = before
                else:
                    before.free()
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = (not e.is_manifold) or e.calc_face_angle(0) < math.radians(36)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob["role"] = role
    CUR.append(ob)
    return ob


def loft(role, sections, name="loft", closed_loop=False, bevel=True):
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
    return obj(name, bm, role, bevel)


def V(*a):
    return Vector(a)


def rect(w, h, ch):
    ch = max(0.02, min(ch, w * 0.45, h * 0.45))
    a, b = w / 2, h / 2
    return [(a - ch, -b), (a, -b + ch), (a, b - ch), (a - ch, b), (-a + ch, b), (-a, b - ch), (-a, -b + ch), (-a + ch, -b)]


def coffin(w, h, _ch=0):
    """A battered hull section: flat top, broad shoulders, sloped flanks down to a narrow keel."""
    pts = [(0.17, -0.5), (0.43, -0.24), (0.5, 0.12), (0.47, 0.36), (0.38, 0.5)]
    pts = pts + [(-x, y) for x, y in reversed(pts)]
    return [(x * w, y * h) for x, y in pts]


def ellipse(w, h, n=16, k=1.0):
    """Superellipse section (k < 1 squarer, 1 an ellipse)."""
    out = []
    for i in range(n):
        a = 2 * math.pi * (i + 0.5) / n
        c, s = math.cos(a), math.sin(a)
        out.append((math.copysign(abs(c) ** k, c) * w / 2, math.copysign(abs(s) ** k, s) * h / 2))
    return out


def lens(w, h, n=12):
    """Pointed at both sides (a blade's section)."""
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n
        c, s = math.cos(a), math.sin(a)
        out.append((c * w / 2, math.copysign(abs(s) ** 0.75, s) * h / 2 * (1.0 - 0.35 * abs(c))))
    return out


def slab(role, origin, D, A, B, secs, name="slab", shape=rect, bevel=True):
    """Lofted solid along axis D from origin: secs = [(d, w, h, off_b, ch[, off_a])] in the plane (A wide, B tall)."""
    O, D, A, B = Vector(origin), Vector(D), Vector(A), Vector(B)
    rings = []
    for s in secs:
        d, w, h, ob, ch = s[:5]
        oa = s[5] if len(s) > 5 else 0.0
        c = O + D * d + B * ob + A * oa
        rings.append([c + A * x + B * y for x, y in shape(w, h, ch)])
    return loft(role, rings, name, bevel=bevel)


def sweep(role, centers, widths, heights, shape, up=V(0, 0, 1), name="sweep", bevel=False, ups=None):
    """Sections along a path of centres, each square to the path; A = across (path x up), B = up-ish."""
    rings = []
    n = len(centers)
    for i, c in enumerate(centers):
        t = (centers[min(i + 1, n - 1)] - centers[max(i - 1, 0)]).normalized()
        u = ups[i] if ups else up
        a = t.cross(u).normalized()
        b = a.cross(t).normalized()
        rings.append([c + a * x + b * y for x, y in shape(widths[i], heights[i])])
    return loft(role, rings, name, bevel=bevel)


def box(role, c, half, ch=0.04, name="box", bevel=True):
    c = Vector(c)
    return slab(role, c - V(0, half[1], 0), V(0, 1, 0), V(1, 0, 0), V(0, 0, 1),
                [(0, 2 * half[0], 2 * half[2], 0, ch), (2 * half[1], 2 * half[0], 2 * half[2], 0, ch)], name,
                bevel=bevel)


def obox(role, c, ax, ay, az, name="obox", bevel=True):
    """Box round centre c with half-axis vectors ax, ay, az (any directions)."""
    c, ax, ay, az = Vector(c), Vector(ax), Vector(ay), Vector(az)
    lo = [c - ax - ay - az, c + ax - ay - az, c + ax + ay - az, c - ax + ay - az]
    return loft(role, [lo, [p + 2 * az for p in lo]], name, bevel=bevel)


def frame(D, A=None):
    D = Vector(D).normalized()
    if A is None:
        A = V(0, 0, 1) if abs(D.z) < 0.9 else V(0, 1, 0)
    A = (Vector(A) - D * D.dot(A)).normalized()
    return D, A, D.cross(A)


def oprism(role, c, D, rings, seg=8, A=None, name="prism", bevel=True):
    D, A, B = frame(D, A)
    c = Vector(c)
    ph = math.pi / seg
    out = []
    for d, r in rings:
        out.append([c + D * d + (A * math.cos(ph + 2 * math.pi * i / seg) + B * math.sin(ph + 2 * math.pi * i / seg)) * r
                    for i in range(seg)])
    return loft(role, out, name, bevel=bevel)


def lathe(role, c, D, prof, seg=12, A=None, name="lathe"):
    D, A, B = frame(D, A)
    c = Vector(c)
    ph = math.pi / seg
    rings = []
    for i in range(seg):
        a = ph + 2 * math.pi * i / seg
        rd = A * math.cos(a) + B * math.sin(a)
        rings.append([c + rd * r + D * d for r, d in prof])
    return loft(role, rings, name, closed_loop=True, bevel=False)


def rod(role, a, b, w, name="rod"):
    a, b = Vector(a), Vector(b)
    return oprism(role, a, b - a, [(0, w / 2), ((b - a).length, w / 2)], seg=4, name=name, bevel=False)


def hood(c, along, up, out, length, height, depth=0.12):
    """A recessed lit band: a dark backing with tiny windows (painted in the bake), a heavy brow over it, a sill
    under it and jambs at its ends, so the light sits in a shadowed slot."""
    c, along, up, out = Vector(c), Vector(along).normalized(), Vector(up).normalized(), Vector(out).normalized()
    L, H = length / 2, height / 2
    obox("winband", c - out * 0.03, along * L, up * H, out * 0.05, "band", bevel=False)
    obox("hull2", c + up * (H + 0.05) + out * (depth * 0.5), along * (L + 0.06), up * 0.05, out * depth * 0.55, "brow",
         bevel=False)
    obox("hull2", c - up * (H + 0.03) + out * (depth * 0.3), along * (L + 0.04), up * 0.03, out * depth * 0.35, "sill",
         bevel=False)
    for s in (-1, 1):
        obox("hull2", c + along * s * (L + 0.03) + out * (depth * 0.4), along * 0.03, up * H, out * depth * 0.45,
             "jamb", bevel=False)


# ---------------------------------------------------------------- joints
PAD_R = {"S": 0.42, "M": 0.72, "L": 1.12}
PAD_UP = 0.06


def axes_matrix(pos, out, ref):
    """Empty matrix: local +Z = out, local -Y = ref (Godot's basis.y = out, basis.z = ref after the Y-up turn)."""
    out = Vector(out).normalized()
    ref = (Vector(ref) - out * out.dot(ref)).normalized()
    y = -ref
    x = y.cross(out)
    m = Matrix((x, y, out)).transposed().to_4x4()
    m.translation = Vector(pos)
    return m


def pad(size, pos, out, ref):
    """A plain cap on the hull: what an empty socket looks like; the child's collar covers it."""
    R = PAD_R[size]
    oprism("hull2", Vector(pos), out, [(-0.3, R), (PAD_UP - 0.015, R), (PAD_UP, R * 0.96)], A=ref, name="pad",
           bevel=False)


def sockets(part, rows):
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
            pad(s, V(-pos[0], pos[1], pos[2]), V(-out[0], out[1], out[2]), V(-ref[0], ref[1], ref[2]))


def plug(part, t, s, out, ref):
    JOINTS.append(("%s__plug_%s_%s" % (part, t, s), axes_matrix(V(0, 0, 0), out, ref)))
    inward = -Vector(out)
    R = PAD_R[s]
    oprism("steel", V(0, 0, 0), inward, [(-0.02, R * 1.16), (0.1, R * 1.16), (0.13, R * 1.08)], A=ref, name="collar",
           bevel=False)
    oprism("metal", V(0, 0, 0), inward, [(0.03, R * 1.2), (0.08, R * 1.2)], A=ref, name="collarband", bevel=False)
    oprism("dark", V(0, 0, 0), inward, [(0.11, R * 0.94), (0.3, R * 0.94)], A=ref, name="neck", bevel=False)


def point(part, kind, n, pos, out=(0, 1, 0), ref=(0, 0, 1)):
    JOINTS.append(("%s__%s_%d" % (part, kind, n), axes_matrix(pos, out, ref)))


def sym(fn):
    fn(1.0)
    fn(-1.0)


X, Y, Z = V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)
O = V(0, 0, 0)


# ---------------------------------------------------------------- v2 parts
def hull_spine():
    """A long monolithic keel, 10 m: a battered coffin section, a stepped dorsal ridge with a blade, long recessed
    window slots down both flanks, a ribbed grille under the keel, rounded engine sponsons low at the stern."""
    p = "hull_spine"
    plug(p, "body", "M", Y, Z)
    st = [(0.0, 1.75, 1.5, 0.0), (1.2, 2.3, 1.9, 0.05), (3.0, 2.5, 2.0, 0.05), (7.8, 2.5, 2.05, 0.05),
          (9.2, 2.2, 1.8, 0.0), (10.0, 1.9, 1.6, 0.0)]
    slab("hull", O, -Y, X, Z, [(d, w, h, zc, 0) for d, w, h, zc in st], "keel", shape=coffin)
    # prow brow: a heavy plate over the front, a sheer step down to the nose
    slab("bone", O, -Y, X, Z, [(0.25, 1.3, 0.22, 0.83, 0.06), (0.6, 1.75, 0.26, 0.98, 0.08), (1.9, 1.9, 0.26, 1.06, 0.08),
                                (2.2, 1.5, 0.2, 1.02, 0.06)], "brow")
    # dorsal ridge: two steps and a thin blade
    slab("hull2", O, -Y, X, Z, [(1.5, 1.0, 0.36, 1.18, 0.08), (2.0, 1.4, 0.38, 1.19, 0.1), (8.2, 1.4, 0.38, 1.19, 0.1),
                                 (8.7, 1.0, 0.3, 1.16, 0.08)], "ridge")
    slab("hull", O, -Y, X, Z, [(3.1, 0.6, 0.28, 1.5, 0.06), (3.4, 0.9, 0.3, 1.52, 0.08), (7.3, 0.9, 0.3, 1.52, 0.08),
                                (7.6, 0.6, 0.26, 1.5, 0.06)], "step")
    slab("hull2", O, -Y, X, Z, [(4.0, 0.16, 0.1, 1.72, 0.03), (4.6, 0.2, 0.7, 1.98, 0.04), (6.8, 0.2, 0.6, 1.95, 0.04),
                                 (7.2, 0.14, 0.12, 1.72, 0.03)], "blade")
    for d in (3.8, 4.4, 5.0, 5.6, 6.2, 6.8):
        box("metal", (0, -d, 1.69), (0.47, 0.05, 0.03), 0.015, "rib", bevel=False)
    # under the keel: a recessed grille the length of the hold
    box("grille", (0, -5.6, -1.02), (0.36, 2.1, 0.06), 0.02, "grille", bevel=False)
    for d in (3.4, 7.8):
        box("hull2", (0, -d, -1.04), (0.42, 0.12, 0.1), 0.03, "grillecap")

    def side(s):
        # flank window slots (the surface leans in above the shoulder; the slot sits just under it)
        for d0, d1 in ((1.5, 2.9), (4.7, 7.6)):
            hood((1.2 * s, -(d0 + d1) / 2, 0.1), Y, V(-0.12 * s, 0, 1), V(s, 0, 0.12), d1 - d0, 0.1)
        # stern sponsons: rounded pods with bronze bands, the small engines' places
        c = V(1.35 * s, 0, -0.45)
        slab("hull2", c, -Y, X, Z, [(5.6, 0.5, 0.45, 0, 0), (6.4, 0.95, 0.9, 0, 0), (9.6, 0.95, 0.9, 0, 0)], "sponson",
             shape=lambda w, h, _c: ellipse(w, h, 14, 0.8))
        for d in (7.0, 8.9):
            slab("metal", c, -Y, X, Z, [(d, 1.03, 0.98, 0, 0), (d + 0.12, 1.03, 0.98, 0, 0)], "band",
                 shape=lambda w, h, _c: ellipse(w, h, 14, 0.8), bevel=False)
        box("grille", (1.83 * s, -8.0, -0.45), (0.03, 0.6, 0.18), 0.01, "intake", bevel=False)
    sym(side)
    sockets(p, [
        ("cockpit", "M", 0, False, O, Y, Z), ("weapon", "M", 0, False, O, Y, Z),
        ("body", "M", 0, False, V(0, -10.0, 0), -Y, Z), ("engine", "M", 0, False, V(0, -10.0, 0), -Y, Z),
        ("engine", "S", 0, True, V(1.35, -9.6, -0.45), -Y, Z),
        ("wing", "M", 0, True, V(1.2, -3.8, -0.05), X, Z),
        ("weapon", "S", 0, False, V(0, -2.4, 1.38), Z, Y),
        ("cockpit", "S", 0, False, V(0, -8.1, 1.38), Z, Y),
        ("utility", "S", 0, False, V(0, -2.4, -0.93), -Z, Y),
    ])


def hull_wedge():
    """Now a crescent: a broad flattened crescent, horns reaching forward, round a central hub; two engine
    nacelles on its trailing edge. Smooth curves against the hub's sheer slab faces."""
    p = "hull_wedge"
    plug(p, "body", "M", Y, Z)
    st = [(0.0, 1.6, 1.3, 0.0), (0.8, 1.95, 1.5, 0.0), (4.4, 2.05, 1.55, 0.0), (5.2, 1.75, 1.35, 0.0)]
    slab("hull", O, -Y, X, Z, [(d, w, h, zc, 0) for d, w, h, zc in st], "hub", shape=coffin)
    slab("bone", O, -Y, X, Z, [(0.5, 1.0, 0.2, 0.72, 0.05), (1.0, 1.3, 0.22, 0.8, 0.06), (3.2, 1.3, 0.22, 0.8, 0.06),
                                (3.5, 1.0, 0.18, 0.78, 0.05)], "hubplate")
    # the crescent: an arc round (0, 1) radius 4, from -72 to 72 degrees, thick in the middle, thin at the horns
    R, cy, TH = 4.2, 1.0, 80.0
    cs, ws, hs = [], [], []
    n = 18
    for i in range(n + 1):
        t = -1.0 + 2.0 * i / n
        th = math.radians(TH * t)
        k = abs(t) ** 1.3
        cs.append(V(R * math.sin(th), cy - R * math.cos(th), -0.05 + 0.2 * k))
        ws.append(2.6 - 2.1 * k)
        hs.append(1.1 - 0.82 * k)
    sweep("hull", cs, ws, hs, lambda w, h: ellipse(w, h, 14, 0.85), name="crescent")
    # a thin bronze spine along its top, and the horn tips' crystals
    sweep("metal", [c + V(0, 0, h * 0.47) for c, h in zip(cs[2:-2], hs[2:-2])], [0.07] * (n - 3), [0.05] * (n - 3),
          lambda w, h: rect(w, h, 0.01), name="crest")
    for s in (-1, 1):
        th = math.radians(TH * s)
        tip = V(R * math.sin(th), cy - R * math.cos(th), 0.2)
        tang = V(math.cos(th) * s, math.sin(th) * s, 0).normalized()
        oprism("crystal", tip - tang * 0.05, tang, [(0, 0.09), (0.25, 0.02)], seg=6, name="tip", bevel=False)

    def side(s):
        # trailing-edge nacelles for the outer engines
        c = V(1.9 * s, 0, -0.05)
        slab("hull2", c, -Y, X, Z, [(2.5, 1.0, 1.0, 0, 0.2), (3.4, 1.25, 1.25, 0, 0.3), (4.6, 1.25, 1.25, 0, 0.3)],
             "nacelle")
        box("grille", (1.9 * s, -3.7, 0.63), (0.4, 0.55, 0.02), 0.01, "vent", bevel=False)
        # windows along the crescent's inner (forward) edge, in short hooded slots
        for deg in (24, 38, 52, 64):
            th = math.radians(deg * s)
            k = (deg / TH) ** 1.3
            rin = R - (2.6 - 2.1 * k) / 2
            cpos = V(rin * math.sin(th), cy - rin * math.cos(th), -0.05 + 0.2 * k)
            inward = V(-math.sin(th), math.cos(th), 0)
            along = V(math.cos(th), math.sin(th), 0)
            hood(cpos + inward * 0.02, along, Z, inward, 0.55, 0.07, 0.08)
    sym(side)
    box("grille", (0, -2.0, -0.8), (0.3, 0.9, 0.03), 0.01, "belly", bevel=False)
    sockets(p, [
        ("cockpit", "M", 0, False, O, Y, Z), ("weapon", "M", 0, False, O, Y, Z),
        ("body", "M", 0, False, V(0, -5.2, 0), -Y, Z), ("engine", "M", 0, False, V(0, -5.2, 0), -Y, Z),
        ("engine", "M", 1, True, V(1.9, -4.6, -0.05), -Y, Z),
        ("wing", "M", 0, True, V(2.52, -4.0, -0.05), X, Z),
        ("weapon", "S", 0, True, V(2.97, -1.97, 0.42), Z, Y),
        ("cockpit", "S", 0, False, V(0, -3.9, 0.78), Z, Y),
        ("utility", "S", 0, False, V(0, -1.2, -0.76), -Z, Y),
    ])


def engine_bell():
    """The large engine: a heavy drum held in four bronze yokes, its throat sunk deep inside, dark stator vanes
    across a glowing core."""
    p = "engine_bell"
    plug(p, "engine", "L", Y, Z)
    # the drum is a thick ring (its mouth open), closed behind the core by a solid back
    lathe("hull", O, -Y, [(1.2, 0.1), (1.32, 0.35), (1.38, 2.3), (1.3, 2.65), (1.12, 2.65), (1.1, 1.45)], seg=16,
          name="drum")
    oprism("hull2", O, -Y, [(0.1, 1.12), (1.47, 1.12)], seg=16, name="back", bevel=False)
    oprism("dark", O, -Y, [(1.05, 1.395), (1.15, 1.395)], seg=16, name="groove", bevel=False)
    oprism("dark", O, -Y, [(1.75, 1.405), (1.85, 1.405)], seg=16, name="groove", bevel=False)
    for k in range(4):
        a = k * math.pi / 2
        d = V(math.cos(a), 0, math.sin(a))
        t = V(-math.sin(a), 0, math.cos(a))
        slab("metal", d * 1.42, -Y, t, d, [(0.3, 0.42, 0.34, 0, 0.06), (2.4, 0.42, 0.34, 0, 0.06),
                                            (2.75, 0.32, 0.2, -0.05, 0.05)], "yoke")
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        d = V(math.cos(a), 0, math.sin(a))
        obox("grille", d * 1.36 + V(0, -0.65, 0), d.cross(Y) * 0.16, Y * 0.18, d * 0.03, "vent", bevel=False)
    # the throat: a thick lip turning in, then down to the core
    lathe("steel", O, -Y, [(1.28, 2.6), (1.3, 2.9), (1.0, 2.95), (0.86, 1.55)], seg=16, name="throat")
    oprism("glow", O, -Y, [(1.5, 0.9), (1.6, 0.9)], seg=16, name="core", bevel=False)
    oprism("dark", O, -Y, [(1.45, 0.26), (2.3, 0.2), (2.9, 0.05)], seg=8, name="spike", bevel=False)
    for k in range(6):
        a = k * math.pi / 3
        d = V(math.cos(a), 0, math.sin(a))
        obox("dark", d * 0.58 + V(0, -2.15, 0), d * 0.34, Y * 0.42, d.cross(Y) * 0.035, "vane", bevel=False)
    point(p, "glow", 0, V(0, -2.7, 0), -Y, Z)


def weapon_lance():
    """Spinal weapon: a massive breech, then two long tapering prongs bound by bronze yokes, a violet charge
    running between them to a crystal at the tips."""
    p = "weapon_lance"
    plug(p, "weapon", "M", -Y, Z)
    slab("hull2", O, Y, X, Z, [(0.05, 1.35, 1.2, 0, 0), (1.1, 1.45, 1.25, 0.02, 0), (1.7, 1.0, 0.9, 0.02, 0)], "breech",
         shape=coffin)

    def prong(s):
        cs = [V(0.27 * s, 1.4 + 1.0 * i, 0.0) for i in range(6)]
        cs[-1] = V(0.17 * s, 6.3, 0.0)
        sweep("hull", cs, [0.3, 0.3, 0.28, 0.25, 0.2, 0.06], [0.62, 0.6, 0.56, 0.48, 0.36, 0.08],
              lambda w, h: ellipse(w, h, 10, 0.6), name="prong")
        hood((0.69 * s, 0.75, 0.15), Y, Z, V(s, 0, 0), 0.75, 0.06, 0.07)
        box("grille", (0.71 * s, 0.75, -0.25), (0.02, 0.4, 0.12), 0.01, "vent", bevel=False)
    sym(prong)
    for d in (2.5, 3.7, 4.9):
        w = 0.98 - 0.07 * (d - 2.5)
        box("metal", (0, d, 0.0), (w / 2, 0.11, 0.38 - 0.03 * (d - 2.5)), 0.03, "yoke")
    oprism("crystal", V(0, 1.6, 0), Y, [(0, 0.07), (4.4, 0.05)], seg=6, name="charge", bevel=False)
    oprism("crystal", V(0, 6.05, 0), Y, [(-0.2, 0.02), (0, 0.13), (0.25, 0.02)], seg=6, name="node", bevel=False)
    slab("hull2", O, Y, X, Z, [(0.4, 0.16, 0.2, -0.65, 0.03), (1.4, 0.16, 0.36, -0.75, 0.04), (2.6, 0.08, 0.1, -0.5, 0.02)],
         "keelfin")
    point(p, "muzzle", 0, V(0, 6.4, 0), Y, Z)


def cockpit_visor():
    """The head: a sculpted brow block over a recessed band of tiny windows all round its face, a curved jaw under,
    two tusks reaching forward below."""
    p = "cockpit_visor"
    plug(p, "cockpit", "M", -Y, Z)
    # (d, width, jaw bottom, band bottom, band top, cap top)
    st = [(0.0, 1.55, -0.62, 0.12, 0.3, 0.68), (0.9, 1.75, -0.66, 0.14, 0.32, 0.74), (2.0, 1.55, -0.5, 0.15, 0.31, 0.68),
          (2.8, 1.05, -0.3, 0.13, 0.27, 0.52), (3.15, 0.6, -0.12, 0.12, 0.24, 0.38)]
    slab("hull", O, Y, X, Z, [(d, w, bb - jb, (bb + jb) / 2, 0.18) for d, w, jb, bb, bt, ct in st], "jaw")
    slab("winband", O, Y, X, Z, [(d, w * 0.92, bt - bb + 0.04, (bb + bt) / 2, 0.12) for d, w, jb, bb, bt, ct in st[:-1]] +
         [(3.05, 0.5, 0.14, 0.18, 0.05)], "band", bevel=False)
    cap = [(d, w * 1.04, ct - bt, (ct + bt) / 2, 0.14) for d, w, jb, bb, bt, ct in st]
    cap.append((3.45, 0.42, 0.1, 0.3, 0.04))
    slab("bone", O, Y, X, Z, cap, "cap")
    slab("hull2", O, Y, X, Z, [(0.4, 0.7, 0.14, 0.76, 0.04), (0.9, 0.9, 0.16, 0.8, 0.05), (2.4, 0.5, 0.12, 0.62, 0.04)],
         "crown")
    slab("metal", O, Y, X, Z, [(0.3, 1.82, 1.42, 0.03, 0.22), (0.45, 1.82, 1.42, 0.03, 0.22)], "clamp", bevel=False)

    def tusk(s):
        cs = [V(0.5 * s, 0.6, -0.6), V(0.52 * s, 1.5, -0.68), V(0.46 * s, 2.5, -0.62), V(0.36 * s, 3.4, -0.45),
              V(0.3 * s, 3.9, -0.3)]
        sweep("hull2", cs, [0.28, 0.26, 0.22, 0.15, 0.04], [0.34, 0.3, 0.24, 0.16, 0.04],
              lambda w, h: ellipse(w, h, 10, 0.8), name="tusk")
        box("metal", (0.5 * s, 2.0, -0.66), (0.16, 0.07, 0.17), 0.03, "band", bevel=False)
    sym(tusk)


def fin_blade():
    """A sickle vane (right side; the left is its mirror): from a heavy root it sweeps out, back and down to a point,
    a bronze spine along its back."""
    p = "fin_blade"
    plug(p, "wing", "M", -X, Z)
    slab("hull2", O, X, Y, Z, [(0.05, 1.55, 1.0, 0, 0.2), (0.55, 1.6, 1.05, 0, 0.24), (0.9, 1.3, 0.8, -0.03, 0.2)],
         "root", shape=lambda w, h, c: rect(w, h, c))
    cs, ws, hs = [], [], []
    n = 12
    for i in range(n + 1):
        t = i / n
        cs.append(V(0.6 + 3.6 * t, -0.25 - 2.3 * t * t, -0.05 - 0.55 * t ** 3))
        ws.append(1.25 * (1 - t) ** 0.8 + 0.04)
        hs.append(0.42 * (1 - t) ** 0.9 + 0.03)
    sweep("hull", cs, ws, hs, lens, name="sickle")
    sweep("metal", [c + V(0, 0, h * 0.48) for c, h in zip(cs[1:-2], hs[1:-2])], [0.06] * (n - 2), [0.05] * (n - 2),
          lambda w, h: rect(w, h, 0.01), name="spine")
    for x in (0.25, 0.45, 0.65):
        box("metal", (x, 0.0, 0.0), (0.035, 0.82, 0.54), 0.02, "rib", bevel=False)
    hood((0.55, -0.82, 0.12), X, Z, V(0, -1, 0), 0.3, 0.06, 0.07)
    # the tip socket sits on the sickle's back about halfway out
    t = 0.5
    c = V(0.6 + 3.6 * t, -0.25 - 2.3 * t * t, -0.05 - 0.55 * t ** 3)
    h = 0.42 * (1 - t) ** 0.9 + 0.03
    sockets(p, [("weapon", "S", 0, False, c + V(0, 0, h * 0.5 - 0.02), Z, Y)])


# ---------------------------------------------------------------- v1 shapes kept for now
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
        ("engine", "S", 0, True, V(1.75, -6.0, 1.1), -Y, Z), ("engine", "S", 1, True, V(1.75, -6.0, -1.1), -Y, Z),
        ("wing", "M", 0, True, V(2.27, -3.0, 0.3), X, Z),
        ("utility", "S", 0, True, V(2.29, -4.6, -0.8), X, Y),
        ("weapon", "S", 0, True, V(1.45, -3.4, 1.7), Z, Y),
        ("cockpit", "S", 0, False, V(0, -2.2, 2.3), Z, Y),
    ])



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
V1_PARTS = {"hull_block", "engine_twin", "engine_pod", "weapon_turret", "weapon_rack", "cockpit_spire", "pod_sensor"}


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
    bm.free()
    if signed_volume(me) < 0:
        for poly in me.polygons:
            poly.flip()
        me.update()
    return open_edges


def shell_tree(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    return bm, BVHTree.FromBMesh(bm)


def inside_out(bm, tree):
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
    return bad


def inside(tree, p):
    votes = 0
    for way in (Vector((0.31, 0.87, 0.38)).normalized(), Vector((-0.6, 0.2, 0.77)).normalized()):
        at, hits = p, 0
        while hits < 40:
            h = tree.ray_cast(at, way)
            if h[0] is None:
                break
            hits += 1
            at = h[0] + way * 1e-4
        votes += hits % 2
    return votes == 2


def voxelise(name, trees, boxes):
    """The part's solid as a 0.2 m grid in Godot axes (x, y = Blender z, z = -Blender y)."""
    lo = Vector((min(b[0].x for b in boxes), min(b[0].y for b in boxes), min(b[0].z for b in boxes)))
    hi = Vector((max(b[1].x for b in boxes), max(b[1].y for b in boxes), max(b[1].z for b in boxes)))
    glo = Vector((lo.x, lo.z, -hi.y))
    ghi = Vector((hi.x, hi.z, -lo.y))
    dims = [max(1, int(math.ceil((ghi[i] - glo[i]) / VOX))) for i in range(3)]
    bits = bytearray((dims[0] * dims[1] * dims[2] + 7) // 8)
    count = 0
    for tree, (blo, bhi) in zip(trees, boxes):
        gl = (blo.x, blo.z, -bhi.y)
        gh = (bhi.x, bhi.z, -blo.y)
        r = [range(max(0, int((gl[i] - glo[i]) / VOX)), min(dims[i], int((gh[i] - glo[i]) / VOX) + 1)) for i in range(3)]
        for iz in r[2]:
            for iy in r[1]:
                for ix in r[0]:
                    k = ix + dims[0] * (iy + dims[1] * iz)
                    if bits[k >> 3] & (1 << (k & 7)):
                        continue
                    g = (glo.x + (ix + 0.5) * VOX, glo.y + (iy + 0.5) * VOX, glo.z + (iz + 0.5) * VOX)
                    b = Vector((g[0], -g[2], g[1]))
                    if inside(tree, b):
                        bits[k >> 3] |= 1 << (k & 7)
                        count += 1
    with open(os.path.join(OUT, name + ".vox.json"), "w") as f:
        json.dump({"cell": VOX, "origin": [glo.x, glo.y, glo.z], "dims": dims,
                   "bits": base64.b64encode(bytes(bits)).decode()}, f)
    return count


# ---------------------------------------------------------------- build one part
def build_part(i, fn):
    global CUR, JOINTS, V1
    CUR, JOINTS = [], []
    global BEV
    V1 = fn.__name__ in V1_PARTS
    BEV = 0.0 if V1 else 0.06
    name = fn.__name__
    fn()
    open_total, bad_total = 0, 0
    trees, boxes, keep = [], [], []
    for ob in CUR:
        open_total += fix_shell(ob)
        bm, tree = shell_tree(ob)
        b = inside_out(bm, tree)
        if b:
            print("INSIDE OUT %s %s faces %d" % (name, ob.name, b))
        bad_total += b
        cs = [v.co for v in bm.verts]
        boxes.append((Vector((min(c.x for c in cs), min(c.y for c in cs), min(c.z for c in cs))),
                      Vector((max(c.x for c in cs), max(c.y for c in cs), max(c.z for c in cs)))))
        trees.append(tree)
        keep.append(bm)
        me = ob.data
        ri = float(ROLE_LIST.index(ob["role"]))
        a = me.attributes.new("role", "FLOAT", "FACE")
        for k in range(len(me.polygons)):
            a.data[k].value = ri / 32.0
        a2 = me.attributes.new("part", "FLOAT", "FACE")
        for k in range(len(me.polygons)):
            a2.data[k].value = float(i)
    vox = voxelise(name, trees, boxes)
    for bm in keep:
        bm.free()
    bpy.ops.object.select_all(action="DESELECT")
    for ob in CUR:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = CUR[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    ob.data.name = name
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    d = ob.dimensions
    print("PART %-14s tris %5d  %.1f x %.1f x %.1f m  shells %d open edges %d inside-out faces %d  joints %d  vox %d" % (
        name, tris, d.x, d.y, d.z, len(CUR), open_total, bad_total, len(JOINTS), vox))
    ob.data.transform(Matrix.Translation(V(i * SPREAD, 0, 0)))
    return ob, list(JOINTS), tris, bad_total + (1 if open_total else 0)


# ---------------------------------------------------------------- bake the atlas
def bake(ob):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 16
    if sc.world is None:
        sc.world = bpy.data.worlds.new("w")
    sc.world.light_settings.distance = 1.2
    me = ob.data
    mat = bpy.data.materials.new("bake")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.inputs["Radius"].default_value = 0.035
    bev.samples = 8
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs["Normal"], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    attr = nt.nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "role"
    attr.attribute_type = "GEOMETRY"
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    img_node = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = img_node
    me.materials.clear()
    me.materials.append(mat)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    res = {}

    def run(key, kind, src=None):
        im = bpy.data.images.new("bake_" + key, ATLAS, ATLAS, float_buffer=True, alpha=True)
        im.generated_color = (0, 0, 0, 0)
        img_node.image = im
        for l in list(em.inputs["Color"].links):
            nt.links.remove(l)
        if src is not None:
            nt.links.new(src, em.inputs["Color"])
        bpy.ops.object.bake(type=kind, margin=4, margin_type="EXTEND", use_clear=True)
        res[key] = np.array(im.pixels[:], np.float32).reshape(ATLAS, ATLAS, 4)
        print("BAKED", key)

    run("pos", "EMIT", geo.outputs["Position"])
    run("nrm", "EMIT", geo.outputs["Normal"])
    run("edge", "EMIT", dot.outputs["Value"])
    run("role", "EMIT", attr.outputs["Fac"])
    sc.cycles.samples = 32
    run("ao", "AO")
    me.materials.clear()
    return res


def vnoise(x, y, seed=0.0):
    xi, yi = np.floor(x), np.floor(y)
    xf, yf = x - xi, y - yi

    def h(i, j):
        v = np.sin(i * 127.1 + j * 311.7 + seed * 74.7) * 43758.5453
        return v - np.floor(v)

    u, v = xf * xf * (3 - 2 * xf), yf * yf * (3 - 2 * yf)
    a, b, c, d = h(xi, yi), h(xi + 1, yi), h(xi, yi + 1), h(xi + 1, yi + 1)
    return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v


def hash2(a, b):
    v = np.sin(a * 12.9898 + b * 78.233) * 43758.5453
    return v - np.floor(v)


def compose(res):
    pos, nrm = res["pos"][..., :3], res["nrm"][..., :3]
    valid = res["pos"][..., 3] > 0.5
    role = np.clip(np.rint(res["role"][..., 0] * 32.0).astype(int), 0, len(ROLE_LIST) - 1)
    ao = np.clip(res["ao"][..., 0], 0, 1)
    edge = np.clip((1.0 - res["edge"][..., 0]) * 4.0, 0, 1)
    n = nrm / (np.linalg.norm(nrm, axis=2, keepdims=True) + 1e-6)
    ax = np.argmax(np.abs(n), axis=2)
    x, y, z = pos[..., 0], pos[..., 1], pos[..., 2]
    ua = np.where(ax == 0, y, x)
    vb = np.where(ax == 2, y, z)
    # plates: courses 0.55 m, plates 1.3 m staggered; a fine sub-line in some plates
    course = np.floor(vb / 0.55)
    uu = ua / 1.3 + 0.5 * (course % 2)
    fu, fv = np.abs(uu - np.round(uu)) * 1.3, np.abs(vb / 0.55 - np.round(vb / 0.55)) * 0.55
    seam = np.clip(1.0 - np.minimum(fu, fv) / 0.014, 0, 1)
    pid = np.floor(uu) * 13.1 + course * 7.3 + ax * 3.7
    tone = hash2(pid, 1.7)
    sub = np.abs(ua / 0.26 - np.round(ua / 0.26)) * 0.26
    subl = np.clip(1.0 - sub / 0.008, 0, 1) * (tone > 0.62)
    wallish = np.clip((0.8 - np.abs(n[..., 2])) / 0.4, 0, 1)
    horiz = np.where(ax == 0, y, np.where(ax == 1, x, x + y))
    streak = vnoise(horiz * 2.2, z * 0.25, 1.0) * 0.6 + vnoise(horiz * 7.0, z * 0.6, 2.0) * 0.4
    streak = np.clip((streak - 0.5) * 2.4, 0, 1)
    grain = vnoise(ua * 14.0, vb * 14.0, 5.0) * 0.6 + vnoise(ua * 40.0, vb * 40.0, 6.0) * 0.4
    mott = vnoise(x * 1.3 + z, y * 1.3, 3.0)
    wear = np.clip(edge * (0.5 + vnoise(ua * 6.0, vb * 6.0, 9.0)), 0, 1)
    base = np.zeros(pos.shape, np.float32)
    emit = np.zeros(pos.shape, np.float32)
    for i, r in enumerate(ROLE_LIST):
        m = role == i
        base[m] = ALBEDO[r]
        if r in EMIT:
            emit[m] = EMIT[r]
    pan = np.isin(role, [ROLE_LIST.index(r) for r in PANELLED])
    occ = 0.38 + 0.62 * np.power(ao, 0.85)
    k = occ.copy()
    k *= np.where(pan, (1.0 - 0.42 * seam) * (1.0 - 0.18 * subl) * (0.93 + 0.1 * tone) * (1.0 - 0.18 * streak * wallish)
                  * (0.94 + 0.08 * mott), 1.0)
    k *= 0.95 + 0.08 * grain
    k *= 1.0 + 0.22 * wear * np.where(pan | (role == ROLE_LIST.index("metal")), 1.0, 0.3)
    alb = base * k[..., None]
    # grilles: fine dark lines
    g = role == ROLE_LIST.index("grille")
    lines = (np.abs(ua / 0.07 - np.round(ua / 0.07)) < 0.22).astype(np.float32)
    alb[g] *= (0.45 + 0.75 * (1 - lines[g]))[:, None]
    # tiny windows on the dark bands: 0.16 m apart, some unlit
    wb = role == ROLE_LIST.index("winband")
    cu, cv = ua / 0.16, vb / 0.09
    fu2, fv2 = cu - np.floor(cu), cv - np.floor(cv)
    lit = (fu2 > 0.25) & (fu2 < 0.68) & (fv2 > 0.28) & (fv2 < 0.72) & (hash2(np.floor(cu), np.floor(cv) + 3.0) > 0.22)
    win = wb & lit
    emit[win] = WIN_EMIT
    alb[win] = (0.9, 0.7, 0.45)
    # glowing roles keep their glow brighter toward the middle of their face, not flat
    gl = np.isin(role, [ROLE_LIST.index(r) for r in ("glow", "crystal", "window")])
    emit[gl] *= (0.75 + 0.35 * ao[gl])[:, None]
    # grow islands into empty texels so mipmaps don't bleed black at seams
    w = valid.astype(np.float32)
    for _ in range(16):
        if w.min() > 0:
            break
        s1 = np.zeros_like(alb)
        s2 = np.zeros_like(emit)
        c = np.zeros_like(w)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ww = np.roll(np.roll(w, dy, 0), dx, 1)
            s1 += np.roll(np.roll(alb * w[..., None], dy, 0), dx, 1)
            s2 += np.roll(np.roll(emit * w[..., None], dy, 0), dx, 1)
            c += ww
        grow = (w == 0) & (c > 0)
        alb = np.where(grow[..., None], s1 / np.maximum(c, 1e-6)[..., None], alb)
        emit = np.where(grow[..., None], s2 / np.maximum(c, 1e-6)[..., None], emit)
        w = np.where(grow, 1.0, w)
    return np.clip(alb, 0, 1), np.clip(emit, 0, 1)


# ---------------------------------------------------------------- export
def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(ART, exist_ok=True)
    built = []
    problems = 0
    for i, fn in enumerate(PARTS):
        ob, joints, tris, bad = build_part(i, fn)
        built.append((fn.__name__, ob, joints, i))
        problems += bad
    # one atlas for everything: join, unwrap, bake, paint
    bpy.ops.object.select_all(action="DESELECT")
    for _, ob, _, _ in built:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = built[0][1]
    bpy.ops.object.join()
    allob = bpy.context.active_object
    allob.name = "atlas"
    me = allob.data
    for l in list(me.uv_layers):
        me.uv_layers.remove(l)
    me.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.0025, area_weight=0.0, correct_aspect=True,
                             scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    res = bake(allob)
    alb, emi = compose(res)
    write_png(alb[::-1], os.path.join(OUT, "parts_albedo.png"))
    write_png(emi[::-1], os.path.join(OUT, "parts_emit.png"))
    print("ATLAS written")
    # split back into parts and export each with its joints
    for name, _, joints, i in built:
        cp = allob.copy()
        cp.data = allob.data.copy()
        bpy.context.scene.collection.objects.link(cp)
        bm = bmesh.new()
        bm.from_mesh(cp.data)
        lay = bm.faces.layers.float.get("part")
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if int(round(f[lay])) != i], context="FACES")
        bm.to_mesh(cp.data)
        bm.free()
        cp.data.transform(Matrix.Translation(V(-i * SPREAD, 0, 0)))
        for a in ("role", "part"):
            if a in cp.data.attributes:
                cp.data.attributes.remove(cp.data.attributes[a])
        cp.name = name
        cp.data.name = name
        empties = []
        for jn, m in joints:
            e = bpy.data.objects.new(jn, None)
            e.empty_display_type = "ARROWS"
            e.empty_display_size = 0.4
            bpy.context.scene.collection.objects.link(e)
            e.matrix_world = m
            e.parent = cp
            empties.append(e)
        bpy.ops.object.select_all(action="DESELECT")
        cp.select_set(True)
        for e in empties:
            e.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_apply=True,
                                  export_yup=True, export_materials="NONE", export_extras=False)
        cp.location.x = (i % 5) * 8.0
        cp.location.y = -(i // 5) * 12.0
    bpy.data.objects.remove(allob)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "parts.blend"))
    print("PARTS DONE %d built, problems %d" % (len(built), problems))


main()
