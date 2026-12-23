# The lane satellites, redone after the Guild surveyor (the user, 2026-12-22: "the sattelites need better models as
# well, more in line with the surveyor"; the surveyor is GuildArchive/art/surveyor, approved as v4). One family from
# the same makers, each its own silhouette:
#   survey  a light surveyor: the deep ceramic bowl with its front opening, the dark gap, the shallow lid and round
#           cap, three scanner cameras looking out of the opening, the tall stepped antenna
#   relay   a gyroscope: a lens-shaped ceramic pod split by the dark gap, held in a wide flat ceramic halo by three
#           spokes, a tall mast up, a short spike down, two transceiver lenses on the halo's sides
#   beacon  a tall ceramic spindle: the lamp sits in the dark gap between the body and a small floating cap, a thin
#           antenna over the cap and a long spike under the body. The lamp is its own mesh, "Lamp", so it can blink.
# Phones first: a few thousand triangles each, one material (one draw call; the beacon two, with its lamp), colour in
# ONE small texture set shared by all three (the same atlas in each glb): art/satellites/satellites_col.png (256),
# _orm.png (64: occlusion/roughness/metal) and _emit.png (64). The fine detail of the cameras (rings, lip, glass and
# its reflections) is painted into the atlas's lens picture, not modelled. No glass material (another program and a
# transparent pass): the lens picture is the glass.
# Units are metres, Blender +Z up and +Y forward, so in Godot +Y is up and -Z forward (the cameras of the survey
# probe and the relay's front look along -Z; Node3D.look_at points them). Origin at the body's centre.
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P tools/build_satellites.py
#   ... -- --look <dir>        also renders each from four sides, above, below and close up, and the family sheet
#   ... -- --only survey,relay build only these
# Writes assets/models/satellites/<name>.glb and art/satellites/<name>.blend. Shapes, sizes and colours are Claude's
# picks after the surveyor.
import bpy, bmesh, math, os, shutil, sys
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "satellites")
ART = os.path.join(ROOT, "art", "satellites")
GA = os.path.join(os.path.dirname(ROOT), "GuildArchive", "art", "surveyor", "surveyor.glb")
OLD = os.path.join(ROOT, "assets", "models", "stations")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
LOOK = ARGS[ARGS.index("--look") + 1] if "--look" in ARGS else None
ONLY = ARGS[ARGS.index("--only") + 1].split(",") if "--only" in ARGS else ["survey", "relay", "beacon"]
SAT_R = {"relay": 4.0, "beacon": 3.0, "survey": 4.5}  # Lanes.SAT_R now: each is fitted to this half width in game
# what the new models want (the beacon is a tall thin spindle: at 3.0 it would stand 37 m tall)
SAT_R_NEW = {"relay": 4.0, "beacon": 1.6, "survey": 4.5}

# ---------------------------------------------------------------- the atlas
TEX, SMALL = 256, 64
# swatches: (linear colour, roughness, metal, glow)
SWATCH = {
    "dark": ((0.1, 0.1, 0.105), 0.4, 0.35, 0),
    "gun": ((0.3, 0.3, 0.31), 0.32, 0.55, 0),
    "steel": ((0.55, 0.55, 0.56), 0.25, 0.9, 0),
    "bronze": ((0.4, 0.27, 0.16), 0.32, 1.0, 0),
    "black": ((0.025, 0.025, 0.027), 0.6, 0.0, 0),
    "red": ((1.0, 0.09, 0.05), 0.3, 0.0, 1),
    "amber": ((1.0, 0.55, 0.16), 0.3, 0.0, 1),
    "glass": ((0.02, 0.03, 0.04), 0.08, 0.0, 0),
}
SW_ORDER = list(SWATCH)
CERAMIC = ((0.64, 0.56, 0.42), 0.55, 0.0)  # a touch lighter than the surveyor's (0.58, 0.49, 0.355): the game's warm light browns it


def sw_uv(name):  # the middle of a swatch: the row v 0.25-0.5, eight 32 px swatches
    k = SW_ORDER.index(name)
    return ((k * 32 + 16) / TEX, 0.375)


def lens_uv(x, y):  # x, y in -1..1 over the lens front: the lens picture in u 0-0.25, v 0-0.25
    return (0.125 + 0.118 * x, 0.125 + 0.118 * y)


def cer_uv(p):  # ceramic: a flat projection into the top half (its variation is faint, so no seams show)
    return (0.5 + 0.2 * p.x + 0.08 * p.y, 0.75 + 0.1 * p.z)


def to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def paint():
    """Colour (sRGB), ORM (R occlusion 1, G roughness, B metal) and glow, as arrays with row 0 at v 0."""
    col = np.zeros((TEX, TEX, 3), np.float32)
    orm = np.zeros((TEX, TEX, 3), np.float32)
    emit = np.zeros((TEX, TEX, 3), np.float32)
    orm[..., 0] = 1.0
    rng = np.random.default_rng(5)
    # ceramic: warm whitish sand, the faintest soft variation
    n = rng.random((TEX // 2, TEX)).astype(np.float32)
    k = np.ones(9, np.float32) / 9
    for _ in range(3):
        n = np.apply_along_axis(lambda r: np.convolve(r, k, mode="same"), 0, n)
        n = np.apply_along_axis(lambda r: np.convolve(r, k, mode="same"), 1, n)
    n = (n - n.mean()) / (n.std() + 1e-6)
    cer = np.array(CERAMIC[0], np.float32)
    col[TEX // 2:] = cer * (1.0 + 0.018 * n[..., None])
    orm[TEX // 2:, :, 1] = CERAMIC[1]
    orm[TEX // 2:, :, 2] = CERAMIC[2]
    # swatches
    for i, name in enumerate(SW_ORDER):
        c, r, m, g = SWATCH[name]
        sl = (slice(64, 128), slice(i * 32, i * 32 + 32))
        col[sl] = c
        orm[sl + (1,)] = r
        orm[sl + (2,)] = m
        if g:
            emit[sl] = c
    # the lens picture (64 px): housing edge, bronze lip, steel retaining ring, then the glass: dark, coated, with the
    # inner elements' rings, an amber-teal coating round the iris and two soft reflections
    yy, xx = np.mgrid[0:64, 0:64].astype(np.float32)
    x = (xx + 0.5 - 32) / 30.2
    y = (yy + 0.5 - 32) / 30.2
    r = np.sqrt(x * x + y * y)

    def ring(a, b, soft=0.012):
        return np.clip((r - a) / soft + 0.5, 0, 1) * np.clip((b - r) / soft + 0.5, 0, 1)

    lc = np.zeros((64, 64, 3), np.float32)
    lr = np.zeros((64, 64), np.float32)
    lm = np.zeros((64, 64), np.float32)

    def lay(mask, c, rough, metal):
        nonlocal lc, lr, lm
        lc = lc * (1 - mask[..., None]) + np.array(c, np.float32) * mask[..., None]
        lr = lr * (1 - mask) + rough * mask
        lm = lm * (1 - mask) + metal * mask

    lay(ring(0.0, 9.0), SWATCH["gun"][0], 0.32, 0.55)
    lay(ring(0.0, 0.93), SWATCH["bronze"][0], 0.32, 1.0)
    lay(ring(0.0, 0.85), SWATCH["steel"][0], 0.25, 0.9)
    lay(ring(0.0, 0.8), (0.018, 0.024, 0.034), 0.06, 0.0)
    lay(ring(0.6, 0.635), (0.12, 0.12, 0.13), 0.2, 0.8)  # inner element rings
    lay(ring(0.42, 0.445), (0.08, 0.085, 0.09), 0.2, 0.8)
    lay(ring(0.22, 0.27), (0.16, 0.09, 0.03), 0.1, 0.0)  # coating round the iris
    lay(ring(0.0, 0.22), (0.01, 0.035, 0.045), 0.05, 0.0)
    glass = ring(0.0, 0.8)
    hl = np.exp(-(((x + 0.32) ** 2 + (y - 0.36) ** 2) / 0.012)) * 0.75 + \
        np.exp(-(((x - 0.24) ** 2 + (y + 0.3) ** 2) / 0.003)) * 0.35
    arc = np.exp(-((r - 0.68) ** 2) / 0.0015) * np.clip(-(x + y) * 1.2, 0, 1) * 0.25  # a curved reflection
    lc = lc + ((hl + arc) * glass)[..., None] * np.array([0.9, 0.93, 1.0], np.float32)
    col[0:64, 0:64] = lc
    orm[0:64, 0:64, 1] = lr
    orm[0:64, 0:64, 2] = lm
    col = to_srgb(col)
    return col, orm, emit


def save_png(arr, path, size):
    im = bpy.data.images.new(os.path.basename(path), size, size, alpha=False)
    if arr.shape[0] != size:  # nearest-area downsample (the ORM and glow are 64 px)
        f = arr.shape[0] // size
        arr = arr.reshape(size, f, size, f, 3).mean(axis=(1, 3))
    rgba = np.ones((size, size, 4), np.float32)
    rgba[..., :3] = arr
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    return path


def write_atlas():
    os.makedirs(ART, exist_ok=True)
    c, o, e = paint()
    os.makedirs(OUT, exist_ok=True)
    # the small maps: keep the lens picture's roughness readable at 64 px by averaging 4x4 blocks
    paths = (save_png(c, os.path.join(ART, "satellites_col.png"), TEX),
             save_png(o, os.path.join(ART, "satellites_orm.png"), SMALL),
             save_png(e, os.path.join(ART, "satellites_emit.png"), SMALL))
    # the game's copies: ONE material, assets/models/satellites/satellite.tres, reads these, and each glb's .import
    # points its material at it (use_external) and discards the glb's own copies of the textures
    for p in paths:
        shutil.copy(p, os.path.join(OUT, os.path.basename(p)))
    return paths


def material(paths):
    m = bpy.data.materials.new("Satellite")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tc = nt.nodes.new("ShaderNodeTexImage")
    tc.image = bpy.data.images.load(paths[0], check_existing=True)
    nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
    to = nt.nodes.new("ShaderNodeTexImage")
    to.image = bpy.data.images.load(paths[1], check_existing=True)
    to.image.colorspace_settings.name = "Non-Color"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(to.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    te = nt.nodes.new("ShaderNodeTexImage")
    te.image = bpy.data.images.load(paths[2], check_existing=True)
    nt.links.new(te.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0
    bsdf.inputs["Coat Weight"].default_value = 0.1
    return m


# ---------------------------------------------------------------- geometry
sc = None
_parts = []


def reset():
    global sc, _parts
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    _parts = []


def link(ob):
    sc.collection.objects.link(ob)
    return ob


def new_bm():
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    return bm


def finish(name, bm, sharp=40, keep=False):
    """bmesh -> object, smooth shaded with edges sharper than `sharp` degrees kept hard."""
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(sharp))
    if not keep:
        _parts.append(ob)
    return ob


def set_uvs(bm, faces, kind, mat=None, lens_r=1.0):
    """kind: a swatch name, "cer" (ceramic), or "lens" (the lens picture, planar over local x, y / lens_r)."""
    uvl = bm.loops.layers.uv.active
    inv = mat.inverted() if mat is not None else None
    for f in faces:
        for l in f.loops:
            if kind == "cer":
                l[uvl].uv = cer_uv(l.vert.co)
            elif kind == "lens":
                q = inv @ l.vert.co
                l[uvl].uv = lens_uv(q.x / lens_r, q.y / lens_r)
            else:
                l[uvl].uv = sw_uv(kind)


def revolve(bm, prof, seg, mat=Matrix.Identity(4), phase=0.0, closed=False, lens_r=1.0):
    """A solid of revolution about local Z. prof: [(r, z, kind)], kind painting the band from this point to the next
    (a point with r 0 is on the axis). closed: the profile is a loop off the axis (a torus-like ring)."""
    rings = []
    for r, z, _ in prof:
        if r < 1e-7:
            rings.append([bm.verts.new(mat @ Vector((0, 0, z)))])
        else:
            rings.append([bm.verts.new(mat @ Vector((r * math.cos(phase + 2 * math.pi * i / seg),
                                                    r * math.sin(phase + 2 * math.pi * i / seg), z)))
                          for i in range(seg)])
    faces = []
    n = len(prof) if closed else len(prof) - 1
    for j in range(n):
        a, b = rings[j], rings[(j + 1) % len(prof)]
        kind = prof[j][2]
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
        set_uvs(bm, fs, kind, mat, lens_r)
        faces += fs
    if signed_volume(faces) < 0:  # a profile run downward winds inward: turn it out
        bmesh.ops.reverse_faces(bm, faces=faces)
    return faces


def aim(p0, d):
    """A matrix putting local Z along direction d at p0."""
    d = Vector(d).normalized()
    q = d.to_track_quat("Z", "Y")
    return Matrix.Translation(Vector(p0)) @ q.to_matrix().to_4x4()


def rod(bm, p0, p1, r0, r1, seg, kind):
    p0, p1 = Vector(p0), Vector(p1)
    L = (p1 - p0).length
    return revolve(bm, [(0, 0, kind), (r0, 0, kind), (r1, L, kind), (0, L, kind)], seg, aim(p0, p1 - p0))


def octa(bm, p, s, kind):
    p = Vector(p)
    vs = [bm.verts.new(p + Vector(d) * s) for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))]
    fs = []
    for a, b in ((0, 2), (2, 1), (1, 3), (3, 0)):
        fs.append(bm.faces.new((vs[a], vs[b], vs[4])))
        fs.append(bm.faces.new((vs[b], vs[a], vs[5])))
    if signed_volume(fs) < 0:
        bmesh.ops.reverse_faces(bm, faces=fs)
    set_uvs(bm, fs, kind)
    return fs


def lens_prof(R, L, deep=0.0):
    """A scanner camera's barrel along local Z, front at z = L: the surveyor's in few faces; the front's lip, ring
    and glass are one picture."""
    Rb = 1.2 * R
    return [(0, deep, "gun"), (1.05 * R, deep, "gun"), (1.05 * R, 0.5 * L, "dark"), (1.22 * R, 0.52 * L, "gun"),
            (1.22 * R, 0.62 * L, "steel"), (1.15 * R, 0.64 * L, "gun"), (1.15 * R, 0.86 * L, "steel"),
            (Rb, 0.88 * L, "gun"), (Rb, 0.975 * L, "lens"), (0.97 * Rb, L, "lens"), (0.82 * Rb, L, "lens"),
            (0.78 * Rb, 0.985 * L, "lens"), (0, 0.99 * L, "lens")]


def lens(bm, R, L, mat, seg=12):
    return revolve(bm, lens_prof(R, L, 0.0), seg, mat, lens_r=1.2 * R)


def antenna(bm, base, height, r=0.032, seg=6, tip="red"):
    """The surveyor's antenna: three tapering stages with collars, a light at the tip."""
    b = Vector(base)
    z = 0.0
    prof = [(0, 0, "gun"), (r * 2.2, 0, "gun"), (r * 2.2, 0.08, "steel"), (r * 1.5, 0.1, "steel")]
    stages = [(r, 0.42), (r * 0.62, 0.33), (r * 0.36, 0.25)]
    z = 0.1
    for k, (sr, share) in enumerate(stages):
        prof.append((sr, z, "steel" if k else "gun"))
        z += height * share - 0.03
        prof.append((sr, z, "dark"))
        prof.append((sr * 1.45, z + 0.005, "steel"))
        z += 0.03
        prof.append((sr * 1.45, z, "steel"))
    prof.append((0, z, "steel"))
    revolve(bm, prof, seg, Matrix.Translation(b))
    octa(bm, b + Vector((0, 0, z + 0.02)), 0.028, tip)
    return b.z + z


# ---- the survey probe: a light surveyor ----
BOWL_A, BOWL_C = 1.0, 0.88
GAP_HI = 0.25
LID_A, LID_C, LID_E = 1.02, 0.44, 0.96
LID_FLARE, LID_FLARE_TH = 0.035, 0.32
SHELL = 0.07
CAP_R = 0.44


def spow(x, e):
    return math.copysign(abs(x) ** e, x)


def bowl_pt(az, th):
    r = BOWL_A * math.cos(th)
    return Vector((r * math.cos(az), r * math.sin(az), -BOWL_C * math.sin(th)))


def lid_pt(az, th):
    r = LID_A * spow(math.cos(th), LID_E) + LID_FLARE * max(0.0, 1 - th / LID_FLARE_TH) ** 2
    return Vector((r * math.cos(az), r * math.sin(az), GAP_HI + LID_C * spow(math.sin(th), LID_E)))


def bowl_rho(z):
    s = min(1.0, abs(z) / BOWL_C)
    return BOWL_A * math.sqrt(max(0.0, 1 - s * s))


CAP_TH = math.acos(min(1.0, (CAP_R / LID_A) ** (1 / LID_E)))
# the surveyor's openings turned to face +Y (its own look along -Y): azimuth + 180
BOWL_OPEN = [(a + 180, t) for a, t in [(-128, -0.4), (-128, 0.5), (-125, 0.82), (-113, 0.92), (-51, 0.92), (-39, 0.82),
                                       (-36, 0.5), (-36, -0.4)]]
LID_OPEN = [(a + 180, t) for a, t in [(-127, -0.15), (-118, 0.2), (-53, 0.2), (-44, -0.15)]]
# lenses: glass radius, x, z (the surveyor's, x mirrored by the turn)
LENSES = ((0.19, -0.08, -0.08), (0.15, 0.27, -0.39), (0.15, -0.44, -0.37))


def band(name, f, th_lo, th_hi, segs, rings, cz):
    bm = bmesh.new()
    rows = []
    for j in range(rings + 1):
        th = th_lo + (th_hi - th_lo) * j / rings
        rows.append([bm.verts.new(f(2 * math.pi * i / segs, th)) for i in range(segs)])
    closed = th_hi >= math.pi / 2 - 1e-6
    for j in range(rings - (1 if closed else 0)):
        for i in range(segs):
            i2 = (i + 1) % segs
            bm.faces.new((rows[j][i], rows[j][i2], rows[j + 1][i2], rows[j + 1][i]))
    if closed:
        pole = bm.verts.new(f(0, math.pi / 2))
        for i in range(segs):
            bm.faces.new((rows[rings - 1][i], rows[rings - 1][(i + 1) % segs], pole))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-7)
    for fc in bm.faces:
        if fc.normal.dot(fc.calc_center_median() - Vector((0, 0, cz))) < 0:
            fc.normal_flip()
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def chaikin(pts, n):
    for _ in range(n):
        out = [pts[0]]
        for a, b in zip(pts[:-1], pts[1:]):
            out.append((0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1]))
            out.append((0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1]))
        out.append(pts[-1])
        pts = out
    return pts


def radial_cut(outline, surf, apex, smooth_n, dens=3):
    pts = [(math.radians(a), t) for a, t in outline]
    dense = []
    for a, b in zip(pts[:-1], pts[1:]):
        for k in range(dens):
            u = k / dens
            dense.append((a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u))
    dense.append(pts[-1])
    dense = chaikin(dense, smooth_n)
    A = Vector(apex)
    bm = bmesh.new()
    ring = [bm.verts.new(A + (surf(az, th) - A) * 1.7) for az, th in dense]
    av = bm.verts.new(A)
    cv = bm.verts.new(A + (sum((v.co for v in ring), Vector()) / len(ring) - A) * 1.15)
    for i in range(len(ring)):
        j = (i + 1) % len(ring)
        bm.faces.new((av, ring[i], ring[j]))
        bm.faces.new((cv, ring[j], ring[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if signed_volume(bm.faces) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    me = bpy.data.meshes.new("cutter")
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new("cutter", me))


def signed_volume(faces):
    v = 0.0
    for f in faces:
        vs = [x.co for x in f.verts]
        for i in range(1, len(vs) - 1):
            v += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
    return v


def shell(ob, cutters, taper=False):
    """A ceramic shell: the band thickened inward, the openings cut square through it, triangulated, ceramic UVs."""
    s = ob.modifiers.new("Solid", "SOLIDIFY")
    s.thickness = SHELL
    s.offset = -1.0
    s.use_even_offset = True
    if taper:
        vg = ob.vertex_groups.new(name="thick")
        for v in ob.data.vertices:
            vg.add([v.index], min(1.0, max(0.0, (v.co.z - GAP_HI) / 0.16)), "REPLACE")
        s.vertex_group = "thick"
        s.thickness_vertex_group = 0.6
    for c in cutters:
        b = ob.modifiers.new("Cut", "BOOLEAN")
        b.operation = "DIFFERENCE"
        b.solver = "EXACT"
        b.object = c
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)
    for c in cutters:
        bpy.data.objects.remove(c)
    ob.vertex_groups.clear()
    bm = new_bm()
    bm.from_mesh(ob.data)
    if not bm.loops.layers.uv:
        bm.loops.layers.uv.new("UVMap")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    holes = [e for e in bm.edges if e.is_boundary]
    if holes:
        bmesh.ops.holes_fill(bm, edges=holes, sides=12)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4], quad_method="BEAUTY",
                          ngon_method="BEAUTY")
    set_uvs(bm, bm.faces, "cer")
    name = ob.name
    bpy.data.objects.remove(ob)
    return finish(name, bm, sharp=50)


def survey():
    segs = 36
    bowl = band("Bowl", bowl_pt, -0.0, math.pi / 2, segs, 10, -0.2)
    shell(bowl, [radial_cut(BOWL_OPEN, bowl_pt, (0, 0, 0), 2)])
    lid = band("Lid", lid_pt, 0.0, CAP_TH, segs, 6, GAP_HI)
    shell(lid, [radial_cut(LID_OPEN, lid_pt, (0, 0, GAP_HI + 0.12), 2)], taper=True)
    # the round cap, a hair proud of the lid, its ring the one seam
    bm = new_bm()
    zc = lid_pt(0, CAP_TH).z
    prof = [(0, zc - 0.05, "cer"), (CAP_R - 0.012, zc - 0.05, "cer")]
    for k in range(6):
        th = CAP_TH + (math.pi / 2 - CAP_TH) * k / 6
        p = lid_pt(0, th)
        prof.append((min(p.x, CAP_R - 0.012), p.z + 0.012, "cer"))
    prof.append((0, lid_pt(0, math.pi / 2).z + 0.012, "cer"))
    revolve(bm, prof, segs)
    # the dark core: a deep sphere under a gunmetal flange, the drum up into the lid
    revolve(bm, [(0, -0.72, "dark"), (0.5, -0.62, "dark"), (0.78, -0.3, "dark"), (0.86, -0.02, "gun"),
                 (0.905, 0.04, "gun"), (0.905, 0.12, "dark"), (0.8, 0.14, "gun"), (0.78, 0.3, "dark"),
                 (0, 0.32, "dark")], 24)
    for a in (-142, -116, -64, -38, 20):  # the red lights round the flange (turned like the openings)
        a = math.radians(a + 180)
        octa(bm, (0.915 * math.cos(a), 0.915 * math.sin(a), 0.08), 0.02, "red")
    # three scanner cameras looking out of the opening, a mount behind them
    for R, x, z in LENSES:
        yf = math.sqrt(max(0.0, bowl_rho(z) ** 2 - x * x)) + 0.12
        L = 0.9 if R < 0.18 else 1.0
        lens(bm, R, L, Matrix.Translation((x, yf - L, z)) @ Matrix.Rotation(math.radians(-90), 4, "X"))
    revolve(bm, [(0, -0.1, "gun"), (0.3, -0.1, "gun"), (0.3, 0.1, "steel"), (0, 0.1, "steel")], 8,
            Matrix.Translation((-0.08, 0.2, -0.24)) @ Matrix.Rotation(math.radians(-90), 4, "X"))
    finish("Inner", bm)
    bm = new_bm()
    top = lid_pt(0, math.pi / 2).z + 0.012
    antenna(bm, (0.2, -0.13, top - 0.01), 3.6)
    finish("Antenna", bm)


# ---- the relay: a ceramic pod in a wide flat halo ----
def relay():
    bm = new_bm()
    # the halo: a flat rounded band, wide and thin, its inner face dark
    R, w, h = 1.4, 0.16, 0.13
    prof = []
    for k in range(10):
        a = 2 * math.pi * k / 10
        c, s = math.cos(a), math.sin(a)
        e = 0.45
        prof.append((R + w * math.copysign(abs(c) ** e, c), h * math.copysign(abs(s) ** e, s),
                     "dark" if c < -0.75 else "cer"))
    revolve(bm, prof, 48, closed=True)
    # amber lights on the halo's inner face
    for k in range(6):
        a = 2 * math.pi * k / 6 + math.pi / 6
        octa(bm, ((R - w - 0.005) * math.cos(a), (R - w - 0.005) * math.sin(a), 0.0), 0.022, "amber")
    # the pod: a ceramic lens shape split by the dark gap
    pod_r, lo, hi = 0.6, 0.42, 0.34
    low = [(0, -lo, "cer")]
    for k in range(1, 8):
        th = math.pi / 2 * (1 - k / 7)
        low.append((pod_r * math.cos(th) ** 0.85, -lo * math.sin(th), "cer"))
    low += [(pod_r, -0.0, "cer"), (pod_r - 0.05, 0.0, "cer"), (0, 0.0, "cer")]
    revolve(bm, low, 32)
    up = [(0, 0.12, "cer"), (pod_r * 1.02, 0.12, "cer")]
    for k in range(1, 8):
        th = math.pi / 2 * k / 7
        up.append((pod_r * 1.02 * math.cos(th) ** 0.9, 0.12 + hi * math.sin(th), "cer"))
    up[-1] = (0, 0.12 + hi, "cer")
    revolve(bm, up, 32)
    revolve(bm, [(0, -0.02, "gun"), (0.53, -0.02, "gun"), (0.55, 0.02, "dark"), (0.55, 0.1, "gun"),
                 (0.5, 0.14, "gun"), (0, 0.14, "gun")], 24)
    for k in range(3):  # red lights in the gap
        a = 2 * math.pi * k / 3 + math.pi / 2
        octa(bm, (0.56 * math.cos(a), 0.56 * math.sin(a), 0.06), 0.02, "red")
    # three spokes from the gap to the halo
    for k in range(3):
        a = 2 * math.pi * k / 3 + math.pi / 2 + math.pi / 3
        d = Vector((math.cos(a), math.sin(a), 0))
        rod(bm, d * 0.5 + Vector((0, 0, 0.06)), d * (R - w + 0.02), 0.035, 0.025, 6, "steel")
        revolve(bm, [(0, 0, "gun"), (0.06, 0, "gun"), (0.06, 0.1, "steel"), (0, 0.1, "steel")], 8,
                aim(d * (R - w - 0.06), d))
    # transceivers on the halo's sides, looking forward (+Y)
    for sx in (-1, 1):
        x = sx * R
        revolve(bm, [(0, -0.02, "gun"), (0.17, -0.02, "gun"), (0.17, 0.16, "gun"), (0, 0.16, "gun")], 12,
                Matrix.Translation((x, -0.06, 0)) @ Matrix.Rotation(math.radians(-90), 4, "X"))
        lens(bm, 0.11, 0.32, Matrix.Translation((x, 0.0, 0)) @ Matrix.Rotation(math.radians(-90), 4, "X"))
    finish("Body", bm)
    bm = new_bm()
    antenna(bm, (0, 0, 0.12 + hi - 0.02), 3.0)
    # the short spike down
    revolve(bm, [(0, 0, "gun"), (0.08, 0, "gun"), (0.08, -0.08, "steel"), (0.04, -0.12, "steel"),
                 (0.012, -1.1, "steel"), (0, -1.12, "steel")], 6, Matrix.Translation((0, 0, -lo + 0.02)))
    finish("Masts", bm)


# ---- the beacon: a tall spindle with the lamp in its gap ----
LAMP_Z = 0.56


def beacon():
    bm = new_bm()
    body = [(0, -1.25, "cer")]
    for k in range(1, 12):
        t = k / 12
        z = -1.25 + t * 1.6
        r = 0.44 * math.sin(math.pi * (t ** 0.75)) ** 0.8
        body.append((max(r, 0.02), z, "cer"))
    body += [(0.3, 0.35, "cer"), (0.27, 0.37, "cer"), (0, 0.37, "cer")]
    revolve(bm, body, 24)
    # the dark neck holding the lamp, steel rings above and below it
    revolve(bm, [(0, 0.3, "dark"), (0.22, 0.3, "dark"), (0.22, 0.42, "steel"), (0.12, 0.44, "dark"),
                 (0.12, 0.68, "dark"), (0.22, 0.7, "steel"), (0.22, 0.8, "dark"), (0, 0.8, "dark")], 16)
    # the floating cap: the lid's flared edge over the lamp
    cap = [(0, 0.74, "cer"), (0.33, 0.74, "cer"), (0.355, 0.755, "cer")]
    for k in range(1, 7):
        th = math.pi / 2 * k / 6
        cap.append((0.34 * math.cos(th) ** 0.95, 0.76 + 0.2 * math.sin(th), "cer"))
    cap[-1] = (0, 0.96, "cer")
    revolve(bm, cap, 24)
    # amber lights round the waist, the long spike under the body
    for k in range(4):
        a = 2 * math.pi * k / 4 + math.pi / 4
        octa(bm, (0.445 * math.cos(a), 0.445 * math.sin(a), -0.32), 0.02, "amber")
    revolve(bm, [(0, 0, "gun"), (0.07, 0, "gun"), (0.07, -0.07, "steel"), (0.035, -0.1, "steel"),
                 (0.01, -1.4, "steel"), (0, -1.42, "steel")], 6, Matrix.Translation((0, 0, -1.2)))
    antenna(bm, (0, 0, 0.95), 1.7, r=0.026)
    finish("Beacon", bm)
    # the lamp: its own mesh so the game can blink it
    bm = new_bm()
    lp = [(0, -0.13, "red")]
    for k in range(1, 8):
        th = -math.pi / 2 + math.pi * k / 8
        lp.append((0.15 * math.cos(th), 0.13 * math.sin(th), "red"))
    lp.append((0, 0.13, "red"))
    revolve(bm, lp, 16, Matrix.Translation((0, 0, LAMP_Z)))
    lamp = finish("Lamp", bm, keep=True)
    return lamp


MODELS = {"survey": survey, "relay": relay, "beacon": beacon}
NAMES = {"survey": "SurveyProbe", "relay": "Relay", "beacon": "Beacon"}


# ---------------------------------------------------------------- checks, export
def check(ob):
    """Inside-out pieces by signed volume per connected piece; open pieces listed."""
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
        edges = {e for g in isl for e in g.edges}
        if any(e.is_boundary or len(e.link_faces) != 2 for e in edges):
            opened += 1
            continue
        if signed_volume(isl) < 0:
            bad += 1
    # winding against the smooth normals: a face whose stored normal points against its corners' shading normals
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    bm.free()
    print("CHECK %s pieces %d inside-out %d open %d tris %d" % (ob.name, pieces, bad, opened, tris))
    return bad, opened, tris


def build(name, paths):
    reset()
    m = material(paths)
    lamp = MODELS[name]()
    for o in _parts:
        o.data.materials.append(m)
    bpy.ops.object.select_all(action="DESELECT")
    for o in _parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = _parts[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = NAMES[name]
    ob.data.name = NAMES[name]
    res = [check(ob)]
    if lamp is not None:
        lamp.data.materials.append(m)
        lamp.parent = ob
        res.append(check(lamp))
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    if lamp is not None:
        lamp.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_apply=True,
                              export_yup=True, export_image_format="AUTO")
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, name + ".blend"))
    xs = [v.co.x for v in ob.data.vertices]
    ys = [v.co.y for v in ob.data.vertices]
    zs = [v.co.z for v in ob.data.vertices]
    half = max(max(xs) - min(xs), max(ys) - min(ys)) * 0.5
    print("MODEL %s tris %d (+lamp %d) size x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f half width %.3f, game scale %.2f (at SAT_R_NEW)" %
          (name, res[0][2], res[1][2] if len(res) > 1 else 0, min(xs), max(xs), min(ys), max(ys), min(zs), max(zs),
           half, SAT_R_NEW[name] / half))
    return sum(r[0] for r in res)


# ---------------------------------------------------------------- pictures
def studio(res_x, res_y):
    s = bpy.context.scene
    try:
        s.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        s.render.engine = "BLENDER_EEVEE"
    s.render.resolution_x, s.render.resolution_y = res_x, res_y
    s.render.film_transparent = False
    w = bpy.data.worlds.new("w")
    s.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.2, 0.195, 0.19, 1)
    bg.inputs[1].default_value = 1.0
    for nm, rot, en in (("sun", (50, 0, -35), 3.6), ("fill", (70, 0, 140), 0.9), ("rim", (-60, 0, 200), 1.5)):
        l = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN"))
        l.data.energy = en
        l.data.angle = math.radians(9)
        l.rotation_euler = [math.radians(a) for a in rot]
        link(l)
    s.view_settings.view_transform = "AgX"


def cam_at(loc, target, lens=50, ortho=None):
    s = bpy.context.scene
    cam = s.camera
    if cam is None:
        cam = link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
        s.camera = cam
    cam.data.lens = lens
    if ortho:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho
    cam.data.clip_end = 500
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def grid(paths, cols, out):
    ims = []
    for p in paths:
        im = bpy.data.images.load(p)
        w, h = im.size
        a = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
        ims.append(a)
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


def look(name):
    """Four sides, above, below and a close-up, as one sheet."""
    bpy.ops.wm.open_mainfile(filepath=os.path.join(ART, name + ".blend"))
    global sc
    sc = bpy.context.scene
    studio(420, 420)
    ob = bpy.data.objects[NAMES[name]]
    zs = [v.co.z for v in ob.data.vertices]
    mid = Vector((0, 0, (max(zs) + min(zs)) / 2))
    size = max(ob.dimensions)
    d = size * 2.3
    tmp = os.path.join(LOOK, "_" + name)
    os.makedirs(tmp, exist_ok=True)
    shots = []
    views = [("front", (0, d, d * 0.2)), ("right", (d, 0, d * 0.2)), ("back", (0, -d, d * 0.2)),
             ("left", (-d, 0, d * 0.2)), ("above", (0.01, 0.3, d)), ("below", (0.01, 0.3, -d))]
    for v, off in views:
        cam_at(mid + Vector(off), mid, 50)
        p = os.path.join(tmp, v + ".png")
        render(p)
        shots.append(p)
    body_mid = Vector((0, 0, 0))
    close = {"survey": ((0.9, 2.6, 0.25), (0.0, 0.5, -0.25), 40), "relay": ((1.6, 2.6, 0.9), (0.3, 0.3, 0.0), 40),
             "beacon": ((0.7, 1.5, 0.75), (0, 0, 0.5), 45)}[name]
    cam_at(close[0], close[1], close[2])
    p = os.path.join(tmp, "close.png")
    render(p)
    shots.append(p)
    cam_at(Vector((d * 0.75, d * 0.75, d * 0.35)) + mid, mid, 50)
    p = os.path.join(tmp, "three_quarter.png")
    render(p)
    shots.append(p)
    grid(shots, 4, os.path.join(LOOK, name + "_views.png"))


def family():
    """The surveyor beside the new three, the old three under them, each at its size in game."""
    reset()
    studio(1600, 900)
    row = []

    def bring(path, label):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        root = bpy.data.objects.new(label, None)
        link(root)
        for o in new:
            if o.parent is None:
                o.parent = root
        bpy.context.view_layer.update()
        pts = [o.matrix_world @ Vector(c) for o in new if o.type == "MESH" for c in o.bound_box]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        return root, lo, hi

    items = [(GA, "surveyor", "survey"), (os.path.join(OUT, "survey.glb"), "survey", "survey"),
             (os.path.join(OUT, "relay.glb"), "relay", "relay"), (os.path.join(OUT, "beacon.glb"), "beacon", "beacon"),
             (os.path.join(OLD, "sat_survey.glb"), "old survey", "survey"),
             (os.path.join(OLD, "sat_comms.glb"), "old relay", "relay"),
             (os.path.join(OLD, "sat_beacon.glb"), "old beacon", "beacon")]
    xs = [27, 9, -9, -27, 9, -9, -27]  # the camera looks from +Y, so +X is on the left
    zs = [9, 9, 9, 9, -11, -11, -11]
    for (path, label, kind), x, z in zip(items, xs, zs):
        root, lo, hi = bring(path, label)
        half = max(hi.x - lo.x, hi.y - lo.y) * 0.5
        k = (SAT_R if label.startswith("old") else SAT_R_NEW)[kind] / half
        if label == "surveyor":  # it looks along -Y; turn it to the camera like the rest
            root.rotation_euler = (0, 0, math.pi)
        root.scale = (k, k, k)
        c = (lo + hi) * 0.5
        root.location = Vector((x, 0, z)) - Vector((c.x, c.y, c.z)) * k
    cam_at((14, 160, 34), (0, 0, -1), 50, ortho=72)
    render(os.path.join(LOOK, "family_sheet.png"))


def main():
    paths = write_atlas()
    bad = 0
    for name in ONLY:
        bad += build(name, paths)
    print("SATELLITES DONE inside-out %d" % bad)
    if LOOK:
        os.makedirs(LOOK, exist_ok=True)
        for name in ONLY:
            look(name)
        family()


main()
