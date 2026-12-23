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


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    core, pod = lofted() if STAGE != "vhull" else body()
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
