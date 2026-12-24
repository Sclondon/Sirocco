# The Mantle, rebuilt with moving parts the way the Drifter was (tools/build_drifter.py: every body the convex hull of
# corners read off the user's turnaround sheet 03, recesses cut in, bevels, flat panels).
#   blender -b --factory-startup --python tools/build_mantle.py -- [--look <dir>]
# writes art/ship/fleet/flying_wing_dropship/v2/mantle.blend.
# Corners are (s, u, z) in sheet pixels: s along from the nose (side view x), u out from the centre line (top view
# y - 284; the front view's 275 - x times 1.026), z down (side view y). Frame: nose +Y, up +Z, the ship's right +X.
import bpy, bmesh, math, os, sys
from mathutils import Matrix, Vector

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import ship_parts as sp
from ship_parts import hull, both, cut, recess, slats, join, pivot, bell, on, frame

ROOT = os.path.dirname(TOOLS)
ART = os.path.join(ROOT, "art", "ship", "fleet", "flying_wing_dropship", "v2")
VIEWS = os.path.join(ROOT, "art", "ship", "fleet", "flying_wing_dropship", "views")
K = 7.0 / 562.0      # m a pixel (the fleet row's 7 m across)
S0, Z0 = 220.5, 80.5
sp.setup(K, S0, Z0)
P = sp.P

SIDE, FRONT, BACK, TOP, DOWN = (1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)
JOINT = 134.0        # u of the line the outer wing folds on (the seam drawn across the wing there)


def wing_solid(name):
    # leading belt, upper ridge from the shoulder to the tip, trailing belt, a shallow keel line underneath
    return hull(name, [
        (40, 64, 67), (43, 64, 105), (252, 281, 76), (252, 281, 89), (345, 281, 77), (345, 281, 89.5),
        (172, 54, 27), (285, 281, 75), (400, 134, 48), (404, 60, 42), (384, 134, 108), (384, 60, 108),
        (140, 128, 113), (310, 128, 113), (60, 64, 107)])


def split(ob, u, keep_out):
    """The wing cut across at u: the outer or the inner piece, closed."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    n = Vector((1, 0, 0))
    r = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=Vector((u * K, 0, 0)), plane_no=n,
                               clear_inner=keep_out, clear_outer=not keep_out)
    ed = [e for e in r["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    bmesh.ops.contextual_create(bm, geom=ed)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def lead(u):
    """s of the wing's leading edge at u."""
    return 40 + (u - 64) * 212.0 / 217.0


def rear(u):
    return 400 - (u - 134) * 55.0 / 147.0


def outer_wing():
    w = split(wing_solid("wing"), JOINT, True)
    slit = [(lead(146), 146, 77.5), (lead(266), 266, 81.0), (lead(266), 266, 85.0), (lead(146), 146, 91)]
    slit = on(w, [(u, z) for s, u, z in slit], "front")
    recess(w, slit, FRONT, 9, "steel")
    fins = slats([slit[0], frame(slit, 0.30, 0)[0], frame(slit, 0.30, 0)[1], slit[3]], FRONT, 3, 2.5, "dark", 0.3, 5)
    aft = on(w, [(147, 54), (270, 78), (270, 87), (147, 98)], "back")
    vq = on(w, [(153, 58), (229, 73), (229, 88), (153, 94)], "back")
    recess(w, aft, BACK, 13, "steel")
    bars = slats(vq, BACK, 11, 8, "dark", 0.42, 5, 1.0)
    flap_q = on(w, [(357, 145), (326, 262), (356.5, 262), (396.5, 145)], "top")
    recess(w, flap_q, TOP, 3.4, "dark")
    tip = hull("tip", [(278, 280, 77), (296, 280, 77), (278, 284, 78), (296, 284, 78), (278, 280, 86), (296, 280, 86), (278, 284, 85), (296, 284, 85)])
    # the joint: a dark stub that shows when the wing folds
    ob = join("Wing_R", [w, tip] + fins + bars)
    pivot(ob, P(230, JOINT, 78))
    q = [P(*p) for p in flap_q]
    n = sp.quad_frame(q, Vector(TOP))
    c = sum(q, Vector()) / 4
    q = [c + (p - c) * 0.975 for p in q]
    f = join("Flap_R", [hull("Flap_R", [p + n * 0.6 * K for p in q] + [p - n * 2.4 * K for p in q], "steel")], 0.012)
    pivot(f, (q[0] + q[1]) / 2)
    return ob, f


SHUT = [(191, 63), (219, 128), (239, 106), (230, 69)]      # the nacelle's front panel (top view)
LOUV = [(274, 70.5), (329, 70.5), (329, 107), (274, 107)]
LOUV2 = [(261, 119), (322, 119), (329, 130), (254, 130)]
WELL = [(130, 57), (68, 38), (50, 46), (50, 90), (66, 101), (130, 87)]           # the engine's well (back view u, z)
MOUTH = [(124, 59), (72, 44), (60, 53), (60, 85), (71, 96), (124, 82)]


def nacelle():
    n = hull("nacelle", [
        (186, 58, 25), (216, 133, 46), (230, 66, 12.5), (249, 114, 20), (330, 66, 15.5), (330, 114, 23), (424, 66, 31),
        (418, 114, 38.5), (411, 133, 51), (330, 133, 42), (212, 54, 32), (421, 44, 35), (424, 60, 30.5), (423, 44, 100), (216, 133, 100), (404, 133, 101),
        (411, 114, 107), (412, 52, 107), (212, 54, 100)])
    recess(n, on(n, SHUT, "top"), TOP, 9)
    q1 = on(n, LOUV, "top")
    rim = sp.rim(q1, TOP, 3.4, 1.4)
    recess(n, q1, TOP, 8)
    q2 = on(n, LOUV2, "top")
    recess(n, q2, (0.6, 0, 0.6), 8)
    bars = slats(q1, TOP, 9, 2, "steel", 0.42, 5, 1.0) + slats(q2, (0.6, 0, 0.6), 10, 2, "steel", 0.42, 5, 1.0)
    # the well: deep, its rim following the slanted stern
    c = (sum(u for u, z in WELL) / 6, sum(z for u, z in WELL) / 6)
    cut(n, hull("well", [(388, c[0] + (u - c[0]) * 0.9, c[1] + (z - c[1]) * 0.9) for u, z in WELL] + [(440, u, z) for u, z in WELL], "dark"))
    ob = join("Nac_R", [n, rim] + bars)
    sh = on_shutter()
    return ob, sh


def on_shutter():
    n = hull("tmp", [(186, 58, 25), (216, 133, 46), (230, 66, 12.5), (249, 114, 20), (330, 66, 15.5), (330, 114, 23), (212, 54, 32), (330, 133, 60), (330, 54, 60)])
    q = [P(*p) for p in on(n, SHUT, "top")]
    bpy.data.objects.remove(n)
    nn = sp.quad_frame(q, Vector(TOP))
    c = sum(q, Vector()) / 4
    q = [c + (p - c) * 0.955 for p in q]
    ob = join("Shut_R", [hull("Shut_R", [p + nn * 0.4 * K for p in q] + [p - nn * 3.0 * K for p in q])], 0.012)
    pivot(ob, (q[0] + q[1]) / 2)
    return ob


RAMP_F = [(20, -40), (20, 40), (119, 40), (119, -40)]
RAMP_B = [(380, -44), (380, 44), (314, 44), (314, -44)]
DOORS = {"A": (150.5, 219.5), "B": (223.5, 292)}           # the cargo doors' s, along the belly's sloped side


def belly():
    lower = hull("lower", both([
        (2, 36, 88), (3, 27, 92), (22, 46, 103), (122, 83, 154.5),
        (52, 64, 80), (52, 64, 104), (138, 118, 110), (138, 118, 120), (298, 118, 110), (298, 118, 120), (298, 86, 154), (312, 51, 154.5),
        (387, 51, 111), (394, 51, 96)]))
    recess(lower, on(lower, RAMP_F, "bottom"), DOWN, 5, "dark")
    recess(lower, on(lower, RAMP_B, "bottom"), DOWN, 5, "dark")
    parts = []
    doors = []
    for k in (1, -1):
        recess(lower, [(s, u * k, z) for s, u, z in DQ], (k, 0, -1), 11, "black")
    q = [P(*p) for p in DQ]
    n = sp.quad_frame(q, Vector((1, 0, -1)))
    for d, (a, b) in DOORS.items():
        fa, fb = (a - 147) / 148.0, (b - 147) / 148.0
        e = [q[0].lerp(q[1], fa), q[0].lerp(q[1], fb), q[3].lerp(q[2], fb), q[3].lerp(q[2], fa)]
        e = [e[0].lerp(e[3], 0.02), e[1].lerp(e[2], 0.02), e[2].lerp(e[1], 0.02), e[3].lerp(e[0], 0.02)]
        o = join("Door%s_R" % d, [hull("door", [p + n * 1.2 * K for p in e] + [p - n * 2.6 * K for p in e])], 0.014)
        pivot(o, (e[0] + e[1]) / 2)
        doors.append(o)
    # the ribs between them and the pads it stands on
    rib = [hull("rib", [(s, u, z) for s in (219.8, 223.2) for u, z in ((119 * k, 121), (110 * k, 119), (86.5 * k, 154), (76 * k, 150))], "dark") for k in (1, -1)]
    pads = [hull("pad", [(s, u, z) for s in (150, 293) for u in (-36, 36) for z in (150,)] + [(s, u, 159.5) for s in (153, 290) for u in (-34, 34)], "tan")]
    for k in (1, -1):
        pads.append(hull("pad", [(s, u * k, z) for s in (150, 293) for u, z in ((57, 150), (84, 150), (82, 158.5), (59, 158.5))]))
    # the rear vents either side of the ramp (back view), on the oblique quarters
    vs = []
    for k in (1, -1):
        v = on(lower, [(94, 113), (66, 113), (64, 136), (79, 136)], "back")
        v = [(s, u * k, z) for s, u, z in v]
        recess(lower, v, (0.4 * k, -1, -0.4), 7)
        vs += slats(v, (0.4 * k, -1, -0.4), 6, 2, "steel", 0.42, 4, 1.0, along=1)
    return lower, rib + pads + vs, doors


# (the belly's sloped side between s 147 and 295, for the doors)
DQ = [(s, 118 - (z - 120) * 32.0 / 34.0, z) for s, z in ((147, 121.5), (295, 121.5), (295, 152.5), (147, 152.5))]


def ramp(name, quad, zs, hinge_far=True):
    q = [P(s, u, z) for (s, u), z in zip(quad, zs)]
    n = sp.quad_frame(q, Vector(DOWN))
    c = sum(q, Vector()) / 4
    q = [c + (p - c) * 0.97 for p in q]
    o = join(name, [hull(name, [p + n * 1.0 * K for p in q] + [p - n * 3.0 * K for p in q])], 0.014)
    pivot(o, (q[2] + q[3]) / 2)
    return o


def centre():
    # the long upper hull
    fus = hull("fus", both([
        (2, 27, 74.5), (2, 36, 78), (2, 36, 89), (2, 27, 92), (44, 25, 39.5), (30, 24, 54), (118, 37, 16.5), (166, 38.5, 6), (286, 39, 5.5), (330, 39, 13.5), (420, 37, 31.5),
        (95, 57, 47), (170, 55, 27), (212, 55, 27), (304, 52, 31), (420, 45, 44), (420, 45, 97), (95, 57, 95), (300, 52, 97)]))
    cheek = hull("cheek", both([
        (2.5, 27, 74.8), (2.5, 36, 77.5), (2.5, 36, 88.5), (2.5, 27, 91), (33, 65, 70), (40, 66, 68), (56, 72, 66.5), (56, 72, 104), (34, 60, 101), (18, 40, 101), (110, 54, 45), (110, 54, 104)]))
    recess(fus, on(fus, [(31, -23), (31, 23), (43.4, 23), (43.4, -23)], "top"), (0, 0.6, 0.8), 3, "glass", 0.95)
    for k in (1, -1):
        for w in ([(35, 53), (47, 43.5), (57, 42), (60, 50)], [(64, 47.5), (62, 41.5), (76, 36.5), (80, 43)]):
            q = [(s, u * k, z) for s, u, z in on(fus, w, "side")]
            recess(fus, q, (k, 0.3, 0.3), 2.5, "glass", 0.92)
    # the sunk bumper across the nose
    recess(fus, on(fus, [(-26, 77.5), (26, 77.5), (26, 88), (-26, 88)], "front"), FRONT, 1.6, "dark")
    recess(cheek, on(cheek, [(-26, 77.5), (26, 77.5), (26, 88), (-26, 88)], "front"), FRONT, 1.6, "dark")
    bump = [hull("bump", [(s, u, z) for s, e in ((2.2, 0), (6, 0.6)) for u in (-24.5 - e, 24.5 + e) for z in (79 - e, 86.5 + e)])]
    # dorsal well and the slab in it
    well = on(fus, [(334, -21), (334, 21), (405, 30), (405, -30)], "top")
    recess(fus, well, TOP, 9, "dark")
    zt = lambda s: 13.5 + (s - 330) * 18.0 / 90.0
    step = hull("step", [(s, u, z) for s in (375, 403) for u in (-16, 16) for z in (zt(s) + 3, zt(s) + 12)])
    lip = hull("lip", [(s, u, z) for s in (368.5, 375) for u in (-28, 28) for z in (zt(s) + 6, zt(s) + 12)], "steel")
    hatch = hull("hatch", [(s, u, z) for s, z in ((184, 3.6), (246, 3.4), (182, 7), (248, 7)) for u in (-16, 16)])
    # small sunk vents on the shoulders
    for k in (1, -1):
        q = [(s, u * k, z) for s, u, z in on(fus, [(272, 41.5), (298, 41), (298, 47), (272, 47)], "top")]
        recess(fus, q, (k, 0, 0.6), 2.5, "dark")
    # stern: the braced dark wall between the engines, its hatch and four braces
    wall = [(420, -43.5, 46), (420, 43.5, 46), (420, 43.5, 92), (420, -43.5, 92)]
    recess(fus, wall, BACK, 10, "dark")
    br = [hull("hub", [(s, u, z) for s, e in ((409, 0), (416, -2)) for u in (-13 - e, 13 + e) for z in (60 - e, 76 + e)], "steel")]
    for a in (1, -1):
        for b in (1, -1):
            p0, p1 = Vector((12 * a, 68 + 7 * b)), Vector((27 * a, 68 + 25 * b))
            d = (p1 - p0).normalized()
            nn = Vector((-d.y, d.x)) * 2.2
            br.append(hull("brace", [(s, p.x + e * nn.x, p.y + e * nn.y) for p in (p0, p1) for e in (1, -1) for s in (408, 415)], "steel"))
        br += [hull("rib", [(s, a * u, z) for s in (409, 412.5) for u, z in ((20, 68 + c - 1.2), (20, 68 + c + 1.2), (42, 68 + c * 3 - 1.4), (42, 68 + c * 3 + 1.4))], "steel") for c in (-5, 0, 5)]
    low, extra, doors = belly()
    inner = split(wing_solid("root_r"), JOINT - 0.5, False)
    q = on(inner, [(76, 70.5), (128, 74), (128, 95), (76, 101.5)], "front")
    recess(inner, q, FRONT, 12)
    ins = slats([q[0], q[1], q[2], q[3]], FRONT, 9, 3, "steel", 0.4, 5, 1.5)
    sq = on(inner, [(78, 77), (95, 77), (126, 109), (111, 110)], "top")
    recess(inner, sq, TOP, 2.5, "steel")
    split(inner, 40, True)
    m = inner.copy()
    m.data = inner.data.copy()
    sp.link(m)
    mirror_body(m)
    ins2 = []
    for o in ins:
        c = o.copy()
        c.data = o.data.copy()
        sp.link(c)
        mirror_body(c)
        ins2.append(c)
    # the dark joint the outer wing turns on
    joints = [hull("joint", [(s, k * u, z) for u, g in ((126, 0), (138, 5)) for s, z in ((116 + g * 0.3, 77 + g * 0.3), (116 + g * 0.3, 96 - g * 0.3), (200, 50 + g), (380 - g * 4, 58 + g), (368 - g * 4, 105 - g), (152, 108 - g))], "dark") for k in (1, -1)]
    obs = [fus, cheek, low, inner, m, step, lip, hatch] + bump + extra + ins + ins2 + br + joints
    return join("Hull", obs), doors


def mirror_body(o):
    o.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
    o.data.flip_normals()


def build():
    sp.start()
    core, doors = centre()
    nac, shut = nacelle()
    wing, flap = outer_wing()
    b = bell("Bell_R", [(92 + (u - 92) * 0.93, 70 + (z - 70) * 0.93) for u, z in MOUTH], 399, 440)
    f = ramp("Ramp_F", RAMP_F, RF_Z)
    r = ramp("Ramp_B", RAMP_B, RB_Z)
    zt = lambda s: 13.5 + (s - 330) * 18.0 / 90.0
    brake = join("Brake", [hull("Brake", [(s, u, z) for s in (336, 367.5) for u in (-16, 16) for z in (zt(s) - 1.5, zt(s) + 2.2)])], 0.014)
    pivot(brake, P(336, 0, zt(336)))
    bpy.context.view_layer.update()
    sp.child(flap, wing)
    for o in (shut, b):
        sp.child(o, nac)
    for o in (nac, wing) + tuple(doors):
        sp.mirror_tree(o)
    sp.root("Mantle")


# z of the two ramps' corners on the belly's slopes (front: from (3, 92) to (122, 154.5); rear: (386,112) to (312,154.5))
RF_Z = [92 + (s - 3) * 62.5 / 119.0 for s, u in RAMP_F]
RB_Z = [112 + (386 - s) * 42.5 / 74.0 for s, u in RAMP_B]

LOOK = {"front": ((0, 1, 0), (0, 0, 1), 0.974, (551, 161), (275.5, 80.5)), "left": ((-1, 0, 0), (0, 0, 1), 1.0, (439, 162), (220.5, 80.5)),
        "top": ((0, 0, 1), (1, 0, 0), 1.0, (448, 570), (223.5, 284)), "right": ((1, 0, 0), (0, 0, 1), 1.0, (439, 162), (218.5, 80.5)),
        "back": ((0, -1, 0), (0, 0, 1), 0.974, (551, 161), (275.5, 80.5))}

if __name__ == "__main__":
    ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    sp.report()
    if "--look" in ARGS:
        sp.look(ARGS[ARGS.index("--look") + 1], LOOK)
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "mantle.blend"))
