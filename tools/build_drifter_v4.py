# The Drifter v4 (the user, 2026-12-23: "Can you make the ship models way better, with moving parts"): rebuilt from
# the user's turnaround sheet 00 (the sheet is the law: same outline, same features), hard surface with bevels, the
# moving parts as their own objects on a small rig (part names: scripts/ship_rig.gd).
#   blender -b --factory-startup --python tools/build_drifter_v4.py -- [--look <dir>] [--stage hull]
# Method: the body is the visual hull of the sheet's views (tools/drifter_masks.py: top, side and front outlines,
# fins left out) by exact boolean, split into the central hull and the two side hulls; recesses, engine bells, fins,
# guns, legs and doors are modelled over it; textures baked (colour from the sheet's views projected, AO, edge
# wear, panel lines into the normal map; metal and roughness from the paint).
# Frame while building: nose +Y, up +Z, the ship's right +X (glTF: nose -Z in Godot).
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, Matrix

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import drifter_masks as dm

ROOT = os.path.dirname(TOOLS)
ART = os.path.join(ROOT, "art", "ship", "fleet", "dune_ship", "v4")
os.makedirs(ART, exist_ok=True)
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return ARGS[ARGS.index(name) + 1] if name in ARGS else default


LOOK = arg("--look")
STAGE = arg("--stage", "all")

L = 6.0                   # length, m (the fleet row's size)
S_TOP = L / 548.0         # metres a pixel, top view
S_SIDE = L / 546.0
TOP_C = 190.5             # the top view's centre line (y px)
SIDE_ZC = 121.0           # the side view's middle (y px)
FRONT_ZC = 122.0
FRONT_K = 337.0 / 361.0   # the front view is drawn ~7% wider than the top view: brought to the top view's width


def top_xy(px, py):       # top view pixel -> (X, Y): nose (px 0) at +Y
    return ((TOP_C - py) * S_TOP, (274.0 - px) * S_TOP)


def side_yz(px, py):      # side view (nose left) -> (Y, Z)
    return ((273.0 - px) * S_SIDE, (SIDE_ZC - py) * S_SIDE)


def front_xz(px, py):     # front view (seen from ahead: the ship's right on the picture's left) -> (X, Z)
    return (-(px - 180.5) * S_TOP * FRONT_K, (FRONT_ZC - py) * S_SIDE)


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def prism(name, pts2, axis, lo, hi):
    """A prism from a 2D outline: axis 'z' (pts are X,Y), 'x' (pts are Y,Z) or 'y' (pts are X,Z), from lo to hi."""
    n = len(pts2)
    verts = []
    for t in (lo, hi):
        for a, b in pts2:
            if axis == "z":
                verts.append((a, b, t))
            elif axis == "x":
                verts.append((t, a, b))
            else:
                verts.append((a, t, b))
    faces = [list(range(n)), list(range(n, 2 * n))] + [[k, (k + 1) % n, n + (k + 1) % n, n + k] for k in range(n)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def boolean(a, b, op, remove=True):
    m = a.modifiers.new("b", "BOOLEAN")
    m.operation = op
    m.solver = "EXACT"
    m.object = b
    bpy.context.view_layer.objects.active = a
    bpy.ops.object.select_all(action="DESELECT")
    a.select_set(True)
    bpy.ops.object.modifier_apply(modifier=m.name)
    if remove:
        bpy.data.objects.remove(b)
    if len(a.data.polygons) == 0:
        raise RuntimeError("boolean %s left %s empty" % (op, a.name))
    return a


def box(name, lo, hi):
    return prism(name, [(lo[0], lo[1]), (hi[0], lo[1]), (hi[0], hi[1]), (lo[0], hi[1])], "z", lo[2], hi[2])


# ------------------------------------------------------------------ the body: visual hull of the sheet's outlines

CORE_HALF = 0.45   # the central hull's half width (top view ~0.41, front ~0.50: the sheet's views differ)
GROOVE = 0.035     # the gap between it and each side hull


def _part(name, top_m, front_m, side_pts):
    top = [top_xy(x, y) for x, y in dm.outline_cols(top_m, 2.0)]
    front = [front_xz(x, y) for x, y in dm.outline_cols(front_m, 2.0)]
    ob = prism(name, top, "z", -2, 2)
    boolean(ob, prism("side", side_pts, "x", -3, 3), "INTERSECT")
    boolean(ob, prism("front", front, "y", -4, 4), "INTERSECT")
    return ob


def body():
    """The central hull and the right side hull (the left is its mirror), each the visual hull of its own share of
    the top and front outlines with the whole side outline."""
    side = [side_yz(x, y) for x, y in dm.outline_cols(dm.mask("left"), 2.0)]
    tm = dm.mask("top")
    fm = dm.mask("front")
    th, tw = tm.shape
    fh, fw = fm.shape
    rows = np.arange(th)[:, None] + 0.5
    cols = np.arange(fw)[None, :] + 0.5
    tX = (TOP_C - rows) * S_TOP                       # X of each top-view row
    fX = -(cols - 180.5) * S_TOP * FRONT_K            # X of each front-view column
    core = _part("Core", tm & (np.abs(tX) < CORE_HALF), fm & (np.abs(fX) < CORE_HALF), side)
    pod = _part("Pod_R", tm & (tX > CORE_HALF + GROOVE), fm & (fX > CORE_HALF + GROOVE), side)
    return core, pod


def mirror_copy(ob, name):
    c = ob.copy()
    c.data = ob.data.copy()
    c.name = name
    link(c)
    c.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
    c.data.flip_normals()
    return c


RAW = os.path.join(ROOT, "art", "ship", "fleet", "dune_ship", "dune_ship_gen_raw.glb")


def raw_points():
    """The generator's shape (the measure underneath) as points in our frame: nose +Y, 6 m long."""
    bpy.ops.import_scene.gltf(filepath=RAW)
    pts = []
    for o in list(bpy.context.scene.objects):
        if o.type == "MESH":
            me = o.data
            co = np.zeros(len(me.vertices) * 3)
            me.vertices.foreach_get("co", co)
            co = co.reshape(-1, 3)
            mw = np.array(o.matrix_world)
            pts.append(co @ mw[:3, :3].T + mw[:3, 3])
    for o in list(bpy.context.scene.objects):
        bpy.data.objects.remove(o)
    p = np.concatenate(pts)
    p[:, 0] *= -1  # half a turn about Z: nose to +Y
    p[:, 1] *= -1
    lo, hi = p.min(0), p.max(0)
    p -= (lo + hi) / 2
    return p * (L / (hi[1] - lo[1]))


def template(front_m, inner, outer):
    """A part's cross-section from the front view, normalised: u 0..1 from `inner` to `outer` X, v 0..1 bottom to top."""
    pts = [front_xz(x, y) for x, y in dm.outline_cols(front_m, 2.5)]
    P = np.array(pts)
    zlo, zhi = P[:, 1].min(), P[:, 1].max()
    return [((x - inner) / (outer - inner), (z - zlo) / (zhi - zlo)) for x, z in P]


def _runmed(a, k=5):
    out = a.copy()
    for i in range(len(a)):
        out[i] = np.median(a[max(0, i - k // 2):i + k // 2 + 1])
    return out


def loft(name, tmpl, stations):
    """Sections: tmpl (u, v) scaled into each station's box (y, x0, x1, z0, z1), joined, capped."""
    n = len(tmpl)
    verts = []
    for y, x0, x1, z0, z1 in stations:
        for u, v in tmpl:
            verts.append((x0 + u * (x1 - x0), y, z0 + v * (z1 - z0)))
    faces = []
    for s in range(len(stations) - 1):
        a, b = s * n, (s + 1) * n
        for k in range(n):
            faces.append([a + k, a + (k + 1) % n, b + (k + 1) % n, b + k])
    faces.append(list(range(n)))
    faces.append(list(range((len(stations) - 1) * n, len(stations) * n)))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def lofted():
    """The central hull and the right side hull as lofts of their front-view sections, each section sized at its
    station by the top view (plan) and by the generator's shape (heights; the core's top and bottom by the side view)."""
    raw = raw_points()
    tm, fm, sm = dm.mask("top"), dm.mask("front"), dm.mask("left")
    th, tw = tm.shape
    rows = np.arange(th) + 0.5
    tX = (TOP_C - rows) * S_TOP
    fcols = np.arange(fm.shape[1]) + 0.5
    fX = -(fcols - 180.5) * S_TOP * FRONT_K
    core_t = template(fm & (np.abs(fX) < CORE_HALF)[None, :], -CORE_HALF, CORE_HALF)
    pod_lo = CORE_HALF + GROOVE
    pod_m = fm & (fX > pod_lo)[None, :]
    pod_outer = fX[np.nonzero(pod_m.any(0))[0]].max()
    pod_t = template(pod_m, pod_lo, pod_outer)
    ys = np.linspace(L / 2 - 0.02, -2.75, 60)
    core_st, pod_st = [], []
    for y in ys:
        px = 274.0 - y / S_TOP           # top view column
        sx = 273.0 - y / S_SIDE          # side view column
        c = int(np.clip(px, 0, tw - 1))
        col = tm[:, c]
        cr = col & (np.abs(tX) < CORE_HALF)
        pr = col & (tX > pod_lo)
        sc_ = sm[:, int(np.clip(sx, 0, sm.shape[1] - 1))]
        zs = np.nonzero(sc_)[0]
        sel = raw[np.abs(raw[:, 1] - y) < 0.07]
        if cr.any() and len(zs):
            xs = tX[cr]
            ztop = (SIDE_ZC - zs[0]) * S_SIDE
            zbot = (SIDE_ZC - zs[-1] - 1) * S_SIDE
            core_st.append([y, xs.min(), xs.max(), zbot, ztop])
        pp = sel[sel[:, 0] > pod_lo + 0.05]
        if pr.any() and len(pp) > 20:
            xs = tX[pr]
            core_z = np.percentile(pp[:, 2], [2, 98])
            pod_st.append([y, pod_lo, max(xs.max(), pod_lo + 0.05), core_z[0], core_z[1]])
    out = []
    for st in (core_st, pod_st):
        a = np.array(st)
        for k in (1, 2, 3, 4):
            a[:, k] = _runmed(a[:, k], 9)
            a[:, k] = np.convolve(np.pad(a[:, k], 3, mode="edge"), np.ones(7) / 7, mode="valid")
        # hard surface: a few stations (every 6th), straight between; the box a little oversize, the sheet's top and
        # side outlines then cut it exactly
        keep = list(range(0, len(a), 6))
        if keep[-1] != len(a) - 1:
            keep.append(len(a) - 1)
        a = a[keep]
        mx = (a[:, 1] + a[:, 2]) / 2
        hx = (a[:, 2] - a[:, 1]) / 2 * 1.06
        mz = (a[:, 3] + a[:, 4]) / 2
        hz = (a[:, 4] - a[:, 3]) / 2 * 1.04
        a[:, 1], a[:, 2], a[:, 3], a[:, 4] = mx - hx, mx + hx, mz - hz, mz + hz
        a[0, 0] += 0.1
        a[-1, 0] -= 0.1
        out.append(a.tolist())
    core = loft("Core", core_t, out[0])
    pod = loft("Pod_R", pod_t, out[1])
    side = [side_yz(x, y) for x, y in dm.outline_cols(sm, 2.0)]
    for ob, share in ((core, np.abs(tX) < CORE_HALF), (pod, tX > pod_lo)):
        top = [top_xy(x, y) for x, y in dm.outline_cols(tm & share[:, None], 2.0)]
        boolean(ob, prism("top", top, "z", -2, 2), "INTERSECT")
        boolean(ob, prism("side", side, "x", -3, 3), "INTERSECT")
    return core, pod


# ------------------------------------------------------------------ panels from corners marked by hand on the sheet
# How a modeller works from blueprints (the coordinator, 2026-12-23): the corners of the drawn panels were read off
# enlarged, gridded crops of the five views (scratch: crop.py), not by outline tracing. Units: sheet pixels.
#   s = along the ship from the nose (side view x; the top view's x agrees within a pixel)
#   u = out from the centre line (top view: 190.5 - y; front/back view: (180.5 - x) x 0.933, that view is drawn wider)
#   z = down (side and front views' y; 121 is the ship's middle)
# The sheet is not fully self-consistent (it is a painting): where the views disagree the choice is noted.

def P(s, u, z):
    return Vector((u * S_TOP, (273.0 - s) * S_SIDE, (SIDE_ZC - z) * S_SIDE))


# The side hull's cross-section at its widest (s 293-383), corner by corner from the back view (its silhouette there
# is this hull), as (u, z): inner top, top inner, top outer, fin shoulder, outer upper, outer lower, lower facet,
# vent shoulder, bottom outer, bottom inner, inner bottom.
POD_RING = [(37, 54), (55, 36), (92, 46), (120, 72), (166, 103), (166, 133), (125, 158), (92, 181), (77, 212),
            (47, 210), (37, 194)]
# Stations: s, outer u (top view outline: a straight edge from the nose corner (18,129) to (293,24), level to 383,
# in past the fins to the engine block), top z and bottom z (side view: the hull's upper edge runs from (14,104) to
# (237,54); the lower edge from the nose facet to the belly line).
POD_ST = [(12, 40, 104, 124), (18, 61, 101, 132), (47, 72, 95, 160), (122, 101, 80, 182), (200, 131, 62, 198),
          (237, 145, 54, 205), (293, 166, 38, 212), (383, 166, 36, 212), (430, 150, 42, 206), (470, 125, 50, 198),
          (520, 108, 56, 190)]
# The central hull: an eight-sided column (front/back views: flat top to u 24 at z 26, shoulders to u 37 at z 52,
# straight sides, bottom corners at u 30). Stations s, half width u, top z, bottom z (side view top line, top view).
CORE_RING = [(-0.65, 0.0), (0.65, 0.0), (1.0, 0.15), (1.0, 0.92), (0.8, 1.0), (-0.8, 1.0), (-1.0, 0.92), (-1.0, 0.15)]
CORE_ST = [(0, 6, 109, 117), (12, 18, 100, 136), (47, 27, 77, 166), (122, 33, 59, 176), (228, 35.5, 47, 180),
           (268, 35.5, 32, 182), (290, 35.5, 26, 182), (480, 35.5, 26, 182), (510, 35.5, 46, 182),
           (546, 33, 56, 178)]


def ring_loft(name, rings):
    """Closed loft through rings of 3D points (all the same count, same order), capped at both ends."""
    n = len(rings[0])
    verts = [v for r in rings for v in r]
    faces = []
    for s in range(len(rings) - 1):
        a, b = s * n, (s + 1) * n
        for k in range(n):
            faces.append([a + k, a + (k + 1) % n, b + (k + 1) % n, b + k])
    faces.append(list(range(n))[::-1])
    faces.append(list(range((len(rings) - 1) * n, len(rings) * n)))
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def pod_rings():
    u0, u1 = 37.0, 166.0
    z0, z1 = 36.0, 212.0
    rings = []
    for s, uo, zt, zb in POD_ST:
        r = []
        for u, z in POD_RING:
            a = (u - u0) / (u1 - u0)
            b = (z - z0) / (z1 - z0)
            r.append(P(s, u0 + a * (uo - u0), zt + b * (zb - zt)))
        rings.append(r)
    return rings


def core_rings():
    rings = []
    for s, hu, zt, zb in CORE_ST:
        rings.append([P(s, a * hu, zt + b * (zb - zt)) for a, b in CORE_RING])
    return rings


def slab(name, quad, thick):
    """A flat plate through four corners (root front, root rear, tip rear, tip front), `thick` m thick, edges kept."""
    q = [Vector(v) for v in quad]
    n = (q[1] - q[0]).cross(q[3] - q[0]).normalized()
    a = [v + n * thick / 2 for v in q]
    b = [v - n * thick / 2 for v in q]
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in a + b], [], [[0, 1, 2, 3], [7, 6, 5, 4], [0, 4, 5, 1], [1, 5, 6, 2],
                                                   [2, 6, 7, 3], [3, 7, 4, 0]])
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def hex_pts(s, cu, cz, ru, rz, cut=0.42):
    """A flat-sided six-sided outline round (cu, cz): corners cut by `cut` of the half height (the bells' shape)."""
    return [P(s, cu - ru, cz - rz * cut), P(s, cu - ru * 0.55, cz - rz), P(s, cu + ru * 0.7, cz - rz),
            P(s, cu + ru, cz - rz * 0.2), P(s, cu + ru, cz + rz * 0.5), P(s, cu + ru * 0.6, cz + rz),
            P(s, cu - ru * 0.6, cz + rz), P(s, cu - ru, cz + rz * cut)]


def bell(name, cu, cz, ru, rz, s0, s1, depth=24):
    """An engine bell: a six-sided housing from s0 back to s1 with a deep stepped mouth you can look into."""
    ob = ring_loft(name, [hex_pts(s0, cu, cz, ru * 0.92, rz * 0.92), hex_pts(s1 - 6, cu, cz, ru, rz),
                          hex_pts(s1, cu, cz, ru * 0.97, rz * 0.97)])
    mouth = ring_loft("mouth", [hex_pts(s1 - depth, cu, cz, ru * 0.55, rz * 0.55),
                                hex_pts(s1 - 6, cu, cz, ru * 0.74, rz * 0.74),
                                hex_pts(s1 + 4, cu, cz, ru * 0.76, rz * 0.76)])
    boolean(ob, mouth, "DIFFERENCE")
    return ob


def bevel(ob, w=0.018, angle=28):
    m = ob.modifiers.new("bev", "BEVEL")
    m.width = w
    m.segments = 2
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=m.name)
    # the bevel leaves slivers a few mm across where a boolean cut met an edge: fold them away
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.0015)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    bpy.ops.object.shade_flat()


def set_origin(ob, p):
    """The part's pivot (where it turns) at p, the mesh left where it is."""
    ob.data.transform(Matrix.Translation(-p))
    ob.location = p


def panels():
    core = ring_loft("Hull", core_rings())
    pod = ring_loft("Pod_R", pod_rings())
    # Fins, corners from the side view (s, z) and the front view (u): the top view's outer fin reaches u 188 where
    # the front view's lower rod ends at u 145; the side and front views agree on heights, so the lower fin is taken
    # to u 168, just past the hull (Claude's pick between the two).
    fin_u = slab("Fin_UR", [P(355, 101, 54), P(465, 101, 54), P(462, 134, 3), P(430, 134, 3)], 0.07)
    fin_l = slab("Fin_LR", [P(353, 112, 174), P(452, 112, 174), P(464, 168, 222), P(448, 168, 222)], 0.07)
    # Engine bells, two a side hull (back view: hex mouths round u 72 at z 95 and z 155), housings out past the
    # hull's end (side view: to s 548).
    bell_u = bell("Bell_UR", 72, 95, 30, 25, 505, 548)
    bell_l = bell("Bell_LR", 72, 156, 30, 24, 505, 546)
    # Belly plates (side view, dark): a fore plate s 40-150 and an aft one s 232-410 under the central hull.
    belly_f = ring_loft("Belly_F", [[P(40, -26, 168), P(40, 26, 168), P(40, 22, 182), P(40, -22, 182)],
                                    [P(60, -30, 176), P(60, 30, 176), P(60, 26, 200), P(60, -26, 200)],
                                    [P(150, -32, 178), P(150, 32, 178), P(150, 28, 205), P(150, -28, 205)]])
    belly_r = ring_loft("Belly_R", [[P(232, -33, 178), P(232, 33, 178), P(232, 28, 196), P(232, -28, 196)],
                                    [P(300, -33, 180), P(300, 33, 180), P(300, 29, 219), P(300, -29, 219)],
                                    [P(398, -33, 180), P(398, 33, 180), P(398, 29, 219), P(398, -29, 219)],
                                    [P(410, -33, 180), P(410, 33, 180), P(410, 29, 206), P(410, -29, 206)]])
    for ob in (core, pod, fin_u, fin_l, bell_u, bell_l, belly_f, belly_r):
        bevel(ob, 0.012 if ob.name.startswith("Fin") else 0.02)
    # pivots: fins at their root's middle, bells at their front, the side hull at its inner edge's middle
    set_origin(fin_u, (P(355, 101, 54) + P(465, 101, 54)) / 2)
    set_origin(fin_l, (P(353, 112, 174) + P(452, 112, 174)) / 2)
    set_origin(bell_u, P(505, 72, 95))
    set_origin(bell_l, P(505, 72, 156))
    set_origin(pod, P(300, 37, 121))
    bpy.context.view_layer.update()
    for ob in (fin_u, fin_l, bell_u, bell_l):
        ob.parent = pod
        ob.matrix_parent_inverse = pod.matrix_world.inverted()
    mirror_side(pod)
    return core


def mirror_side(pod):
    """The port side hull and its parts: mirrored copies, names R -> L, pivots mirrored."""
    made = {}
    for ob in [pod] + list(pod.children):
        c = ob.copy()
        c.data = ob.data.copy()
        c.name = ob.name[:-1] + "L"
        link(c)
        c.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
        c.data.flip_normals()
        made[ob.name] = c
    for name, c in made.items():
        src = bpy.data.objects[name]
        w = src.matrix_world.copy()
        c.parent = None
        c.matrix_world = Matrix.Scale(-1, 4, (1, 0, 0)) @ w @ Matrix.Scale(-1, 4, (1, 0, 0))
    bpy.context.view_layer.update()
    for name, c in made.items():
        src = bpy.data.objects[name]
        if src.parent is not None:
            w = c.matrix_world.copy()
            c.parent = made[src.parent.name]
            c.matrix_world = w


# ------------------------------------------------------------------ v4 bodies: solid blocks fitted into each other
# The coordinator's reading of the sheet (2026-12-23): each side hull is several solid bodies, not one skin: a tan
# front wedge ending aft in a chevron, a dark middle set in under it (the louvred diamond on the side, the triangle
# from above, the slot forward of it), a larger six-sided rear housing whose front notch grips the middle, a raised
# shoulder on it beside the centre hull (sloped front with the louvred intake, the upper fin on it), and a dark stern
# frame with two big trapezoid engine mouths and a louvred vent outboard. The centre hull: nose cap with a dark
# window, a long tapering back, the cockpit box, a dark louvred deck behind it, a stepped dark stern, the dark chin.
# Each body is the convex hull of its corner points (large flat panels), cut where another fits into it, with real
# gaps between. Corners read by hand off the gridded crops; (s, u, z) sheet pixels as above.

GAP = 0.025    # m: the gap left round a body fitted into another


def hull(name, pts):
    """A closed body: the convex hull of corner points, coplanar triangles merged into flat panels."""
    bm = bmesh.new()
    for p in pts:
        bm.verts.new(p if isinstance(p, Vector) else P(*p))
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1.0), verts=bm.verts, edges=bm.edges)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def grown(ob, d):
    """A copy pushed out along its normals by d m (a cutter that leaves a gap of d)."""
    c = ob.copy()
    c.data = ob.data.copy()
    link(c)
    bm = bmesh.new()
    bm.from_mesh(c.data)
    for v in bm.verts:
        v.co += v.normal * d
    bm.to_mesh(c.data)
    bm.free()
    return c


def cut(ob, cutter, keep=False):
    return boolean(ob, cutter, "DIFFERENCE", remove=not keep)


def ring_at(s, ring, u_out, zt, zb, u0=40.0, u1=166.0, z0=36.0, z1=212.0):
    out = []
    for u, z in ring:
        a = (u - u0) / (u1 - u0)
        b = (z - z0) / (z1 - z0)
        out.append((s, u0 + a * (u_out - u0), zt + b * (zb - zt)))
    return out


# The side hull's own section (without the shoulder): inner top, top facet, fin shoulder, outer point (upper,
# lower), lower facet, vent shoulder, bottom (outer, inner), inner bottom. Back view, u = (180.5 - x) x 0.933.
HOUSING_RING = [(40, 62), (92, 60), (120, 74), (166, 103), (166, 133), (125, 158), (92, 181), (77, 212), (47, 210),
                (40, 194)]
STERN_RING = [(43, 65), (92, 63), (119, 77), (161, 103), (161, 133), (121, 157), (92, 179), (78, 208), (48, 206),
              (43, 191)]   # the dark stern frame: the housing's back face less a 2-3 px rim
DIAMOND = [(205, 117), (257, 76), (300, 102), (300, 130), (255, 160)]   # side view: the dark middle, (s, z)
TOP_TRI = [(204, 127), (284, 157), (248, 92)]                          # top view: the middle seen from above, (s, u)


def side_bodies():
    """The right side hull's bodies, parented to an empty Pod_R at the inner edge's middle (its fold pivot)."""
    parts = {}
    # front wedge: nose to the chevron (top view (197, u129)-(247, u92)-(225, u43); side view top edge (14,104)-(236,54))
    w = [(12, 38, 104), (12, 42, 112), (12, 38, 124),
         *ring_at(18, HOUSING_RING, 61, 101, 132, u0=38), *ring_at(122, HOUSING_RING, 101, 80, 182, u0=38),
         *ring_at(197, HOUSING_RING, 129.5, 63, 200, u0=38), *ring_at(260, HOUSING_RING, 129.5, 56, 204, u0=38)]
    wedge = hull("PodWedge_R", w)
    # rear housing: outer corner u 166 over s 292-420, a steep aft slope (it carries the vent) to u 112, square stern
    h = [*ring_at(200, HOUSING_RING, 150, 54, 206), *ring_at(292, HOUSING_RING, 166, 40, 212),
         *ring_at(420, HOUSING_RING, 166, 40, 210), *ring_at(468, HOUSING_RING, 112, 54, 194),
         *ring_at(520, HOUSING_RING, 110, 56, 190)]
    housing = hull("PodHousing_R", h)
    # The chevrons are straight vertical planes (top view): the wedge ends on (197, u129.5)-(247, u92)-(213, u10),
    # the housing starts on (302, u190)-(251, u92)-(217, u10), so the gap is constant along the inner leg and opens
    # into the dark triangle along the outer one.
    def prism_su(name, poly, z0=-60, z1=300):
        return hull(name, [(s, u, z0) for s, u in poly] + [(s, u, z1) for s, u in poly])
    cut(wedge, prism_su("aft", [(100, 205), (197, 129.5), (247, 92), (213, 10), (700, 10), (700, 205)]))
    cut(housing, prism_su("fore", [(-10, 10), (217, 10), (251, 92), (302, 190), (-10, 190)]))
    # the housing's notch that grips the middle (side view: its front edges (236,54)-(298,100), (298,129)-(233,179))
    cut(housing, hull("socket", [(s, u, z) for s, z in DIAMOND for u in (120, 200)]))
    # dark middle: a flat dark block lying under the skin between the two, never past the line from the wedge's
    # widest corner (197, u129.5) to the housing's (292, u166): its outer face 0.11 m inside that line
    def line_u(s):
        return 129.5 + (min(max(s, 197), 292) - 197) * (166 - 129.5) / (292 - 197)
    mid_pts = []
    for s, z in DIAMOND:
        mid_pts += [(s, 42, z), (s, line_u(s) - 10, z)]
    for (s, u), z in zip(TOP_TRI, (86, 100, 70)):         # the triangle seen from above, 8 px under the skin
        mid_pts.append((s, min(u, line_u(s) - 10), z))
    mid = hull("PodMid_R", mid_pts)
    # the slot forward of the middle (side view s 137-208, z 108-125): a dark recess in the wedge's outer face
    slot = hull("slot", [(137, 60, 108), (137, 160, 108), (137, 60, 125), (137, 160, 125),
                         (210, 60, 106), (210, 170, 106), (210, 60, 127), (210, 170, 127)])
    slot_in = hull("PodSlot_R", [(139, 60, 109), (139, 96, 109), (139, 60, 124), (139, 96, 124),
                                 (209, 60, 107), (209, 118, 107), (209, 60, 126), (209, 118, 126)])
    cut(wedge, slot)
    # shoulder: the raised block beside the centre hull (back view top (u40-92, z36-46)), sloped front
    # (side view s 268 low to s 318 high; top view outer front corner further aft), the upper fin on it
    shoulder = hull("PodShoulder_R", [(266, 40, 64), (292, 118, 76), (316, 40, 38), (330, 92, 48), (334, 118, 64),
                                      (516, 40, 42), (516, 92, 52), (516, 118, 66), (516, 40, 64), (516, 118, 76)])
    intake = hull("intake", [(262, 52, 61), (279, 106, 71), (284, 52, 44), (299, 106, 53),
                             (290, 52, 61), (307, 106, 71), (312, 52, 44), (327, 106, 53)])
    cut(shoulder, intake)
    louvre = hull("PodIntake_R", [(285, 56, 58), (299, 102, 68), (303, 56, 47), (316, 102, 56),
                                  (292, 56, 58), (306, 102, 68), (310, 56, 47), (323, 102, 56)])
    # stern: a pocket in the housing's back face holding a dark frame (set 0.06 m in), two trapezoid engine mouths
    # filling it, one over the other (back view), and the louvred vent outboard
    pocket = hull("pocket", ring_at(508, STERN_RING, 110, 56, 190)
                  + [(s, u, z) for s, u, z in ring_at(540, [(44, 66), (92, 64), (118, 78), (150, 101), (150, 135),
                                                            (118, 158), (92, 178), (78, 200), (50, 198), (44, 186)],
                                                       110, 56, 190)])
    frame = hull("PodStern_R", [(s - 2, u, z) for s, u, z in ring_at(510, STERN_RING, 110, 56, 190)]
                 + ring_at(514, [(46, 68), (92, 66), (118, 80), (148, 102), (148, 134), (118, 156), (92, 176),
                                 (78, 198), (50, 196), (46, 184)], 110, 56, 190))
    cut(housing, pocket)
    parts.update(wedge=wedge, housing=housing, mid=mid, slot=slot_in, shoulder=shoulder, intake=louvre, stern=frame)
    return parts


UPPER_MOUTH = [(109, 88), (77, 65), (58, 64), (40, 88), (45, 110), (103, 110)]   # back view, (u, z)
LOWER_MOUTH = [(109, 132), (45, 132), (40, 152), (66, 180), (103, 165)]
# the louvred vent outboard: in the housing's aft outer slope (side view s 448-475, z 100-145; back view u 126-152)
VENT_OUT = [(423, 163, 94), (423, 163, 148), (464, 117, 121)]   # a triangle on the steep aft slope


def mouth(name, outline, s0=500, s1=546, depth=26):
    """A trapezoid engine mouth: a housing out past the stern with a deep stepped opening you can look into."""
    cu = sum(u for u, z in outline) / len(outline)
    cz = sum(z for u, z in outline) / len(outline)

    def scaled(k, s):
        return [P(s, cu + (u - cu) * k, cz + (z - cz) * k) for u, z in outline]
    ob = hull(name, scaled(1.12, s0) + scaled(1.16, s1 - 8) + scaled(1.1, s1))   # filling the frame edge to edge
    hole = hull("hole", scaled(0.8, s1 - depth) + scaled(0.94, s1 + 4))
    cut(ob, hole)
    return ob


CENTRE_RING = [(-0.5, 0.0), (0.5, 0.0), (1.0, 0.33), (1.0, 0.86), (0.72, 1.0), (-0.72, 1.0), (-1.0, 0.86),
               (-1.0, 0.33)]


def centre_bodies():
    parts = {}
    # the long tapering back: nose to stern, top from the side view's upper line, half width from the top view
    # front view: broad and six-sided, narrow at the top (the box, u 24) widening to shoulders (u 46) that the side
    # hulls overlap, so the grooves between are thin and dark
    st = [(12, 20, 100, 136), (47, 32, 78, 166), (122, 42, 60, 176), (228, 46, 48, 180), (520, 46, 48, 182),
          (540, 40, 56, 178)]
    pts = []
    for s, hu, zt, zb in st:
        for a, b in CENTRE_RING:
            pts.append((s, a * hu, zt + b * (zb - zt)))
    core = hull("Hull", pts)
    # nose cap: the front 0.5 m as its own cap with a dark window on its upper face (front view: z 85-110)
    cap = hull("HullNose", [(0, -6, 109), (0, 6, 109), (0, -6, 118), (0, 6, 118),
                            *[(s, a * hu * 1.04, zt - 2 + b * (zb - zt + 2)) for s, hu, zt, zb in st[:2]
                              for a, b in CENTRE_RING]])
    cut(core, grown(cap, GAP))
    win = hull("HullNoseGlass", [(13, -15, 102), (13, 15, 102), (46, -26, 79), (46, 26, 79),   # the big trapezoid window
                                 (15, -15, 106), (15, 15, 106), (48, -26, 83), (48, 26, 83)])
    # the dark chin under the nose (side view s 30-150, z 165-200), part of the hull
    chin = hull("HullChin", [(34, -16, 160), (34, 16, 160), (40, -14, 182), (40, 14, 182),
                             (150, -30, 172), (150, 30, 172), (150, -26, 205), (150, 26, 205),
                             (60, -26, 200), (60, 26, 200)])
    # cockpit box (top view s 250-395, side view top z 25), sloped front with the glass
    box = hull("HullBox", [(250, -24, 50), (250, 24, 50), (272, -22, 27), (272, 22, 27),
                           (392, -24, 26), (392, 24, 26), (392, -26, 50), (392, 26, 50)])
    glass = hull("HullBoxGlass", [(253, -18, 47), (253, 18, 47), (267, -17, 29), (267, 17, 29),
                                  (290, -17, 26), (290, 17, 26), (290, -18, 46), (290, 18, 46)])
    # dark louvred deck behind it (top view s 395-520), set down between the hull's rails
    deck_cut = hull("deckcut", [(396, -27, 40), (396, 27, 40), (520, -27, 40), (520, 27, 40),
                                (396, -27, 10), (396, 27, 10), (520, -27, 10), (520, 27, 10)])
    cut(core, deck_cut)
    deck = hull("HullDeck", [(398, -25, 46), (398, 25, 46), (518, -25, 46), (518, 25, 46),
                             (398, -25, 58), (398, 25, 58), (518, -25, 58), (518, 25, 58)])
    # stepped dark stern (back view: the centre column dark, in steps)
    # stepped dark stern: three panels down the centre column, each stepped back from the one above (back view)
    stern = hull("HullStern", [(s, u, z) for s in (516, 540) for u in (-34, 34) for z in (50, 96)])
    stern2 = hull("HullStern2", [(s, u, z) for s in (516, 532) for u in (-40, 40) for z in (100, 146)])
    stern3 = hull("HullStern3", [(s, u, z) for s in (516, 526) for u in (-36, 36) for z in (150, 180)])
    cut(core, hull("sternpocket", [(s, u, z) for s in (512, 600) for u in (-41, 41) for z in (52, 182)]))
    parts.update(core=core, cap=cap, win=win, chin=chin, box=box, glass=glass, deck=deck, stern=stern, stern2=stern2, stern3=stern3)
    return parts


DARK = ("Mid", "Slot", "Intake", "Stern", "Glass", "Chin", "Deck", "Vent", "Bell")


def material(dark):
    name = "dark" if dark else "hull"
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = (0.16, 0.16, 0.17, 1) if dark else (0.62, 0.60, 0.56, 1)
    return m


def bodies():
    side = side_bodies()
    centre = centre_bodies()
    fin_u = slab("Fin_UR", [P(355, 101, 56), P(465, 101, 56), P(462, 134, 3), P(430, 134, 3)], 0.07)
    fin_l = slab("Fin_LR", [P(353, 112, 174), P(452, 112, 174), P(464, 168, 222), P(448, 168, 222)], 0.07)
    bell_u = mouth("Bell_UR", UPPER_MOUTH)
    bell_l = mouth("Bell_LR", LOWER_MOUTH)
    vent = hull("PodVent_R", [(s - 2, u - 14, z) for s, u, z in VENT_OUT] + [(s - 2, u - 4, z) for s, u, z in VENT_OUT])
    cut(side["housing"], hull("ventcut", [(s, u - 8, z) for s, u, z in VENT_OUT] + [(s + 4, u + 20, z) for s, u, z in VENT_OUT]))
    belly = ring_loft("Belly", [[P(232, -33, 176), P(232, 33, 176), P(232, 28, 196), P(232, -28, 196)],
                                [P(300, -33, 176), P(300, 33, 176), P(300, 29, 219), P(300, -29, 219)],
                                [P(398, -33, 176), P(398, 33, 176), P(398, 29, 219), P(398, -29, 219)],
                                [P(410, -33, 176), P(410, 33, 176), P(410, 29, 206), P(410, -29, 206)]])
    every = list(side.values()) + list(centre.values()) + [fin_u, fin_l, bell_u, bell_l, vent, belly]
    for ob in every:
        ob.data.materials.append(material(any(k in ob.name for k in DARK)))
        bevel(ob, 0.008 if ("Fin" in ob.name or "Glass" in ob.name) else 0.016)
    pivots = {fin_u: (P(355, 101, 56) + P(465, 101, 56)) / 2, fin_l: (P(353, 112, 174) + P(452, 112, 174)) / 2,
              bell_u: P(500, 75, 88), bell_l: P(500, 75, 150), belly: P(232, 0, 176)}
    for ob, p in pivots.items():
        set_origin(ob, p)
    pod = link(bpy.data.objects.new("Pod_R", None))
    pod.location = P(300, 38, 121)
    bpy.context.view_layer.update()
    for ob in list(side.values()) + [fin_u, fin_l, bell_u, bell_l, vent]:
        w = ob.matrix_world.copy()
        ob.parent = pod
        ob.matrix_world = w
    bpy.context.view_layer.update()
    mirror_tree(pod)
    return centre["core"]


def mirror_tree(root):
    """The port side: a mirrored copy of root and everything under it, names _R -> _L."""
    M = Matrix.Scale(-1, 4, (1, 0, 0))
    made = {}
    for ob in [root] + list(root.children_recursive):
        c = ob.copy()
        if ob.data is not None:
            c.data = ob.data.copy()
            c.data.transform(M)
            c.data.flip_normals()
        c.name = ob.name[:-1] + "L"
        link(c)
        c.parent = None
        made[ob.name] = c
    for name, c in made.items():
        c.matrix_world = M @ bpy.data.objects[name].matrix_world @ M
    bpy.context.view_layer.update()
    for name, c in made.items():
        src = bpy.data.objects[name]
        if src.parent is not None:
            w = c.matrix_world.copy()
            c.parent = made[src.parent.name]
            c.matrix_world = w


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if STAGE == "panels":
        return panels()
    if STAGE == "all":
        return bodies()
    if STAGE == "vhull":
        core, pod = body()
    elif STAGE == "loft":
        core, pod = lofted()
    else:
        return panels()
    mirror_copy(pod, "Pod_L")
    return core


def look(out):
    """Orthographic workbench renders of the five sheet views, stacked beside the sheet's own pictures."""
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL" if any(o.active_material for o in sc.objects if o.type == "MESH") else "SINGLE"
    sc.display.shading.single_color = (0.75, 0.68, 0.55)
    sc.display.shading.show_cavity = True
    sc.display.shading.cavity_type = "BOTH"
    sc.render.film_transparent = True
    cam = link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    cam.data.type = "ORTHO"
    sc.camera = cam
    views = {  # name: (camera direction from the ship, up, ortho scale, pixels w x h like the sheet's view)
        "front": (Vector((0, 1, 0)), Vector((0, 0, 1)), 361 * S_TOP * FRONT_K, (361, 228)),
        "left": (Vector((-1, 0, 0)), Vector((0, 0, 1)), 546 * S_SIDE, (546, 227)),
        "top": (Vector((0, 0, 1)), Vector((1, 0, 0)), 548 * S_TOP, (548, 380)),
        "right": (Vector((1, 0, 0)), Vector((0, 0, 1)), 546 * S_SIDE, (546, 227)),
        "back": (Vector((0, -1, 0)), Vector((0, 0, 1)), 361 * S_TOP * FRONT_K, (361, 228)),
    }
    for name, (d, up, ortho, (w, h)) in views.items():
        sc.render.resolution_x = w * 2
        sc.render.resolution_y = h * 2
        cam.data.ortho_scale = ortho
        cam.location = d * 20.0
        z = d.normalized()
        x = up.cross(z).normalized()
        y = z.cross(x)
        cam.matrix_world = Matrix((x, y, z)).transposed().to_4x4()
        cam.location = d * 20.0
        if name == "left":
            cam.location += Vector((0, 0, (SIDE_ZC - h / 2.0) * S_SIDE))
        if name in ("front", "back"):
            cam.location += Vector((0, 0, (FRONT_ZC - h / 2.0) * S_SIDE))
        if name == "top":
            cam.location += Vector(((TOP_C - h / 2.0) * S_TOP, 0, 0))
        cam.data.clip_end = 60
        sc.render.filepath = os.path.join(out, "v4_" + name + ".png")
        bpy.ops.render.render(write_still=True)
    print("LOOK", out)


if __name__ == "__main__":
    hull = build()
    print("TRIS", sum(len(p.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for p in o.data.polygons))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "dune_ship_v4.blend"))
    if LOOK:
        look(LOOK)
