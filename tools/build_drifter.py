# The Drifter (the user, 2026-12-23: "Can you make the ship models way better, with moving parts"), built from the
# user's turnaround sheet 00: every body is the convex hull of corners read by hand off gridded crops of the five
# views, recesses cut in, slats, engine mouths, fins and legs as real geometry. Replaces the trials in
# build_drifter_v4.py (its header tells what was tried).
#   blender -b --factory-startup --python tools/build_drifter.py -- [--look <dir>]
# writes art/ship/fleet/dune_ship/v5/dune_ship_v5.blend; then tools/bake_drifter.py paints and exports it.
# Corners are (s, u, z) in sheet pixels: s along from the nose (side view x), u out from the centre line (top view),
# z down (side view y, 121 the middle). The top view draws the chevron ~10 px further forward than the side view and
# the housing's aft corner ~30 px: the model takes the middle. Frame: nose +Y, up +Z, the ship's right +X.
import bpy, bmesh, math, os, sys
from mathutils import Matrix, Vector

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
ART = os.path.join(ROOT, "art", "ship", "fleet", "dune_ship", "v5")
K = 6.0 / 546.0     # m a pixel (the fleet row's 6 m)
# material slots, read by the bake; edge_*: the worn bevels
ROLES = ["tan", "dark", "black", "glass", "glow", "steel", "edge_tan", "edge_dark", "edge_steel", "edge_black"]
COL = {"tan": (0.62, 0.53, 0.40), "dark": (0.17, 0.17, 0.18), "black": (0.05, 0.05, 0.055),
       "glass": (0.10, 0.13, 0.16), "glow": (0.9, 0.55, 0.2), "steel": (0.32, 0.32, 0.33), "edge_tan": (0.75, 0.66, 0.52), "edge_dark": (0.3, 0.3, 0.31),
       "edge_steel": (0.42, 0.42, 0.43), "edge_black": (0.1, 0.1, 0.1)}


def P(s, u, z):
    return Vector((u * K, (273.0 - s) * K, (121.0 - z) * K))


def role(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = (*COL[name], 1)
    return m


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def hull(name, pts, mat="tan"):
    """A closed body: the convex hull of the corners, flat panels merged."""
    bm = bmesh.new()
    for p in pts:
        bm.verts.new(p if isinstance(p, Vector) else P(*p))
    r = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=list({v for v in r["geom_interior"] if isinstance(v, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1.5), verts=bm.verts, edges=bm.edges)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(role(mat))
    return link(bpy.data.objects.new(name, me))


def both(pts):
    """The corners and their mirror across the centre line."""
    return list(pts) + [(s, -u, z) for s, u, z in pts]


def cut(ob, cutter):
    """Take the cutter out of ob; the new walls and floor keep the cutter's material."""
    m = ob.modifiers.new("b", "BOOLEAN")
    m.operation = "DIFFERENCE"
    m.solver = "EXACT"
    m.material_mode = "TRANSFER"
    m.object = cutter
    apply_mod(ob, m)
    bpy.data.objects.remove(cutter)
    if not ob.data.polygons:
        raise RuntimeError("cut left %s empty" % ob.name)
    return ob


def apply_mod(ob, m):
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=m.name)


def quad_frame(q, out):
    n = (q[1] - q[0]).cross(q[2] - q[0]).normalized()
    if n.dot(out) < 0:
        n = -n
    return n


def recess(ob, quad, out, depth, mat="black", taper=1.0):
    """A recess with the outline `quad` (flat, corners in order) sunk `depth` px into ob, seen from `out`."""
    q = [P(*p) for p in quad]
    n = quad_frame(q, Vector(out))
    c = sum(q, Vector()) / len(q)
    cut(ob, hull("cutter", [c + (p - c) * 1.0 + n * 0.12 for p in q] +
                 [c + (p - c) * taper - n * depth * K for p in q], mat))


def slats(quad, out, count, depth, mat="dark", fill=0.5, thick=3.0, lean=0.0, along=0):
    """Bars across the recess, from edge 0-1 to edge 3-2 (along=1: from 1-2 to 0-3), their tops `depth` px down."""
    q = [P(*p) for p in quad]
    if along:
        q = q[1:] + q[:1]
    n = quad_frame(q, Vector(out))
    obs = []
    for i in range(count):
        a, b = (i + 0.5 - fill / 2) / count, (i + 0.5 + fill / 2) / count
        e = [q[0].lerp(q[1], a), q[0].lerp(q[1], b), q[3].lerp(q[2], b), q[3].lerp(q[2], a)]
        t = [e[0], e[1] - n * lean * K, e[2] - n * lean * K, e[3]]
        obs.append(hull("slat", [p - n * depth * K for p in t] + [p - n * (depth + thick) * K for p in t], mat))
    return obs


def bevel(ob, w=0.018, angle=9):
    # folds too slight to bevel stay hard, so no big face shades into its neighbour
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for e in bm.edges:
        if len(e.link_faces) == 2 and 0.001 < e.calc_face_angle(0) < math.radians(angle):
            e.smooth = False
    bm.to_mesh(ob.data)
    bm.free()
    m = ob.modifiers.new("bev", "BEVEL")
    m.width = w
    m.segments = 1
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    m.use_clamp_overlap = True
    first = ob.data.materials[0].name
    if "edge_" + first in ROLES:
        ob.data.materials.append(role("edge_" + first))
        m.material = len(ob.data.materials) - 1
    apply_mod(ob, m)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0015)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.0015)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


def join(name, obs, w=0.019):
    """Bevel each body and make one object of them (big faces keep flat normals, bevels turn between them)."""
    for o in obs:
        if o.name.startswith("slat"):
            continue
        bevel(o, w)
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob = obs[0]
    ob.name = name
    ob.data.name = name
    face_normals(ob)
    return ob


def face_normals(ob):
    """Panels dead flat; each bevel turns from the panel on one side to the panel on the other (a corner of a bevel
    takes the normal of the biggest panel meeting it there)."""
    me = ob.data
    edge = {i for i, m in enumerate(me.materials) if m.name.startswith("edge_")}
    best = {}
    for p in me.polygons:
        p.use_smooth = True
        if p.material_index not in edge:
            for v in p.vertices:
                if v not in best or best[v][0] < p.area:
                    best[v] = (p.area, p.normal.copy())
    out = [None] * len(me.loops)
    for p in me.polygons:
        for li, v in zip(p.loop_indices, p.vertices):
            n = best[v][1] if p.material_index in edge and v in best else p.normal
            out[li] = tuple(n if n.dot(p.normal) > 0.2 else p.normal)
    me.normals_split_custom_set(out)


def pivot(ob, p):
    ob.data.transform(Matrix.Translation(-p))
    ob.location = p


# ------------------------------------------------------------------ the right side hull

SIDE = (1, 0, 0)
FRONT = (0, 1, 0)
BACK = (0, -1, 0)
TOP = (0, 0, 1)
DOWN = (0, 0, -1)

# the belt's louvred recess between the wedge and the housing (side view), and the louvres in it
LOUVRE = [(231, 134.6, 111.5), (288, 155.7, 111.5), (288, 155.7, 124.5), (231, 134.6, 124.5)]
SLOT = [(134, 104.7, 112.3), (195, 127.3, 112.3), (195, 127.3, 124.5), (134, 104.7, 124.5)]
INTAKE = [(277, 57, 57), (304, 57, 40.5), (318, 89, 48.5), (301, 109, 68)]
KEEL_IN = [(231.5, 52, 183), (231.5, 84, 183), (246.5, 77, 209), (246.5, 54, 209)]


def side_hull():
    # front wedge: a long flat-sided spear; its aft end two planes meeting in the chevron's point at (252, 92)
    wedge = hull("wedge", [
        (13, 40, 107), (13, 40, 131), (17, 60, 110), (17, 60, 129), (15, 48, 105),
        (201, 129.5, 108), (201, 129.5, 128), (252, 92, 76), (250, 101, 160),
        (232.5, 50, 55), (231.5, 42.5, 61), (227, 72, 178), (227, 56, 176), (231.5, 42.5, 130)])
    # the slot in the wedge's belt, two rails in it
    recess(wedge, SLOT, SIDE, 9)
    rails = slats(SLOT, SIDE, 2, 3.5, "dark", 0.34, 4, along=1)
    # rear housing: front edge one straight line up to the belt, belt at u 166, aft edge drawn in toward the stern
    housing = hull("housing", [
        (231.5, 42.5, 54.5), (231.5, 42.5, 120), (297, 166, 101), (297, 166, 131), (229, 72, 178), (229, 47, 178),
        (300, 117, 75), (402, 166, 101), (402, 166, 131), (470, 117, 75), (524, 94, 66), (524, 43, 60),
        (300, 126, 158), (440, 126, 158), (512, 95, 166), (516, 88, 190), (516, 47, 190), (300, 92, 186),
        (460, 92, 186)])
    # stern: a deep black pocket behind a thin tan rim, following the aft edge
    rim = [(402, 159.5, 106.5), (402, 159.5, 126), (512, 92, 160), (516, 83, 184), (516, 40, 184), (524, 40, 96), (524, 48, 67),
           (524, 91, 72)]
    pocket = [P(s - 26, u, z) for s, u, z in rim] + [P(s + 90, u, z) for s, u, z in rim]
    cut(housing, hull("pocket", pocket, "black"))
    # dark middle lying in the diamond, 5 px under the line between the wedge's corner and the housing's
    mid = hull("mid", [
        (200, 125, 107.5), (200, 125, 128.5), (293, 158.6, 106), (293, 158.6, 129), (253, 90, 80), (251, 100, 156),
        (306, 158.6, 107), (306, 158.6, 125), (270, 92, 82), (268, 100, 154), (200, 60, 107.5), (200, 60, 128.5)], "steel")
    recess(mid, LOUVRE, SIDE, 9)
    # the raised shoulder beside the centre hull, its sloped front open as the louvred intake
    shoulder = hull("shoulder", [
        (246, 52, 55), (246, 43, 60), (305, 51, 37.5), (322, 93, 46), (299, 118, 76), (302, 43, 48),
        (516, 51, 46), (516, 43, 54), (524, 51, 60), (524, 43, 62), (516, 93, 54), (512, 108, 72), (524, 93, 64), (480, 116, 75)])
    recess(shoulder, INTAKE, (0, 0.6, 0.8), 10)
    ins = slats(INTAKE, (0, 0.6, 0.8), 6, 3, "dark", 0.42, 5, 2.0, along=1)
    # the keel under it, its sloped front the lower intake
    keel = hull("keel", [(228, 47, 180), (228, 90, 180), (249, 49, 212), (249, 80, 212), (408, 49, 212), (408, 80, 212),
                         (456, 49, 192), (456, 92, 188), (300, 96, 182), (440, 96, 182), (300, 47, 170), (440, 47, 170)])
    recess(keel, KEEL_IN, (0, 0.8, -0.3), 8)
    kins = slats(KEEL_IN, (0, 0.8, -0.3), 5, 2, "dark", 0.42, 5)
    recess(keel, DOOR_R, DOWN, 5)
    # fairings the fins stand on (side view: long rounded bars at z 56 and z 177)
    f_up = hull("fair_u", [(352, 97, 56), (362, 93, 51), (362, 103, 60), (448, 93, 51), (448, 103, 60), (456, 97, 56),
                           (362, 104, 55), (448, 104, 55), (362, 92, 58), (448, 92, 58)])
    f_lo = hull("fair_l", [(352, 110, 176), (364, 116, 173), (364, 105, 181), (446, 116, 173), (446, 105, 181),
                           (452, 111, 177), (364, 106, 170), (446, 106, 170)])
    # stern: the vent on the oblique floor and the two blocks the engine mouths stand on
    vq = [(422, 150, 107), (464, 126, 97), (464, 126, 139), (422, 150, 127)]
    vent = hull("vent", [(s - 5 + d, u + 0.0, z) for d in (0, -26) for s, u, z in
                         [(417, 153, 104), (468, 123.5, 94), (468, 123.5, 142), (417, 153, 130)]], "steel")
    recess(vent, [(s - 5, u, z) for s, u, z in vq], (1, -0.5, 0), 7)
    vsl = slats([(s - 5, u, z) for s, u, z in vq], (1, -0.5, 0), 5, 2, "dark", 0.45, 4, 1.5, along=1)
    # the dark ends of the shoulder and of the housing's lower part (side view: grey past the tan)
    blocks = [hull("cap_u", [(508, 53, 48.5), (508, 91, 56), (508, 93, 66), (508, 45, 56), (508, 45, 70), (536, 53, 51), (536, 89, 57.5),
                             (536, 91, 66), (536, 47, 57), (536, 47, 70), (508, 93, 74)], "dark"),
              hull("cap_l", [(500, 94, 166), (500, 87, 187.5), (500, 49, 187.5), (520, 91, 168), (522, 85, 187), (522, 50, 187), (500, 50, 172),
                             (520, 50, 172)], "steel")]
    for outline, s0, s1 in ((UPPER, 440, 520), (LOWER, 440, 513)):
        blocks.append(hull("block", scaled(outline, 1.16, s0) + scaled(outline, 1.2, s1 - 6) + scaled(outline, 1.16, s1), "dark"))
    bodies = [housing, wedge, mid, shoulder, keel, f_up, f_lo, vent] + blocks + rails + ins + kins + vsl
    return join("Pod_R", bodies)


UPPER = [(109, 88), (77, 65), (58, 64), (43, 90), (50, 109), (104, 109)]    # back view, (u, z): the engine mouths
LOWER = [(109, 134), (50, 134), (43, 146), (56, 176), (68, 178), (106, 158)]


def scaled(outline, k, s):
    cu = sum(u for u, z in outline) / len(outline)
    cz = sum(z for u, z in outline) / len(outline)
    return [P(s, cu + (u - cu) * k, cz + (z - cz) * k) for u, z in outline]


def bell(name, outline, s0, s1):
    """An engine mouth on its own pivot: a stepped collar round a deep opening, its floor the glow."""
    ob = hull(name, scaled(outline, 1.06, s0) + scaled(outline, 1.1, s1 - 5) + scaled(outline, 1.04, s1), "steel")
    cut(ob, hull("step", scaled(outline, 0.86, s1 - 7) + scaled(outline, 0.9, s1 + 8), "dark"))
    cut(ob, hull("hole", scaled(outline, 0.56, s1 - 26) + scaled(outline, 0.72, s1 + 8), "black"))
    floor = hull("slat_floor", scaled(outline, 0.60, s1 - 25) + scaled(outline, 0.60, s1 - 28), "glow")
    ob = join(name, [ob, floor], 0.014)
    pivot(ob, sum(scaled(outline, 1, s0), Vector()) / len(outline))
    return ob


def fin(name, root, tip, thick):
    """A tapered blade: root and tip (front, rear) corners, thick at the root's middle, thin at the edges."""
    a, b = P(*root[0]), P(*root[1])
    c, d = P(*tip[1]), P(*tip[0])
    n = (b - a).cross(d - a).normalized()
    pts = []
    for e0, e1, t in ((a, b, thick), (d, c, thick * 0.62)):
        for f, h in ((0.0, 0.3), (0.16, 1.0), (0.9, 1.0), (1.0, 0.35)):
            p = e0.lerp(e1, f)
            pts += [p + n * t * h / 2, p - n * t * h / 2]
    ob = join(name, [hull(name, pts)], 0.01)
    pivot(ob, a.lerp(b, 0.55))
    return ob


# ------------------------------------------------------------------ the centre hull

DOOR_F = [(96, -13, 194.4), (96, 13, 194.4), (146, 13, 203.6), (146, -13, 203.6)]
DOOR_R = [(318, 54, 212), (318, 76, 212), (384, 76, 212), (384, 54, 212)]


def centre():
    obs = []
    # nose and long back
    nose = hull("nose", both([
        (2, 15, 113), (2, 15, 116), (45, 21, 79), (45, 31, 90), (28, 29, 112), (26, 28, 128), (36, 24, 172), (54, 26, 172),
        (54, 33, 92), (54, 33, 130), (54, 21.5, 76), (20, 26, 113)]))
    back = hull("back", both([
        (54, 21.5, 76), (54, 33, 92), (54, 33, 130), (54, 27, 172), (138, 26, 53), (138, 40, 68), (256, 29, 44),
        (256, 41, 57), (393, 31, 45), (393, 41, 57), (393, 35, 110), (256, 35, 110), (138, 35, 110), (393, 28, 172),
        (138, 28, 172)]))
    recess(nose, [(9.5, -9.5, 108.2), (9.5, 9.5, 108.2), (41, 14, 82.2), (41, -14, 82.2)], (0, 0.6, 0.8), 3, "glass", 0.92)
    for k in (1, -1):
        recess(nose, [(19, 20.5 * k, 104), (44, 24.5 * k, 83.5), (43.5, 29.0 * k, 89), (27, 26 * k, 106)],
               (k, 0.4, 0.3), 2.5, "glass", 0.9)
    # the dark chin and keel under them
    chin = hull("chin", both([
        (34, 25, 136), (54, 29, 174), (160, 36, 196), (184, 36, 170), (184, 36, 130), (120, 36, 130), (40, 25, 130)]), "dark")
    lip = hull("lip", both([
        (38, 20, 174), (40, 18, 182), (148, 27, 204), (164, 29, 192), (164, 31, 182), (54, 24, 172)]), "dark")
    recess(lip, DOOR_F, DOWN, 5)
    under = hull("under", both([
        (150, 31, 150), (160, 31, 191), (240, 31, 207), (400, 31, 207), (240, 39, 178), (440, 39, 178), (440, 31, 200),
        (150, 36, 130), (440, 38, 120)]), "dark")
    belly = hull("belly", both([(274, 26, 206), (286, 23, 218.5), (365, 23, 218.5), (377, 26, 206)]), "dark")
    # cockpit box
    box = hull("box", both([(250, 27, 46), (298, 22, 26), (388, 23.5, 29.5), (393, 31.5, 46), (292, 33, 46), (393, 24, 32)]))
    recess(box, [(256.5, -13, 43.2), (256.5, 13, 43.2), (291, 13, 28.9), (291, -13, 28.9)], (0, 0.5, 0.8), 4, "glass", 0.94)
    # dark deck behind the box, falling a little to the stern, its louvred well
    deck = hull("deck", both([
        (386, 40, 49), (386, 40, 120), (386, 27, 42), (522, 25, 50), (522, 29, 62), (522, 31, 78), (516, 19, 119)]), "dark")
    well = [(396, -19, 42.6), (396, 19, 42.6), (488, 16.5, 47.9), (488, -16.5, 47.9)]
    recess(deck, well, TOP, 8)
    dsl = slats([(394, -18.5, 42.6), (394, 18.5, 42.6), (452, 17.5, 45.8), (452, -17.5, 45.8)], TOP, 7, 3, "steel", 0.42, 4, along=1)
    plate = hull("plate", both([(456, 16, 49), (485, 14, 50.8), (456, 16, 56), (485, 14, 57)]), "steel")
    # stern column: two trapezoids pinched at the middle, each with a sunk panel (back view)
    low = hull("low", both([(430, 34, 120), (516, 19, 122), (522, 30, 173), (518, 30, 188), (496, 32, 206), (430, 33, 206)]), "dark")
    # dark flanks behind the grooves: what shows between the hulls, and what is bared when they part in a fold
    flank = hull("flank", both([(44, 35, 112), (44, 35, 128), (70, 45, 102), (130, 45, 86), (240, 45, 66), (500, 45, 66),
                                (500, 45, 170), (240, 45, 172), (130, 40, 160), (70, 36, 140)]), "dark")
    p1 = hull("p1", both([(516, 27, 77), (527, 27, 78), (522, 17, 117), (510, 17, 119)]), "steel")
    recess(p1, [(526.2, -18.5, 84), (526.2, 18.5, 84), (522.5, 10, 111), (522.5, -10, 111)], BACK, 3, "dark")
    p2 = hull("p2", both([(510, 17, 123), (521, 17, 124), (527, 28, 172), (516, 28, 173)]), "dark")
    recess(p2, [(522.3, -10.5, 134), (522.3, 10.5, 134), (526.2, 15.5, 165), (526.2, -15.5, 165)], BACK, 3, "black")
    p3 = hull("p3", both([(500, 19, 180), (521, 19, 180), (504, 23, 207), (490, 23, 207)]), "dark")
    recess(p3, [(517.2, -11, 186), (517.2, 11, 186), (506.5, 15, 203), (506.5, -15, 203)], (0, -1, -0.5), 3, "black")
    obs = [back, nose, chin, lip, under, belly, box, deck, low, p1, p2, p3, plate, flank] + dsl
    return join("Hull", obs)


# ------------------------------------------------------------------ doors, legs, louvres

def door(name, quad, side=0):
    q = [P(*p) for p in quad]
    n = quad_frame(q, Vector(DOWN))
    c = sum(q, Vector()) / 4
    q = [c + (p - c) * 0.95 for p in q]
    ob = join(name, [hull(name, [p - n * 0.004 for p in q] + [p - n * 0.034 for p in q], "dark" if side == 0 else "tan")], 0.008)
    # hinge: the front edge (nose) or the outer edge (keels)
    pivot(ob, (q[0] + q[1]) / 2 if side == 0 else (q[1] + q[2]) / 2)
    return ob


def leg(name, s, u, z, h=46):
    """A strut with a foot, drawn standing under (s, u, z) and then stowed h px up inside the hull (so the ship's box
    is the closed ship's); the rig slides it back down (ShipRig.LEGS)."""
    st = hull("strut", [(s + ds, u + du, zz) for zz, r in ((z - 6, 4.2), (z + h - 12, 4.2)) for ds in (-r, r) for du in (-r, r)], "dark")
    pi = hull("piston", [(s + ds, u + du, zz) for zz, r in ((z + h - 14, 2.6), (z + h - 3, 2.6)) for ds in (-r, r) for du in (-r, r)], "steel")
    br = hull("brace", [(s + 16 + ds, u + du, z - 4) for ds in (-2, 2) for du in (-2, 2)] +
              [(s + 3 + ds, u + du, z + h - 16) for ds in (-2, 2) for du in (-2, 2)], "steel")
    ft = hull("foot", [(s + ds, u + du, zz) for zz, a, b in ((z + h - 4, 7, 5), (z + h, 11, 8)) for ds in (-a, a) for du in (-b, b)], "dark")
    ob = join(name, [st, pi, br, ft], 0.008)
    pivot(ob, P(s, u, z))
    ob.location = P(s, u, z - h)
    return ob


def louvre():
    ob = join("Louvre_R", slats(LOUVRE, SIDE, 7, 2.0, "dark", 0.46, 3.0, 1.0), 0.006)
    q = [P(*p) for p in LOUVRE]
    pivot(ob, sum(q, Vector()) / 4)
    n = quad_frame(q, Vector(SIDE))
    glow = hull("VentGlow_R", [p - n * 5.4 * K for p in q] + [p - n * 6.2 * K for p in q], "glow")
    glow = join("VentGlow_R", [glow], 0.001)
    pivot(glow, sum(q, Vector()) / 4)
    return ob, glow


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for r in ROLES:
        role(r)
    core = centre()
    pod = side_hull()
    pivot(pod, P(300, 42, 121))
    kids = [fin("FinUp_R", [(362, 98, 55), (450, 98, 55)], [(430, 134, 3), (463, 134, 3)], 0.11),
            fin("FinLo_R", [(362, 110, 176), (448, 110, 176)], [(436, 168, 223), (464, 168, 223)], 0.11),
            bell("BellUp_R", UPPER, 508, 546), bell("BellLo_R", LOWER, 502, 539),
            door("Door_R", DOOR_R, 1), leg("Leg_R", 352, 65, 206), *louvre()]
    df = door("Door_F", DOOR_F)
    lf = leg("Leg_F", 118, 0, 192, 60)
    bpy.context.view_layer.update()
    for o in kids:
        w = o.matrix_world.copy()
        o.parent = pod
        o.matrix_parent_inverse = Matrix()
        o.matrix_local = pod.matrix_world.inverted() @ w
    bpy.context.view_layer.update()
    mirror_tree(pod)
    root = link(bpy.data.objects.new("Drifter", None))
    for o in (core, pod, bpy.data.objects["Pod_L"], df, lf):
        o.parent = root


def mirror_tree(root):
    """The port side: a mirrored copy of root and everything under it, names _R -> _L."""
    M = Matrix.Scale(-1, 4, (1, 0, 0))
    for ob in [root] + list(root.children):
        c = ob.copy()
        c.data = ob.data.copy()
        c.name = ob.name[:-1] + "L"
        c.data.name = c.name
        link(c)
        me = c.data
        src = ob.data
        ns = {(p.index, src.loops[li].vertex_index): src.corner_normals[li].vector.copy() for p in src.polygons for li in p.loop_indices}
        me.transform(M)
        me.flip_normals()
        out = [None] * len(me.loops)
        for p in me.polygons:
            for li in p.loop_indices:
                n = ns[(p.index, me.loops[li].vertex_index)]
                out[li] = (-n.x, n.y, n.z)
        me.normals_split_custom_set(out)
        at = Vector((-ob.location.x, ob.location.y, ob.location.z))
        c.parent = None if ob == root else bpy.data.objects[root.name[:-1] + "L"]
        c.matrix_parent_inverse = Matrix()
        c.location = at
        bpy.context.view_layer.update()


def look(out):
    """The five sheet views in Blender's workbench at 2x the sheet's pixels: tools/drifter_compare.sh lays them side by side."""
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    for o in sc.objects:
        if o.name.startswith("Leg"):
            o.hide_render = True
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_cavity = True
    sh.cavity_type = "BOTH"
    sc.render.film_transparent = True
    cam = link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    cam.data.type = "ORTHO"
    cam.data.clip_end = 60
    sc.camera = cam
    fk = 337.0 / 361.0
    views = {"front": ((0, 1, 0), (0, 0, 1), 361 * K * fk, (361, 228)), "left": ((-1, 0, 0), (0, 0, 1), 6.0, (546, 227)),
             "top": ((0, 0, 1), (1, 0, 0), 548 * K, (548, 380)), "right": ((1, 0, 0), (0, 0, 1), 6.0, (546, 227)),
             "back": ((0, -1, 0), (0, 0, 1), 361 * K * fk, (361, 228))}
    for name, (d, up, ortho, (w, h)) in views.items():
        sc.render.resolution_x, sc.render.resolution_y = w * 2, h * 2
        cam.data.ortho_scale = ortho
        z = Vector(d)
        x = Vector(up).cross(z)
        cam.matrix_world = Matrix((x, z.cross(x), z)).transposed().to_4x4()
        cam.location = z * 20 + (Vector((0, 0, (121 - h / 2) * K)) if name != "top" else Vector((0.5 * K, -1 * K, 0)))
        sc.render.filepath = os.path.join(out, "v4_%s.png" % name)
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    print("LOOK", out)


if __name__ == "__main__":
    ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    n = 0
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            t = sum(len(p.vertices) - 2 for p in o.data.polygons)
            n += t
            print("PART", o.name, t)
    print("TRIS", n)
    if "--look" in ARGS:
        look(ARGS[ARGS.index("--look") + 1])
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "dune_ship_v5.blend"))
