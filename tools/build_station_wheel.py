# The wheel stations, v3 (the user, 2026-12-23, of the block-outs: "Statuons good, but single and double wheel"; before
# that: "we need something that the players will instantly recognize as the station even when moving territory").
# Replaces build_capital_station.py (v2, a harbour wall the user read as a sandcastle; retired, kept).
#
# ONE family everyone knows at a glance: a thick ring round a spindle, three massive spokes, a docking bay in the
# spindle's front end. The single wheel for most systems' stations and the waystations; the double (a second, smaller
# wheel behind, turning the other way) for the great stations. Whoever holds the system dresses it: the dress takes
# whole ring segments, the docking head and a crown on the spindle's back, about a third of the look, and the ring's
# own plating carries the side's colour (its palette).
#
# Out (assets/models/stations/wheel/):
# - wheel_parts.glb: the shared meshes, each at its own origin on the axis: Ring (segments, collars, three spokes, the
#   hub drum; it turns), RingBeacons, Spindle, SpindleLong (the double's), Head (the docking bay; still), HeadBeacons;
#   and empties placing them: S_Ring, S_Spindle, S_Head, S_Seat (single), D_RingA, D_RingB (scaled 0.68: its rim inside the front ring's bore, so it shows through it from the front), D_Spindle,
#   D_Head, D_Seat (double). StationWheel (scripts/station_wheel.gd) builds a station from them.
# - wheel_dress_<side>.glb for ossuren, vael, karst, nacre, corith, neutral: DressRing (on each ring), DressHead (on the
#   head), DressCrown (at the seat). Only the dress a station wears is loaded.
# - wheel_detail.png: one 512 px tiling greyscale plating map (seams, plate tones, streaks, grain), laid on by the
#   material's detail layer in local triplanar, so no second UV set and no per-model bake.
# Colour: UV1 samples ONE texel of a role's swatch of the side's palette (assets/models/stations/palettes, as the
# stations before), so a side is a palette swap on one shared material setup.
# Axes: built with the wheel's axis along Blender Z and the bay at +Z, then turned so the axis runs along Blender +Y
# (Godot -Z: the bay faces the game's forward). The single is 30 m across (ring radius 15, Lanes.STATION_R).
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P tools/build_station_wheel.py [-- --look <dir>]
import bpy, bmesh, math, os, struct, sys, zlib, json
import numpy as np
from mathutils import Vector, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "stations", "wheel")
PAL = os.path.join(ROOT, "assets", "models", "stations", "palettes")
ART = os.path.join(ROOT, "art", "stations", "wheel")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
LOOK = ARGS[ARGS.index("--look") + 1] if "--look" in ARGS else None
TEX, GRID = 64, 4      # the wheel's own palettes: 16 px flat swatches (wheel/pal_<side>.png and _emit)
SW = TEX // GRID
ROLES = ["base", "base2", "accent", "trim", "dark", "glow", "window", "ground", "special"]
DEG = math.pi / 180
SIDES = ["ossuren", "vael", "karst", "nacre", "corith", "neutral"]

# the layout (build frame: axis Z, bay toward +Z)
R_OUT, R_IN, HALF_W = 15.0, 10.6, 2.0
SEGS = 24
SPOKES = [90 * DEG, 210 * DEG, 330 * DEG]     # one straight up
CLAIM = [30 * DEG, 150 * DEG, 270 * DEG]      # the dress's ring arcs, between the spokes
CLAIM_HALF = 16 * DEG
HUB_R = 4.8
SPIN_R = 2.1
SINGLE = {"ring": [(0.0, 1.0)], "spindle": (-9.0, 5.0), "head": 5.0, "seat": -9.6}
DOUBLE = {"ring": [(4.2, 1.0), (-6.4, 0.68)], "spindle": (-13.4, 8.6), "head": 8.6, "seat": -14.0}

_parts = []  # (object, role, closed, wanted normal or None)


# ---------------------------------------------------------------- the palettes
# The coordinator (2026-12-23, of the first wheels: "bright plastic toys next to the approved ships"): the body is the
# ships' sand-worn, darker, muted plating on every side; the side's deep colour (base2) on about a quarter of it
# (spokes, band, cheeks, dress); accent the side's own material (bone, glass, shell...). Linear-ish sRGB values.
# The coordinator (second pass): "nearly the same dark brown wheel" across the sides, so the body itself shifts per
# side, still worn and muted; the deep colour (base2) over about a third (slabs, spokes, bow); windows in its light.
PALETTES = {
    #   base (body)          base2 (deep)          accent                trim                  glow                special              window
    "ossuren": ((0.52, 0.47, 0.37), (0.44, 0.31, 0.11), (0.74, 0.68, 0.55), (0.3, 0.23, 0.13), (1.0, 0.74, 0.32), (0.42, 0.38, 0.3), (1.0, 0.83, 0.5)),
    "vael": ((0.29, 0.33, 0.39), (0.08, 0.15, 0.4), (0.25, 0.42, 0.7), (0.2, 0.22, 0.26), (0.4, 0.65, 1.0), (0.3, 0.32, 0.36), (0.62, 0.8, 1.0)),
    "karst": ((0.15, 0.14, 0.15), (0.3, 0.05, 0.06), (0.22, 0.2, 0.2), (0.09, 0.08, 0.09), (1.0, 0.16, 0.08), (0.2, 0.18, 0.18), (1.0, 0.45, 0.22)),
    "nacre": ((0.37, 0.33, 0.41), (0.3, 0.15, 0.38), (0.74, 0.7, 0.75), (0.25, 0.21, 0.28), (0.8, 0.5, 1.0), (0.33, 0.3, 0.36), (0.86, 0.72, 1.0)),
    "corith": ((0.5, 0.47, 0.41), (0.55, 0.42, 0.17), (0.66, 0.62, 0.54), (0.5, 0.38, 0.15), (1.0, 0.9, 0.62), (0.4, 0.38, 0.34), (1.0, 0.9, 0.65)),
    "neutral": ((0.26, 0.22, 0.18), (0.32, 0.26, 0.2), (0.4, 0.36, 0.31), (0.2, 0.17, 0.14), (1.0, 0.7, 0.35), (0.25, 0.23, 0.21), (1.0, 0.8, 0.5)),
}

def write_png_rgb(arr, path):
    a = (np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w, _ = a.shape
    raw = b"".join(b"\x00" + a[r].tobytes() for r in range(h))

    def chunk(t, data):
        c = struct.pack(">I", len(data)) + t + data
        return c + struct.pack(">I", zlib.crc32(t + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def write_palettes():
    for side, (base, base2, accent, trim, glow, special, window) in PALETTES.items():
        col = {"base": base, "base2": base2, "accent": accent, "trim": trim, "dark": (0.05, 0.045, 0.04),
               "glow": glow, "window": window, "ground": base, "special": special}
        img = np.zeros((TEX, TEX, 3), np.float32)
        emit = np.zeros((TEX, TEX, 3), np.float32)
        for i, r in enumerate(ROLES):
            sx, sy = i % GRID, i // GRID
            img[sy * SW:(sy + 1) * SW, sx * SW:(sx + 1) * SW] = col[r]
            if r in ("glow", "window"):
                emit[sy * SW:(sy + 1) * SW, sx * SW:(sx + 1) * SW] = col[r]
        write_png_rgb(img, os.path.join(OUT, "pal_%s.png" % side))
        write_png_rgb(emit, os.path.join(OUT, "pal_%s_emit.png" % side))


def role_uv(role):
    idx = ROLES.index(role)
    sx, sy = idx % GRID, idx // GRID
    return ((sx * SW + SW / 2) / TEX, 1.0 - (sy * SW + SW / 2) / TEX)


# ---------------------------------------------------------------- geometry (build frame)

def obj(name, bm, role, closed=True, normal=None):
    me = bpy.data.meshes.new(name)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    _parts.append((ob, role, closed, normal))
    return ob


def loft(role, sections, name="loft", cap=True):
    """Closed solid through point rings (same count each, in order), capped at both ends."""
    bm = bmesh.new()
    rings = [[bm.verts.new(p) for p in s] for s in sections]
    n = len(sections[0])
    for a, b in zip(rings, rings[1:]):
        for j in range(n):
            k = (j + 1) % n
            bm.faces.new((a[j], a[k], b[k], b[j]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return obj(name, bm, role)


def P(r, z, a):
    return Vector((r * math.cos(a), r * math.sin(a), z))


def arc(role, sec, a0, a1, steps, name="arc"):
    """Section [(r, z)...] swept round the axis from angle a0 to a1 in straight facets."""
    return loft(role, [[P(r, z, a0 + (a1 - a0) * i / steps) for r, z in sec] for i in range(steps + 1)], name)


def obox(role, c, ax, ay, az, name="box"):
    c, ax, ay, az = Vector(c), Vector(ax), Vector(ay), Vector(az)
    lo = [c - ax - ay - az, c + ax - ay - az, c + ax + ay - az, c - ax + ay - az]
    return loft(role, [lo, [p + 2 * az for p in lo]], name)


def box(role, lo, hi, name="box"):
    lo, hi = Vector(lo), Vector(hi)
    c, h = (lo + hi) / 2, (hi - lo) / 2
    return obox(role, c, (h.x, 0, 0), (0, h.y, 0), (0, 0, h.z), name)


def prism(role, c, r, z0, z1, seg=8, r1=None, phase=0.0, name="prism"):
    r1 = r if r1 is None else r1
    s0 = [Vector((c[0] + r * math.cos(2 * math.pi * i / seg + phase), c[1] + r * math.sin(2 * math.pi * i / seg + phase), z0)) for i in range(seg)]
    s1 = [Vector((c[0] + r1 * math.cos(2 * math.pi * i / seg + phase), c[1] + r1 * math.sin(2 * math.pi * i / seg + phase), z1)) for i in range(seg)]
    return loft(role, [s0, s1], name)


def rod(role, a, b, w, h=None, name="rod", up=None):
    """A rod w wide (and h deep) from a to b."""
    h = w if h is None else h
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    ref = Vector(up) if up is not None else Vector((0, 0, 1))
    side = d.cross(ref)
    if side.length < 1e-3:
        side = d.cross(Vector((1, 0, 0)))
    side.normalize()
    upv = side.cross(d).normalized()
    s0 = [a + side * x * w / 2 + upv * y * h / 2 for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    return loft(role, [s0, [p + (b - a) for p in s0]], name)


def tube(role, pts, widths, across, name="tube", sides=8):
    """A smooth closed tube along pts, widths[i] across at each, its sections square to the path; across is a
    vector roughly across the path (fixes the sections' turn)."""
    secs = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = Vector(across).cross(d).normalized()
        v = d.cross(u).normalized()
        r = widths[i] / 2
        secs.append([Vector(p) + (u * math.cos(t) + v * math.sin(t)) * r for t in [2 * math.pi * k / sides for k in range(sides)]])
    return loft(role, secs, name)


def chain(role, pts, w, h=None, up=None, name="chain"):
    for a, b in zip(pts, pts[1:]):
        d = (Vector(b) - Vector(a))
        rod(role, Vector(a) - d.normalized() * w * 0.3, Vector(b) + d.normalized() * w * 0.3, w, h, name, up)


def spike(role, base, tip, r, seg=4, name="spike"):
    """A tapering point from a base disc of radius r to a tip."""
    base, tip = Vector(base), Vector(tip)
    d = (tip - base).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-3:
        side = d.cross(Vector((1, 0, 0)))
    side.normalize()
    up = side.cross(d)
    s0 = [base + (side * math.cos(2 * math.pi * i / seg) + up * math.sin(2 * math.pi * i / seg)) * r for i in range(seg)]
    s1 = [tip + (p - base) * 0.06 for p in s0]
    return loft(role, [s0, s1], name)


def drop(role, a, b, rmax, seg=10, n=9, name="drop", fat=0.35):
    """A teardrop from a (round end) to b (point)."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-3:
        side = d.cross(Vector((1, 0, 0)))
    side.normalize()
    up = side.cross(d)
    secs = []
    for i in range(n + 1):
        t = i / n
        rr = rmax * (math.sin(math.pi * min(1.0, t / (2 * fat))) if t < fat else (1.0 - (t - fat) / (1 - fat)) ** 1.3)
        rr = max(rr, 0.05)
        c = a.lerp(b, t)
        secs.append([c + (side * math.cos(2 * math.pi * k / seg) + up * math.sin(2 * math.pi * k / seg)) * rr for k in range(seg)])
    return loft(role, secs, name)


def quad(role, c, u, v, n, name="quad"):
    """One face round c with half-axes u, v, facing n (a decal: windows, lights)."""
    c, u, v, n = Vector(c), Vector(u), Vector(v), Vector(n).normalized()
    if u.cross(v).dot(n) < 0:
        u = -u
    bm = bmesh.new()
    vs = [bm.verts.new(c + n * 0.03 + p) for p in (-u - v, u - v, u + v, -u + v)]
    bm.faces.new(vs)
    return obj(name, bm, role, closed=False, normal=n)


def radial(a):
    return Vector((math.cos(a), math.sin(a), 0))


def tangent(a):
    return Vector((-math.sin(a), math.cos(a), 0))


# ---------------------------------------------------------------- the body

RING_SEC = [(R_IN, -1.5), (R_IN + 0.5, -HALF_W), (R_OUT - 0.5, -HALF_W), (R_OUT, -1.5),
            (R_OUT, 1.5), (R_OUT - 0.5, HALF_W), (R_IN + 0.5, HALF_W), (R_IN, 1.5)]


def seg_bounds():
    """Uneven segment ends round the ring (fixed: the same every build)."""
    rng = np.random.RandomState(7)
    w = rng.uniform(0.6, 1.5, SEGS)
    a = np.concatenate([[0.0], np.cumsum(w)])
    return list(a / a[-1] * 2 * math.pi + 4 * DEG)


SLABS = [1, 2, 6, 7, 11, 12, 16, 20, 21]    # segments clad in a big plain raised slab


def ring():
    rng = np.random.RandomState(11)
    b = seg_bounds()
    claimed = lambda a: any(abs((a - c + math.pi) % (2 * math.pi) - math.pi) < CLAIM_HALF + 2 * DEG for c in CLAIM)
    for i in range(SEGS):
        a0, a1 = b[i], b[i + 1]
        steps = max(2, int((a1 - a0) / (5 * DEG)))
        arc("base", RING_SEC, a0 + 0.5 * DEG, a1 - 0.5 * DEG, steps, "seg")
        mid = (a0 + a1) / 2
        if i in SLABS and not claimed(mid):
            # a heavy plain slab over the outside and both faces
            arc("base2", [(R_IN + 0.9, -HALF_W - 0.25), (R_OUT + 0.3, -HALF_W - 0.25), (R_OUT + 0.3, HALF_W + 0.25),
                         (R_IN + 0.9, HALF_W + 0.25)], a0 + 1.6 * DEG, a1 - 1.6 * DEG, steps, "slab")
        else:
            # the side's band round the outside, and small windows in rows either side of it
            arc("base2", [(R_OUT - 0.1, -0.6), (R_OUT + 0.18, -0.6), (R_OUT + 0.18, 0.6), (R_OUT - 0.1, 0.6)],
                a0 + 1.0 * DEG, a1 - 1.0 * DEG, steps, "band")
            n = int((a1 - a0) * R_OUT / 0.55)
            for row in (-1.05, -1.4, 1.05, 1.4):
                for k in range(n):
                    if rng.rand() < 0.35:
                        continue
                    a = a0 + (a1 - a0) * (k + 0.5) / n
                    quad("window", P(R_OUT, row, a), tangent(a) * 0.11, Vector((0, 0, 0.07)), radial(a), "win")
        n = int((a1 - a0) * R_IN / 0.7)
        for k in range(n):
            if rng.rand() < 0.4:
                continue
            a = a0 + (a1 - a0) * (k + 0.5) / n
            quad("window", P(R_IN, 0.0, a), tangent(a) * 0.13, Vector((0, 0, 0.08)), -radial(a), "win_in")
        # front and back faces: recessed panel lines, and a few windows low on the faces
        for z in (-HALF_W, HALF_W):
            quad("dark", P((R_IN + R_OUT) / 2 + 0.4, z, mid), tangent(mid) * (R_OUT * (a1 - a0) * 0.4),
                 radial(mid) * 0.06, Vector((0, 0, 1 if z > 0 else -1)), "seam")
            quad("dark", P(R_IN + 1.1, z, mid), tangent(mid) * (R_IN * (a1 - a0) * 0.38),
                 radial(mid) * 0.05, Vector((0, 0, 1 if z > 0 else -1)), "seam")
            for k in range(int((a1 - a0) * R_OUT / 1.2)):
                if rng.rand() < 0.5:
                    continue
                a = a0 + (a1 - a0) * (k + 0.5) / int((a1 - a0) * R_OUT / 1.2)
                quad("window", P(R_OUT - 0.9, z, a), tangent(a) * 0.1, radial(a) * 0.07,
                     Vector((0, 0, 1 if z > 0 else -1)), "win_face")
    # joints between segments: recessed dark collars
    for a in b[:-1]:
        arc("dark", [(R_IN + 0.3, -HALF_W + 0.3), (R_OUT - 0.3, -HALF_W + 0.3), (R_OUT - 0.3, HALF_W - 0.3),
                     (R_IN + 0.3, HALF_W - 0.3)], a - 0.6 * DEG, a + 0.6 * DEG, 1, "joint")
    # heavy collars where the spokes meet the ring
    for a in SPOKES:
        arc("trim", [(R_IN - 0.5, -2.5), (R_OUT + 0.6, -2.5), (R_OUT + 0.6, 2.5), (R_IN - 0.5, 2.5)],
            a - 4.2 * DEG, a + 4.2 * DEG, 2, "collar")
        for s_ in (-1, 1):
            quad("glow", P(R_OUT + 0.6, s_ * 1.7, a), tangent(a) * 0.3, Vector((0, 0, 0.1)), radial(a), "collar_lamp")
    # three massive spokes in the side's colour, tapering out from the hub, a thin light line down each face
    for a in SPOKES:
        r0, r1 = HUB_R - 0.3, R_IN + 0.2
        s0 = [P(r0, z, a) + tangent(a) * t for t, z in ((-1.4, -1.6), (1.4, -1.6), (1.4, 1.6), (-1.4, 1.6))]
        s1 = [P(r1, z, a) + tangent(a) * t for t, z in ((-1.0, -1.2), (1.0, -1.2), (1.0, 1.2), (-1.0, 1.2))]
        loft("base2", [s0, s1], "spoke")
        for z in (-1.6, 1.6):
            rr = (r0 + r1) / 2
            quad("glow", P(rr, z * 0.92, a), radial(a) * (r1 - r0) * 0.32, tangent(a) * 0.06,
                 Vector((0, 0, 1 if z > 0 else -1)), "banner")
            quad("dark", P(rr, z * 0.92, a) + tangent(a) * 0.55, radial(a) * (r1 - r0) * 0.4, tangent(a) * 0.05,
                 Vector((0, 0, 1 if z > 0 else -1)), "spoke_seam")
            quad("dark", P(rr, z * 0.92, a) - tangent(a) * 0.55, radial(a) * (r1 - r0) * 0.4, tangent(a) * 0.05,
                 Vector((0, 0, 1 if z > 0 else -1)), "spoke_seam")
    # the hub drum (turns with the ring)
    prism("base", (0, 0), HUB_R, -2.4, 2.4, seg=12, phase=math.pi / 12, name="hub")
    for z0, z1 in ((-2.6, -1.9), (1.9, 2.6)):
        prism("trim", (0, 0), HUB_R + 0.4, z0, z1, seg=12, phase=math.pi / 12, name="hub_collar")
    for i in range(36):
        a = 2 * math.pi * (i + 0.5) / 36
        if i % 3 == 1:
            continue
        quad("window", P(HUB_R * math.cos(math.pi / 12) * 0.99, 0.5 * (1 if i % 2 else -1), a), tangent(a) * 0.12,
             Vector((0, 0, 0.08)), radial(a), "hub_win")


def ring_beacons():
    for a in (SPOKES[0] + math.pi, SPOKES[1] + math.pi, SPOKES[2] + math.pi):
        box("glow", P(R_OUT + 0.25, -0.35, a) - Vector((0.3, 0.3, 0)), P(R_OUT + 0.25, 0.35, a) + Vector((0.3, 0.3, 0)), "beacon")


def spindle(z0, z1):
    prism("trim", (0, 0), SPIN_R, z0, z1, seg=8, phase=math.pi / 8, name="spindle")
    z = z0 + 1.0
    while z < z1 - 0.5:
        if not (-2.8 < z < 2.8) and not (DOUBLE["ring"][0][0] - 2.6 < z < DOUBLE["ring"][0][0] + 2.6 and z1 > 6) \
                and not (DOUBLE["ring"][1][0] - 2.2 < z < DOUBLE["ring"][1][0] + 2.2 and z0 < -10):
            prism("base2", (0, 0), SPIN_R + 0.3, z - 0.3, z + 0.3, seg=8, phase=math.pi / 8, name="spin_collar")
        z += 1.6
    # the seat the crown stands on
    prism("dark", (0, 0), 2.7, z0 - 0.6, z0, seg=8, phase=math.pi / 8, name="seat")


def head():
    """The docking bay, still while the ring turns: a heavy bow on the spindle's front end, chamfered and tapering
    forward, the bay a tunnel cut into its face (one closed solid: the outer sections, the face, the tunnel)."""
    W, H, D = 2.3, 1.35, 3.6   # the bay's half width, half height, depth
    L = 6.6                    # length (from its back, z 0)

    def octa(x, y, z, cx=0.62, cy=0.5):
        return [Vector(p + (z,)) for p in ((x, cy * y), (cx * x, y), (-cx * x, y), (-x, cy * y), (-x, -cy * y),
                                            (-cx * x, -y), (cx * x, -y), (x, -cy * y))]

    loft("base2", [octa(2.6, 2.4, 0.0), octa(4.2, 3.5, 1.0), octa(4.6, 3.8, 2.6), octa(4.3, 3.55, 4.8),
                  octa(3.4, 2.75, L), octa(W, H, L, 0.75, 0.62), octa(W, H, L - D, 0.75, 0.62)], "bow")
    # the bay's back and walls in shadow, its lights
    quad("dark", (0, 0, L - D), Vector((W * 0.98, 0, 0)), Vector((0, H * 0.98, 0)), (0, 0, 1), "bay_back")
    quad("glow", (0, 0, L - D), Vector((W * 0.7, 0, 0)), Vector((0, H * 0.35, 0)), (0, 0, 1), "bay_light")
    for x in (-1.2, 1.2):
        quad("glow", (x, -H * 0.98, L - D / 2), Vector((0.08, 0, 0)), Vector((0, 0, D * 0.45)), (0, 1, 0), "bay_floor")
    for k in range(6):
        quad("window", (-1.25 + k * 0.5, H * 0.98, L - D / 2), Vector((0.12, 0, 0)), Vector((0, 0, 0.35)), (0, -1, 0), "bay_ceiling")
    for s_ in (-1, 1):
        for k in range(5):
            quad("window", (s_ * W * 0.98, 0.0, L - 0.5 - k * 0.65), Vector((0, 0.35, 0)), Vector((0, 0, 0.12)), (-s_, 0, 0), "bay_wall")
    # the mouth's rim and the landing deck, its edge lit
    for (a, b) in [((-W - 0.3, H, L), (W + 0.3, H + 0.3, L + 0.3)), ((-W - 0.3, -H - 0.3, L), (W + 0.3, -H, L + 0.3)),
                   ((-W - 0.3, -H, L), (-W, H, L + 0.3)), ((W, -H, L), (W + 0.3, H, L + 0.3))]:
        box("trim", a, b, "rim")
    box("trim", (-W - 0.4, -H - 0.5, L), (W + 0.4, -H - 0.05, L + 1.6), "deck")
    for x in (-1.6, -0.55, 0.55, 1.6):
        quad("glow", (x, -H - 0.05, L + 1.45), Vector((0.16, 0, 0)), Vector((0, 0, 0.08)), (0, 1, 0), "deck_lamp")
    # cheeks in the side's colour along the bow's flanks, a brow over the mouth
    for s_ in (-1, 1):
        box("base2", (min(s_ * 4.35, s_ * 4.85), -1.6, 1.4), (max(s_ * 4.35, s_ * 4.85), 1.6, 4.6), "cheek")
        for k in range(10):
            quad("window", (s_ * 4.86, 1.0 - (k % 2) * 0.3, 1.7 + (k // 2) * 0.6), Vector((0, 0.07, 0)),
                 Vector((0, 0, 0.11)), (s_, 0, 0), "flank_win")
    box("base2", (-2.6, 3.2, 1.6), (2.6, 3.75, 5.2), "brow")
    # the crest: a slab leaning back over the mouth, its face for the side's emblem (CREST_*)
    loft("base", [[Vector((x, CREST_Y0, z)) for x, z in ((-2.9, L + 0.15), (2.9, L + 0.15), (2.9, L - 0.45), (-2.9, L - 0.45))],
                  [Vector((x, CREST_Y1, z)) for x, z in ((-2.5, L - 1.0), (2.5, L - 1.0), (2.5, L - 1.6), (-2.5, L - 1.6))]],
         "crest")
    box("trim", (-3.0, CREST_Y0 - 0.3, L - 0.55), (3.0, CREST_Y0 + 0.05, L + 0.3), "crest_foot")
    # panel lines over the bow's top
    for z in (1.8, 3.4):
        quad("dark", (0, 3.78 + (z - 2.6) * -0.02, z), Vector((2.2, 0, 0)), Vector((0, 0, 0.05)), (0, 1, 0), "bow_seam")


CREST_Y0, CREST_Y1 = -2.2, -6.4   # the crest's foot and top on the bow's face (build -Y is up in the game: over the mouth) (the face at z L 6.6)


def crest_spot():
    """(centre, normal, up) of the crest's face, in the head's build frame."""
    L = 6.6
    a, b = Vector((0, CREST_Y0, L + 0.15)), Vector((0, CREST_Y1, L - 1.0))
    up = (b - a).normalized()
    n = up.cross(Vector((1, 0, 0))).normalized()
    if n.z < 0:
        n = -n
    return (a + b) / 2 + n * 0.04, n, up


def marker_at(name, v):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.location = TURN @ Vector(v)
    return e


def head_beacons():
    for x in (-3.6, 3.6):
        box("glow", (x - 0.3, 3.5, 5.6), (x + 0.3, 4.1, 6.2), "beacon")


# ---------------------------------------------------------------- the dresses

def claim_arcs():
    return [(c - CLAIM_HALF, c + CLAIM_HALF, c) for c in CLAIM]


def dress_ring(side):
    if side == "ossuren":
        # long bone ribs following the ring over the rim (the coordinator: lay them along the ring, tapering, rooted at
        # both ends, smooth), two per claimed arc, staggered; a knuckle at each root, gold light under the peak
        for a0, a1, c in claim_arcs():
            for z, lo, hi, hgt in ((-1.05, -17, 12, 3.6), (1.05, -12, 17, 3.0)):
                pts, ws = [], []
                for k in range(25):
                    t = k / 24
                    a = c + (lo + (hi - lo) * t) * DEG
                    pts.append(P(R_OUT - 0.1 + hgt * math.sin(math.pi * t) ** 0.7, z * (1 - 0.25 * math.sin(math.pi * t)), a))
                    ws.append(1.05 - 0.55 * math.sin(math.pi * t))
                tube("accent", pts, ws, (0, 0, 1), "rib")
                for a in (c + lo * DEG, c + hi * DEG):
                    box("accent", P(R_OUT, z, a) - Vector((0.7, 0.7, 0.7)), P(R_OUT, z, a) + Vector((0.7, 0.7, 0.7)), "knuckle")
            for z in (-1.4, 1.4):
                quad("glow", P(R_OUT + 0.36, z, c), tangent(c) * 0.5, Vector((0, 0, 0.1)), radial(c), "gold")
            arc("accent", [(R_OUT - 0.05, -0.5), (R_OUT + 0.35, -0.3), (R_OUT + 0.35, 0.3), (R_OUT - 0.05, 0.5)],
                a0, a1, 8, "saddle")
            arc("base2", [(R_OUT - 0.1, -1.9), (R_OUT + 0.3, -1.9), (R_OUT + 0.3, 1.9), (R_OUT - 0.1, 1.9)],
                a0 - 4 * DEG, a1 + 4 * DEG, 8, "claim")
    elif side == "vael":
        # tinted glass teardrops along the ring, held in white collars
        for a0, a1, c in claim_arcs():
            pts = []
            n = 10
            for i in range(n + 1):
                t = i / n
                a = a0 + (a1 - a0) * t
                rr = 1.7 * (math.sin(math.pi * min(1.0, t / 0.7)) if t < 0.35 else (1 - (t - 0.35) / 0.65) ** 1.2)
                rr = max(rr, 0.05)
                pts.append([P(R_OUT + 1.5 + rr * math.cos(2 * math.pi * k / 10), rr * math.sin(2 * math.pi * k / 10), a)
                            for k in range(10)])
            loft("accent", pts, "tank")
            for f in (0.18, 0.5):
                a = a0 + (a1 - a0) * f
                arc("base", [(R_OUT - 0.1, -2.1), (R_OUT + 3.0, -2.1), (R_OUT + 3.0, 2.1), (R_OUT - 0.1, 2.1)],
                    a - 1.4 * DEG, a + 1.4 * DEG, 1, "tank_collar")
            for s in (-1, 1):
                drop("accent", P(R_OUT - 1.0, s * (HALF_W + 0.9), c - 6 * DEG), P(R_OUT - 1.0, s * (HALF_W + 0.9), c + 9 * DEG), 0.75, name="pod")
            quad("glow", P(R_OUT + 0.25, 0.0, c - 10 * DEG), tangent(c) * 0.5, Vector((0, 0, 0.8)), radial(c - 10 * DEG), "lamp")
    elif side == "karst":
        # anvil blocks in black steel over the ring, red slits
        for a0, a1, c in claim_arcs():
            for h0, h1 in ((a0, c - 1 * DEG), (c + 1 * DEG, a1)):
                arc("base", [(R_IN - 0.5, -2.9), (R_OUT + 1.2, -2.9), (R_OUT + 1.2, -2.2), (R_OUT + 2.6, -1.6),
                              (R_OUT + 2.6, 1.6), (R_OUT + 1.2, 2.2), (R_OUT + 1.2, 2.9), (R_IN - 0.5, 2.9)], h0, h1, 3, "anvil")
                for k in range(3):
                    a = h0 + (h1 - h0) * (k + 0.5) / 3
                    quad("glow", P(R_OUT + 2.6, 0.0, a), tangent(a) * 0.55, Vector((0, 0, 0.12)), radial(a), "slit")
            arc("base2", [(R_OUT + 1.0, -3.2), (R_OUT + 2.8, -3.2), (R_OUT + 2.8, 3.2), (R_OUT + 1.0, 3.2)],
                c - 1.2 * DEG, c + 1.2 * DEG, 1, "anvil_band")
    elif side == "nacre":
        # a big ridged shell lying on the ring's front face per claimed arc (the bay side, seen on the approach),
        # hinged near the inner edge, its ridges fanning out past the rim and doming toward the viewer; a pearl at the
        # hinge, the side's band round the rim
        for a0, a1, c in claim_arcs():
            arc("base2", [(R_OUT - 0.1, -2.2), (R_OUT + 0.35, -2.2), (R_OUT + 0.35, 2.2), (R_OUT - 0.1, 2.2)], a0, a1, 8, "nacre_band")
            hinge = P(R_IN + 0.7, HALF_W + 0.25, c)
            for i in range(11):
                phi = (-62 + 124 * i / 10) * DEG
                d = radial(c) * math.cos(phi) + tangent(c) * math.sin(phi) * 1.25
                ln = 5.6 * (1 - 0.18 * abs(phi) / (62 * DEG))
                pts = [hinge + d * ln * (k / 10) + Vector((0, 0, 0.9 * math.sin(math.pi * min(1, k / 10 * 1.15)))) for k in range(11)]
                ws = [0.25 + (0.75 if i % 2 else 0.5) * min(1, k / 3) for k in range(11)]
                tube("accent" if i % 2 else "base2", pts, ws, (0, 0, 1), "shell")
            box("glow", hinge - Vector((0.5, 0.5, 0.3)), hinge + Vector((0.5, 0.5, 0.6)), "pearl")
    elif side == "corith":
        # white plates in gold bands, a spire out from each
        for a0, a1, c in claim_arcs():
            arc("base", [(R_IN - 0.25, -2.25), (R_OUT + 0.35, -2.25), (R_OUT + 0.35, 2.25), (R_IN - 0.25, 2.25)], a0, a1, 6, "plate")
            for a in (a0, c, a1):
                arc("trim", [(R_IN - 0.5, -2.6), (R_OUT + 0.8, -2.6), (R_OUT + 0.8, 2.6), (R_IN - 0.5, 2.6)],
                    a - 1.0 * DEG, a + 1.0 * DEG, 1, "gold_band")
            for a, ln in ((c, 5.0), (c - 9 * DEG, 3.0), (c + 9 * DEG, 3.0)):
                spike("trim", P(R_OUT + 0.6, 0.0, a), P(R_OUT + 0.6 + ln, 0.0, a), 0.7, 4, "spire")
            for s in (-1, 1):
                quad("glow", P(R_OUT + 0.36, s * 1.3, c - 5 * DEG), tangent(c) * 0.8, Vector((0, 0, 0.15)), radial(c - 5 * DEG), "lamp")
    else:
        # neutral: radiator fins and a dish on each claimed arc, amber lamps
        for a0, a1, c in claim_arcs():
            arc("special", [(R_OUT - 0.05, -2.1), (R_OUT + 0.4, -2.1), (R_OUT + 0.4, 2.1), (R_OUT - 0.05, 2.1)], a0, a1, 6, "fin_base")
            for k in range(7):
                a = a0 + (a1 - a0) * (k + 0.5) / 7
                obox("special", P(R_OUT + 1.6, 0.0, a), radial(a) * 1.2, tangent(a) * 0.08, Vector((0, 0, 1.7)), "fin")
            quad("glow", P(R_OUT + 0.41, 1.6, c), tangent(c) * 1.4, Vector((0, 0, 0.12)), radial(c), "lamp")
            quad("glow", P(R_OUT + 0.41, -1.6, c), tangent(c) * 1.4, Vector((0, 0, 0.12)), radial(c), "lamp")


def dress_head(side):
    L, W, H, X, Y = 6.6, 2.3, 1.35, 4.0, 3.5
    if side == "ossuren":
        for k, (w, hgt, z) in enumerate(((W + 0.9, 4.6, L + 0.2), (W + 1.7, 5.4, L - 1.2), (W + 2.4, 6.0, L - 2.8))):
            pts = [Vector((math.copysign(w, -1) * math.cos(t), -H - 0.3 + (hgt + H) * math.sin(t) ** 0.8, z))
                   for t in [math.pi * i / 10 for i in range(11)]]
            pts = [Vector((-w * math.cos(math.pi * i / 10), -H - 0.3 + (hgt + H) * math.sin(math.pi * i / 10) ** 0.75, z)) for i in range(11)]
            chain("base" if k != 1 else "accent", pts, 0.55, 0.55, up=(0, 0, 1), name="arch")
        quad("glow", (0, 5.3, L - 1.2), Vector((0.5, 0, 0)), Vector((0, 0.4, 0)), (0, 0, 1), "gold")
    elif side == "vael":
        drop("accent", (0, Y + 2.6, L - 1.6), (0, Y + 2.2, 0.6), 1.6, name="canopy", fat=0.3)
        for z in (L - 2.6, 2.4):
            box("base", (-1.9, Y - 0.1, z - 0.3), (1.9, Y + 2.3, z + 0.3), "canopy_collar")
        for s in (-1, 1):
            drop("accent", (s * (X + 1.0), 0.0, L - 0.5), (s * (X + 1.0), 0.0, 1.6), 0.9, name="side_tank")
    elif side == "karst":
        box("base", (-X - 0.8, Y + 1.3, 1.4), (X + 0.8, Y + 2.7, L + 0.9), "brow_anvil")
        box("base", (-X - 1.6, Y + 2.7, 2.2), (X + 1.6, Y + 3.6, L + 0.4), "brow_top")
        quad("glow", (0, Y + 1.9, L + 0.9), Vector((3.0, 0, 0)), Vector((0, 0.14, 0)), (0, 0, 1), "slit")
        # the chin ledge under the crest: its top no higher than the crest's foot (CREST_Y0), so the whole crest shows
        # from the approach (it stood 0.75 m up it and hid the anvil, the coordinator, 2026-12-23)
        box("base", (-W - 0.8, CREST_Y0 + 0.05, L - 0.4), (W + 0.8, -H - 0.05, L + 2.0), "chin")
        for s in (-1, 1):
            box("base2", (min(s * (X - 0.2), s * (X + 1.3)), -Y - 0.5, 1.4), (max(s * (X - 0.2), s * (X + 1.3)), Y - 0.2, L - 1.0), "jaw")
    elif side == "nacre":
        hinge = Vector((0, Y + 0.3, 1.8))
        for i in range(13):
            t = i / 12 - 0.5
            d = Vector((math.sin(t * 2.8), math.cos(t * 2.8) * 0.45, 0.85)).normalized()
            ln = 4.4 * (1 - abs(t) * 0.4)
            rod("base" if i % 2 else "base2", hinge, hinge + d * ln, 0.6 if i % 2 else 0.45, 0.5, "hood", up=(0, 1, 0))
        box("glow", hinge - Vector((0.4, 0.4, 0.4)), hinge + Vector((0.4, 0.4, 0.4)), "pearl")
    elif side == "corith":
        for (a, b) in [((-W - 0.7, H + 0.25, L - 0.1), (W + 0.7, H + 0.9, L + 0.45)), ((-W - 0.7, -H - 0.9, L - 0.1), (W + 0.7, -H - 0.25, L + 0.45)),
                       ((-W - 0.9, -H - 0.9, L - 0.1), (-W - 0.25, H + 0.9, L + 0.45)), ((W + 0.25, -H - 0.9, L - 0.1), (W + 0.9, H + 0.9, L + 0.45))]:
            box("trim", a, b, "gold_frame")
        for k, x in enumerate((-3.0, -1.5, 0.0, 1.5, 3.0)):
            spike("trim", (x, Y, L - 2.2), (x, Y + (3.6 if k == 2 else 2.4 - abs(x) * 0.15), L - 2.2), 0.45, 4, "head_spire")
        box("base", (-X - 0.3, -Y - 0.3, 2.0), (X + 0.3, -Y + 0.4, L - 0.4), "keel_plate")
    else:
        for s in (-1, 1):
            rod("special", (s * 3.2, Y, 3.0), (s * 3.2, Y + 3.0, 3.0), 0.2, name="mast")
            box("glow", (s * 3.2 - 0.25, Y + 3.0, 2.75), (s * 3.2 + 0.25, Y + 3.5, 3.25), "mast_lamp")
        box("special", (-X - 0.4, -2.0, 1.6), (-X + 0.1, 2.0, L - 0.8), "radiator")
        box("special", (X - 0.1, -2.0, 1.6), (X + 0.4, 2.0, L - 0.8), "radiator")


def dress_crown(side):
    """At the seat (the spindle's back end), reaching out past the hub so it shows from the front."""
    if side == "ossuren":
        for i in range(8):
            a = 2 * math.pi * i / 8 + math.pi / 8
            pts = [P(2.4 + 6.4 * math.sin(t * math.pi / 2 * 0.95), -4.0 * t + 2.2 * t * t, a) for t in [k / 6 for k in range(7)]]
            chain("base", pts, 0.7, 0.7, name="crown_rib")
            box("glow", pts[-1] - Vector((0.35, 0.35, 0.35)), pts[-1] + Vector((0.35, 0.35, 0.35)), "rib_tip")
        prism("accent", (0, 0), 2.4, -1.6, 0.0, seg=8, r1=2.9, name="crown_core")
        box("glow", (-0.6, -0.6, -2.4), (0.6, 0.6, -1.6), "crown_light")
    elif side == "vael":
        drop("accent", (0, 0, -0.6), (0, 0, -7.0), 3.0, name="crown_drop", fat=0.28)
        prism("base", (0, 0), 2.6, -0.8, 0.0, seg=10, name="crown_collar")
        for i in range(5):
            a = 2 * math.pi * i / 5 + math.pi / 2
            drop("accent", P(3.6, -1.2, a), P(8.6, 0.6, a), 1.0, name="petal")
            box("glow", P(3.4, -1.2, a) - Vector((0.3, 0.3, 0.3)), P(3.4, -1.2, a) + Vector((0.3, 0.3, 0.3)), "petal_lamp")
    elif side == "karst":
        box("base", (-3.2, -3.2, -2.6), (3.2, 3.2, 0.0), "crown_block")
        for i in range(4):
            a = 2 * math.pi * i / 4 + math.pi / 4
            b, t = P(3.0, -1.4, a), P(8.6, -3.4, a)
            rod("base", b, t, 1.3, 1.3, "stack")
            box("glow", t - Vector((0.55, 0.55, 0.55)), t + Vector((0.55, 0.55, 0.55)), "stack_fire")
        rod("base2", (0, 0, -2.6), (0, 0, -5.0), 2.0, 2.0, "crown_stack")
    elif side == "nacre":
        for i in range(18):
            a = 2 * math.pi * i / 18
            rod("base" if i % 2 else "base2", P(2.2, -0.6, a), P(8.8, -3.2, a), 0.9 if i % 2 else 0.6, 0.45, "scallop")
        prism("base2", (0, 0), 2.6, -1.8, 0.0, seg=12, name="crown_core")
        box("glow", (-0.7, -0.7, -2.6), (0.7, 0.7, -1.8), "pearl")
    elif side == "corith":
        prism("base", (0, 0), 3.0, -1.2, 0.0, seg=12, name="crown_disc")
        for i in range(16):
            a = 2 * math.pi * i / 16
            ln = 9.6 if i % 2 == 0 else 7.0
            spike("trim", P(2.6, -0.6, a), P(ln, -1.6, a), 0.55, 4, "ray")
        box("glow", (-0.7, -0.7, -2.0), (0.7, 0.7, -1.2), "crown_light")
    else:
        prism("special", (0, 0), 0.9, -0.4, -3.4, seg=12, r1=6.0, name="dish")
        rod("special", (0, 0, -3.0), (0, 0, -6.4), 0.3, name="dish_mast")
        box("glow", (-0.3, -0.3, -6.9), (0.3, 0.3, -6.3), "dish_lamp")


# ---------------------------------------------------------------- checks and finishing

def signed_volume(me):
    vol = 0.0
    for poly in me.polygons:
        vs = [me.vertices[i].co for i in poly.vertices]
        for i in range(1, len(vs) - 1):
            vol += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
    return vol


def fix_part(ob, closed, normal):
    me = ob.data
    if not closed:
        return sum(1 for p in me.polygons if p.normal.dot(normal) < 0.5)
    bm = bmesh.new()
    bm.from_mesh(me)
    open_edges = sum(1 for e in bm.edges if e.is_boundary)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    if signed_volume(me) < 0:
        for p in me.polygons:
            p.flip()
        me.update()
    bad = (1 if open_edges else 0) + (1 if signed_volume(me) <= 0 else 0)
    if bad:
        print("PART PROBLEM %s open %d vol %.3f" % (ob.name, open_edges, signed_volume(me)))
    return bad


TURN = Matrix.Rotation(-math.pi / 2, 4, "X")  # build axis Z -> Blender +Y (Godot -Z)


def collect(name, build, *args):
    """Run a builder, check and colour its parts, join them into one object named name, turned to the export axes."""
    global _parts
    _parts = []
    build(*args)
    bad = 0
    for ob, role, closed, normal in _parts:
        bad += fix_part(ob, closed, normal)
        uvl = ob.data.uv_layers.new(name="UVMap")
        u = role_uv(role)
        for l in uvl.data:
            l.uv = u
    obs = [o for o, _, _, _ in _parts]
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    ob.data.name = name
    ob.data.transform(TURN)
    for p in ob.data.polygons:
        p.use_smooth = False
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print("PART %s tris %d problems %d" % (name, tris, bad))
    return ob, tris, bad


def marker(name, z, scale=1.0):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.location = TURN @ Vector((0, 0, z))
    e.scale = (scale, scale, scale)
    return e


def palette_material():
    m = bpy.data.materials.new("wheel_pal")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.join(OUT, "pal_neutral.png"), check_existing=True)
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    em = nt.nodes.new("ShaderNodeTexImage")
    em.image = bpy.data.images.load(os.path.join(OUT, "pal_neutral_emit.png"), check_existing=True)
    em.interpolation = "Closest"
    nt.links.new(em.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0
    bsdf.inputs["Roughness"].default_value = 0.7
    return m


def dice(ob, longest=2.2):
    """Cut long edges so baked vertex shade has room to fall off (closed parts only change shape by nothing)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for _ in range(3):
        long = [e for e in bm.edges if e.calc_length() > longest]
        if not long:
            break
        bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(ob.data)
    bm.free()


def bake_shade(targets, occluders, layout):
    """Ambient occlusion baked into each target's vertex colour (Cycles), with every part placed as in the station.
    layout: object -> (y, scale) in the export frame; restored after. Colour = 0.3 + 0.7 x AO (never black)."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 48
    if sc.world is None:
        sc.world = bpy.data.worlds.new("w")
    sc.world.light_settings.distance = 5.0
    keep = {o: (o.location.copy(), o.scale.copy()) for o in layout}
    for o, (y, s) in layout.items():
        o.location = (0.0, y, 0.0)
        o.scale = (s, s, s)
    for o in list(bpy.context.scene.objects):
        o.hide_render = o not in targets and o not in occluders
    for t in targets:
        me = t.data
        if "shade" not in me.color_attributes:
            me.color_attributes.new("shade", "BYTE_COLOR", "CORNER")
        me.color_attributes.active_color = me.color_attributes["shade"]
        bpy.ops.object.select_all(action="DESELECT")
        t.select_set(True)
        bpy.context.view_layer.objects.active = t
        bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
        ca = me.color_attributes["shade"]
        for d in ca.data:
            a = d.color[0]
            v = 0.3 + 0.7 * a
            d.color = (v, v, v, 1.0)
    for o, (loc, s) in keep.items():
        o.location = loc
        o.scale = s
    for o in bpy.context.scene.objects:
        o.hide_render = False


def export(path, obs, mat):
    for o in obs:
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(mat)
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_yup=True,
                              export_image_format="NONE", export_materials="PLACEHOLDER", export_vertex_color="ACTIVE")
    print("GLB", path, "%.0f KB" % (os.path.getsize(path) / 1024))


# ---------------------------------------------------------------- the tiling detail map

def pnoise(x, y, period, seed):
    """Value noise that tiles every `period` cells."""
    xi, yi = np.floor(x), np.floor(y)
    xf, yf = x - xi, y - yi

    def h(i, j):
        i, j = np.mod(i, period), np.mod(j, period)
        v = np.sin(i * 127.1 + j * 311.7 + seed * 74.7) * 43758.5453
        return v - np.floor(v)

    u, v = xf * xf * (3 - 2 * xf), yf * yf * (3 - 2 * yf)
    a, b, c, d = h(xi, yi), h(xi + 1, yi), h(xi, yi + 1), h(xi + 1, yi + 1)
    return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v


def detail_map(res=512):
    """8 m of plating, tiling: courses of plates of uneven widths, dark grime soaked into the seams, tone per plate,
    streaks running down, mottle and grain."""
    yy, xx = np.mgrid[0:res, 0:res].astype(np.float32) / res  # 0..1 = 8 m
    # (the coordinator, 2026-12-23: a grid of near-square tiles read as brick up close; larger, more uneven plates)
    # three courses of uneven height, each cut into three plates of very uneven width
    hts = np.array([0.42, 0.24, 0.34])
    tops = np.concatenate([[0], np.cumsum(hts)])
    course = np.clip(np.searchsorted(tops, yy, side="right") - 1, 0, 2).astype(np.float32)
    rows = 3
    cut = np.zeros_like(xx)
    pid = np.zeros_like(xx)
    edge = np.ones_like(xx)
    for r in range(rows):
        rng = np.random.RandomState(47 + r)
        w = rng.uniform(0.35, 2.4, 3)
        e = np.concatenate([[0], np.cumsum(w) / w.sum()]) + rng.rand()
        m = course == r
        x = xx[m]
        best = np.full(x.shape, 9.0, np.float32)
        idx = np.zeros(x.shape, np.float32)
        for k, ek in enumerate(e):
            for sh in (-1, 0, 1):
                d = np.abs(x - (ek % 1.0 + sh))
                best = np.minimum(best, d)
        for k in range(3):
            lo, hi = e[k] % 1.0, e[k + 1] % 1.0
            inside = ((x >= lo) & (x < hi)) if lo < hi else ((x >= lo) | (x < hi))
            idx[inside] = k + r * 7
        edge[m] = best * 8.0
        pid[m] = idx
    tk = tops[course.astype(int)]
    bk = tops[course.astype(int) + 1]
    fv = np.minimum(yy - tk, bk - yy) * 8.0
    rel = (yy - tk) / (bk - tk)
    dist = np.minimum(edge, fv)                      # metres to the nearest seam
    seam = np.clip(1.0 - dist / 0.035, 0, 1)
    grime = np.clip(1.0 - dist / 0.35, 0, 1) ** 2   # soaked in near the seams
    tone = np.sin(pid * 12.9898 + 1.3) * 43758.5453
    tone = tone - np.floor(tone)
    streak = pnoise(xx * 30, yy * 2.5, 30, 1.0) * 0.6 + pnoise(xx * 80, yy * 5, 80, 2.0) * 0.4
    streak = np.clip((streak - 0.45) * 2.2, 0, 1)
    below = np.clip(1.0 - rel, 0, 1) ** 3  # grime gathers under each course's top seam
    mott = pnoise(xx * 6, yy * 6, 6, 3.0) * 0.6 + pnoise(xx * 18, yy * 18, 18, 4.0) * 0.4
    grain = pnoise(xx * 128, yy * 128, 128, 5.0)
    d = 0.8 + 0.2 * tone
    d *= 1.0 - 0.6 * seam
    d *= 1.0 - 0.3 * grime
    d *= 1.0 - 0.22 * streak * (0.5 + 0.5 * below)
    d *= 0.85 + 0.22 * mott
    d *= 0.94 + 0.08 * grain
    return np.clip(d, 0, 1)


def write_png_l8(arr, path):
    a = (np.clip(arr[::-1], 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w = a.shape
    raw = b"".join(b"\x00" + a[r].tobytes() for r in range(h))

    def chunk(t, data):
        c = struct.pack(">I", len(data)) + t + data
        return c + struct.pack(">I", zlib.crc32(t + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


# ---------------------------------------------------------------- main

def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(ART, exist_ok=True)
    write_palettes()
    mat = palette_material()
    problems = 0
    total = {}
    # the shared parts
    obs = []
    P_ = {}
    for name, fn, args in (("Ring", ring, ()), ("RingBeacons", ring_beacons, ()), ("Spindle", spindle, SINGLE["spindle"]),
                           ("SpindleLong", spindle, DOUBLE["spindle"]), ("Head", head, ()), ("HeadBeacons", head_beacons, ())):
        ob, tris, bad = collect(name, fn, *args)
        dice(ob)
        tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        obs.append(ob)
        P_[name] = ob
        total[name] = tris
        problems += bad
    single_lay = {P_["Ring"]: (0.0, 1.0), P_["RingBeacons"]: (0.0, 1.0), P_["Spindle"]: (0.0, 1.0),
                  P_["Head"]: (SINGLE["head"], 1.0), P_["HeadBeacons"]: (SINGLE["head"], 1.0)}
    bake_shade([P_[n] for n in ("Ring", "Spindle", "Head")], list(single_lay), single_lay)
    # the long spindle in the double's layout (a second ring as an occluder: a linked copy of Ring)
    ring_b = bpy.data.objects.new("RingB_tmp", P_["Ring"].data)
    bpy.context.scene.collection.objects.link(ring_b)
    double_lay = {P_["Ring"]: (DOUBLE["ring"][0][0], 1.0), ring_b: (DOUBLE["ring"][1][0], DOUBLE["ring"][1][1]),
                  P_["SpindleLong"]: (0.0, 1.0), P_["Head"]: (DOUBLE["head"], 1.0)}
    bake_shade([P_["SpindleLong"]], list(double_lay), double_lay)
    bpy.data.objects.remove(ring_b)
    for n in ("RingBeacons", "HeadBeacons"):
        me = P_[n].data
        ca = me.color_attributes.new("shade", "BYTE_COLOR", "CORNER")
        me.color_attributes.active_color = ca
        for d in ca.data:
            d.color = (1, 1, 1, 1)
    for pre, lay in (("S_", SINGLE), ("D_", DOUBLE)):
        for k, (z, s) in enumerate(lay["ring"]):
            obs.append(marker(pre + "Ring" + ("" if pre == "S_" else "AB"[k]), z, s))
        obs.append(marker(pre + "Spindle", 0.0))
        obs.append(marker(pre + "Head", lay["head"]))
        obs.append(marker(pre + "Seat", lay["seat"]))
    c, n, up = crest_spot()
    obs += [marker_at("HeadEmblem", c), marker_at("HeadEmblemAim", c + n), marker_at("HeadEmblemUp", c + up)]
    export(os.path.join(OUT, "wheel_parts.glb"), obs, mat)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "wheel_parts.blend"))
    # the dresses
    for side in SIDES:
        dobs = []
        for name, fn in (("DressRing", dress_ring), ("DressHead", dress_head), ("DressCrown", dress_crown)):
            ob, tris, bad = collect(name, fn, side)
            dice(ob)
            dobs.append(ob)
            total["%s/%s" % (side, name)] = sum(len(p.vertices) - 2 for p in ob.data.polygons)
            problems += bad
        lay = dict(single_lay)
        lay.update({dobs[0]: (0.0, 1.0), dobs[1]: (SINGLE["head"], 1.0), dobs[2]: (SINGLE["seat"], 1.0)})
        bake_shade(dobs, list(lay), lay)
        export(os.path.join(OUT, "wheel_dress_%s.glb" % side), dobs, mat)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "wheel_dress_%s.blend" % side))
        for o in dobs:
            bpy.data.objects.remove(o)
    write_png_l8(detail_map(), os.path.join(OUT, "wheel_detail.png"))
    single = total["Ring"] + total["RingBeacons"] + total["Spindle"] + total["Head"] + total["HeadBeacons"]
    double = 2 * total["Ring"] + 2 * total["RingBeacons"] + total["SpindleLong"] + total["Head"] + total["HeadBeacons"]
    print("TRIS single %d double %d (shared meshes: %d)" % (single, double, sum(v for k, v in total.items() if "/" not in k)))
    for side in SIDES:
        print("TRIS dress %s %d" % (side, sum(v for k, v in total.items() if k.startswith(side + "/"))))
    print("WHEEL DONE problems %d" % problems)


main()
