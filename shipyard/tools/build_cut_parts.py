# The shipyard's part kit, v4: parts CUT OUT OF THE APPROVED FLEET SHIPS, plus side parts and sunk-in guns.
# v3 (art/retired_v3/) cut nose, body and engine from three ships. The coordinator after v3 (2026-12-22): "the mixed
# ships look like they belong in the fleet. Keep this method", then: weapons, wings or fins and side pods as separate
# mirrored parts on side and top joints; guns modelled "to sit sunk into the hull in the same texture and wear (a
# recessed cannon, a low turret, a missile bay), no stalks"; more variety in outline (a longer body, the pirate and
# the flying wing); no ring at the joints and no bulging shoulder; inside-out checks. The user's ask behind it: "a
# separate system where we can build modular space ships (still in this style), with real components like weapons,
# bodys, engines etc".
#
# Spine parts (nose | body | engine, joint type cockpit/body/engine, size M): each source ship (assets/models/ships/
# <model>.glb, never changed) is copied, welded, cleaned and sliced across its length. Each PART is scaled on its own
# (x and y by one factor, z by a factor kept within 0.75-1.15 of it) so its cut sections are about the standard
# section's width and height, then near each cut its outline is eased into the standard section (a rounded-square
# superellipse SEC_W x SEC_H): every vertex is scaled out from the joint axis by the ratio, at its angle, between the
# standard section and the hull's own outline at the cut (the outer envelope of the section, smoothed and made
# mirror-even). So the outline at a cut is the standard and any nose meets any body, while panels, dents and ridges
# keep their depth (v3 pulled every point onto the section, which made a smooth waist ring at each joint). The ease
# runs over half the part's length up to EASE_MAX, so a big body tapers to its joints instead of necking.
# The cut face is filled with the hull's own section (the cap colour) and a plain standard plate 1 cm inside it.
# Side parts (plug side_M, sockets on the bodies' flanks, mirrored by parts.gd): the flying wing's wings and the
# pirate's intake pods, cut off by a plane along the ship and sunk SINK into the body they go on.
# Top parts (plug top_S, sockets on the bodies' backs): three guns modelled here, low and sunk, textured with patches
# of the fleet's own hull paint (box-projected), bores and tubes dark.
# Colour: the five ships' colour and normal maps in one 3072x2048 atlas (3x2 tiles of 1024; the sixth tile holds the
# cap colour, a dark gunmetal and the two hull patches for the guns), each ship evened toward the Drifter's sand.
# Joints: plug <id>__plug_<type>_<size>, sockets <id>__sock_<type>_<size>_<n>[_R] (Empty: +Z out, -Y ref), glows
# <id>__glow_<n>, muzzles <id>__muzzle_<n>. A voxel grid per part (<id>.vox.json) for the builder's room check.
# Checks printed per part: faces facing inward (ray parity from each face along its normal), and for closed modelled
# parts the signed volume of every piece.
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P shipyard/tools/build_cut_parts.py
import bpy, bmesh, math, os, struct, zlib, json, base64
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
YARD = os.path.dirname(HERE)
GAME = os.path.dirname(YARD)
SRC = os.path.join(GAME, "assets", "models", "ships")
OUT = os.path.join(YARD, "parts")
VOX = 0.2

SEC_W, SEC_H, SEC_K = 3.3, 1.9, 0.55  # the standard joint section: width, height, superellipse power (<1 squarer)
EASE_MAX = 1.4                         # longest ease into the standard section (m); at most half the part
BINS = 72                              # angle bins of a section's outline
SINK = 0.3                             # how deep side and top parts sit into what they plug into
TW, TH = 3, 2                          # atlas tiles across and down (1024 each)

# spine sources: model, the two cuts (source y, nose +Y), atlas tile, nozzles (Godot model space, from Data.HULLS),
# x_keep (keep |x| under this: the pirate's pods go to their own part), triangle budgets
SHIPS = {
    "dune": dict(model="dune_ship", cuts=(0.9, -1.6), tile=(0, 0),
                 nozzles=[(-0.77, 0.3, 2.8), (0.77, 0.3, 2.8), (-0.77, -0.33, 2.8), (0.77, -0.33, 2.8)]),
    "twin": dict(model="twin_hull_gunship", cuts=(0.3, -2.0), tile=(1, 0),
                 nozzles=[(-1.05, 0.38, 3.35), (1.05, 0.38, 3.35), (-1.05, -0.43, 3.35), (1.05, -0.43, 3.35)]),
    "imp": dict(model="imperial", cuts=(1.5, -3.1), tile=(2, 0),
                nozzles=[(-0.92, 0.46, 4.4), (0.92, 0.46, 4.4), (-0.92, -0.92, 4.4), (0.92, -0.92, 4.4)]),
    "hark": dict(model="harkonnen", cuts=(2.2, -2.8), tile=(0, 1), x_keep=1.55, body_tris=3600,
                 nozzles=[(-1.03, 0.69, 3.9), (1.03, 0.69, 3.9), (-1.03, -0.69, 3.9), (1.03, -0.69, 3.9)],
                 tops=(0.3, 0.72), sides=(0.28, 0.72)),
}
# side sources: model, tile, the cut (keep x over x_cut), scale, triangle budget
SIDES = {
    "wing_delta": dict(model="flying_wing_dropship", tile=(1, 1), x_cut=1.0, scale=0.85, tris=2200),
    "hark_pod": dict(model="harkonnen", tile=(0, 1), x_cut=1.55, scale=0.62, tris=2200),
}
MISC = (2, 1)  # the sixth tile: quadrants cap (0,1), dark metal (0,0), hull patch A (1,1), hull patch B (1,0)
COLOUR_TO = "dune"


def write_png(arr, path):
    a = (np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w = a.shape[0], a.shape[1]
    a2 = a.reshape(h, -1)
    raw = b"".join(b"\x00" + a2[r].tobytes() for r in range(h))

    def chunk(t, data):
        c = struct.pack(">I", len(data)) + t + data
        return c + struct.pack(">I", zlib.crc32(t + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def load_px(path):
    im = bpy.data.images.load(path)
    w, h = im.size
    a = np.array(im.pixels[:], np.float32).reshape(h, w, 4)[..., :3]
    bpy.data.images.remove(im)
    return a  # rows bottom to top, as Blender stores them


def tile_uv(tile, u, v):
    return ((min(max(u, 0.0), 1.0) + tile[0]) / TW, (min(max(v, 0.0), 1.0) + tile[1]) / TH)


def quad_uv(q, a, b):
    """UV in a quadrant (qx, qy) of the misc tile, a and b 0..1 across it."""
    return tile_uv(MISC, (q[0] + min(max(a, 0.0), 1.0)) * 0.5, (q[1] + min(max(b, 0.0), 1.0)) * 0.5)


Q_CAP, Q_DARK, Q_PATCH_A, Q_PATCH_B = (0, 1), (0, 0), (1, 1), (1, 0)


# ---------------------------------------------------------------- atlas
def best_block(c, size=512, step=64):
    """Corner (row, col) of the size x size block of a ship's colour map with the fewest dark gaps (UV gutters)."""
    lum = c.mean(axis=2)
    small = lum.reshape(16, 64, 16, 64).mean(axis=(1, 3))  # 64 px cells
    best, at = -1.0, (0, 0)
    n = size // 64
    for r in range(0, 16 - n + 1):
        for q in range(0, 16 - n + 1):
            blk = small[r:r + n, q:q + n]
            score = float(blk.min()) + 0.2 * float(blk.mean())
            if score > best:
                best, at = score, (r * 64, q * 64)
    return at


def build_atlas():
    W, H = 1024 * TW, 1024 * TH
    alb = np.zeros((H, W, 3), np.float32)
    nrm = np.zeros((H, W, 3), np.float32)
    nrm[...] = (0.5, 0.5, 1.0)
    srcs = {}
    for key, s in SHIPS.items():
        srcs[key] = (s["model"], s["tile"])
    for key, s in SIDES.items():
        srcs[s["model"]] = (s["model"], s["tile"])
    cols, means, stds = {}, {}, {}
    for key, (model, tile) in srcs.items():
        c = load_px(os.path.join(SRC, "%s_%s_color.jpg" % (model, model)))
        m = c.mean(axis=2) > (0.004 if model == "harkonnen" else 0.04)  # skip the black outside the islands
        means[key] = c[m].mean(axis=0)
        stds[key] = c[m].std(axis=0)
        cols[key] = (c, m)
    target, tstd = means[COLOUR_TO], stds[COLOUR_TO]
    done = set()
    tiles = {}
    for key, (model, tile) in srcs.items():
        if tile in done:
            continue
        done.add(tile)
        c, m = cols[key]
        if model == "harkonnen":
            # the pirate is near black: move its mean AND spread to the Drifter's, so its plates read as sand with
            # the same light and dark (a plain gain would only lift its noise)
            k = np.clip(tstd / np.maximum(stds[key], 1e-3), 0, 3.0)
            c = np.clip(target + (c - means[key]) * k, 0, 1)
            how = "spread x %s" % (tuple(round(float(v), 2) for v in k),)
        else:
            # channel gains that bring the ship's mean to the Drifter's (a white hull turns sand but keeps its own
            # light and dark and its panel lines)
            gain = target / np.maximum(means[key], 1e-3)
            c = np.clip(c * gain, 0, 1)
            how = "gain %s" % (tuple(round(float(v), 2) for v in gain),)
        tx, ty = tile
        alb[ty * 1024:(ty + 1) * 1024, tx * 1024:(tx + 1) * 1024] = c
        n = load_px(os.path.join(SRC, "%s_%s_normal.jpg" % (model, model)))
        nrm[ty * 1024:(ty + 1) * 1024, tx * 1024:(tx + 1) * 1024] = n
        tiles[key] = (c, n)
        print("ATLAS", model, "mean", tuple(round(float(v), 3) for v in means[key]), how)
    # the misc tile, in 512 quadrants
    rng = np.random.default_rng(3)
    yy, xx = np.mgrid[0:512, 0:512].astype(np.float32)
    grain = rng.random((512, 512)).astype(np.float32)

    def put(q, img, flat=None):
        r0 = MISC[1] * 1024 + q[1] * 512
        c0 = MISC[0] * 1024 + q[0] * 512
        alb[r0:r0 + 512, c0:c0 + 512] = img
        if flat is not None:
            nrm[r0:r0 + 512, c0:c0 + 512] = flat

    lines = ((xx % 128 < 2) | (yy % 128 < 2)).astype(np.float32)
    capc = target * 0.78  # a step darker than the hull: a seam plate, not a light band
    put(Q_CAP, capc[None, None, :] * (0.94 + 0.08 * grain[..., None]) * (1.0 - 0.25 * lines[..., None]))
    put(Q_DARK, np.array((0.07, 0.065, 0.06))[None, None, :] * (0.85 + 0.3 * grain[..., None]))
    for q, key in ((Q_PATCH_A, "dune"), (Q_PATCH_B, "imp")):
        c, n = tiles[key]
        r, k = best_block(c)
        blk = c[r:r + 512, k:k + 512]
        m = blk.reshape(-1, 3).mean(axis=0)
        # the hull's sand with its plate lines and a trace of the patch's wear: the patch at full strength read as
        # camouflage at the guns' small size
        plates = target[None, None, :] * (0.95 + 0.06 * grain[..., None]) * (1.0 - 0.22 * lines[..., None])
        put(q, plates + (blk - m) * 0.3, n[r:r + 512, k:k + 512])
        print("PATCH", key, "block at", r, k)
    write_png(alb[::-1], os.path.join(OUT, "parts_albedo.png"))
    write_png(nrm[::-1], os.path.join(OUT, "parts_normal.png"))


# ---------------------------------------------------------------- the standard section
def sec_scale(x, z):
    """How far to scale (x, z) (relative to the joint centre) to land on the standard section."""
    a, b = SEC_W / 2, SEC_H / 2
    p = 2.0 / SEC_K
    f = (abs(x) / a) ** p + (abs(z) / b) ** p
    if f < 1e-12:
        return 1.0
    return f ** (-1.0 / p)


def sec_points(n=64, k=1.0):
    out = []
    for i in range(n):
        t = 2 * math.pi * (i + 0.5) / n
        c, s = math.cos(t), math.sin(t)
        r = sec_scale(c, s) * k
        out.append((c * r, s * r))
    return out


def std_r(t):
    return sec_scale(math.cos(t), math.sin(t))


# ---------------------------------------------------------------- mesh work
def load_ship(model, tile):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, model + ".glb"))
    ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.transform(ob.matrix_world)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-4)
    # drop stray pieces: islands with few faces
    seen = set()
    islands = []
    for f in bm.faces:
        if f.index in seen:
            continue
        isl = [f]
        seen.add(f.index)
        k = 0
        while k < len(isl):
            for e in isl[k].edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        isl.append(g)
            k += 1
        islands.append(isl)
    islands.sort(key=len, reverse=True)
    stray = [f for isl in islands[1:] if len(isl) < 40 for f in isl]
    bmesh.ops.delete(bm, geom=stray, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv = bm.loops.layers.uv.active
    for f in bm.faces:
        for l in f.loops:
            u, v = l[uv].uv
            l[uv].uv = tile_uv(tile, u, v)
    bnd = sum(1 for e in bm.edges if e.is_boundary)
    me = bpy.data.meshes.new("probe")
    bm.to_mesh(me)
    sb, sn = inward_faces(me)
    bpy.data.meshes.remove(me)
    print("SOURCE", model, "inward faces by ray parity %d of %d (the fleet model itself, for comparison)" % (sb, sn))
    print("SHIP", model, "faces", len(bm.faces), "islands", len(islands), "stray faces dropped", len(stray),
          "open edges", bnd)
    bpy.data.objects.remove(ob)
    return bm


def bisect(bm, co, no, keep_below):
    """Cut by a plane; keep the side against the normal (keep_below) or along it."""
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=co, plane_no=no,
                           clear_outer=keep_below, clear_inner=not keep_below)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")


def on_plane(v, co, no):
    return abs((v.co - Vector(co)).dot(Vector(no))) < 2e-4


def fill_plane(bm, co, no, uvf):
    """Close the holes a cut left on a plane with the hull's own section (n-gons), UVs by uvf(co)."""
    edges = [e for e in bm.edges if e.is_boundary and on_plane(e.verts[0], co, no) and on_plane(e.verts[1], co, no)]
    if not edges:
        return 0, 0
    res = bmesh.ops.holes_fill(bm, edges=edges, sides=0)
    faces = res["faces"]
    uv = bm.loops.layers.uv.active
    n = Vector(no)
    mid = Vector(co)
    for f in faces:
        f.normal_update()
        for l in f.loops:
            l[uv].uv = uvf(l.vert.co)
    # each fill faces out of the part: the part lies on the other side of the plane from its normal
    for f in faces:
        side = sum(((v.co - mid).dot(n) for v in bm.verts if not on_plane(v, co, no)), 0.0)
        break
    for f in faces:
        want = -1.0 if side > 0 else 1.0  # the part is along +n: the cap must face -n
        if f.normal.dot(n) * want < 0:
            f.normal_flip()
    left = sum(1 for e in bm.edges if e.is_boundary and on_plane(e.verts[0], co, no) and on_plane(e.verts[1], co, no))
    return len(faces), left


def cap_uv_xz(co):
    return quad_uv(Q_CAP, 0.5 + co.x / 6.0, 0.5 + co.z / 6.0)


def wall_uv_yz(co):
    return quad_uv(Q_PATCH_A, 0.5 + co.y * 0.18, 0.5 + co.z * 0.18)


def cap_uv_yz(co):
    return quad_uv(Q_CAP, 0.5 + co.y / 6.0, 0.5 + co.z / 6.0)


def add_plate(bm, y, sign, k=0.97, inset=0.01):
    """A plain plate of the standard section 1 cm inside the cut at y, facing out of the part (-sign along y): it
    closes the joint where the hull's own fill left a gap."""
    uv = bm.loops.layers.uv.active
    yy = y + sign * inset
    vs = [bm.verts.new((x, yy, z)) for x, z in sec_points(64, k)]
    f = bm.faces.new(vs)
    f.normal_update()
    if f.normal.y * (-sign) < 0:
        f.normal_flip()
    for l in f.loops:
        l[uv].uv = cap_uv_xz(l.vert.co)


def envelope(pts):
    """The outer outline of a section (points (x, z) about the joint centre) as radius per angle bin: the largest
    radius in each bin, gaps filled, spread one bin, smoothed, made even left to right."""
    r = [0.0] * BINS
    for x, z in pts:
        t = math.atan2(z, x) % (2 * math.pi)
        i = int(t / (2 * math.pi) * BINS) % BINS
        r[i] = max(r[i], math.hypot(x, z))
    # gaps: from the neighbours
    have = [i for i in range(BINS) if r[i] > 0]
    if not have:
        return [1.0] * BINS
    for i in range(BINS):
        if r[i] == 0:
            a = max((j for j in have if j < i), default=have[-1] - BINS)
            b = min((j for j in have if j > i), default=have[0] + BINS)
            t = (i - a) / (b - a)
            r[i] = r[a % BINS] * (1 - t) + r[b % BINS] * t
    r = [max(r[(i - 1) % BINS], r[i], r[(i + 1) % BINS]) for i in range(BINS)]
    for _ in range(2):
        r = [(r[(i - 1) % BINS] + 2 * r[i] + r[(i + 1) % BINS]) / 4 for i in range(BINS)]
    # mirror x: angle t <-> pi - t
    out = []
    for i in range(BINS):
        t = 2 * math.pi * (i + 0.5) / BINS
        j = int(((math.pi - t) % (2 * math.pi)) / (2 * math.pi) * BINS) % BINS
        out.append(max(r[i], r[j]))
    return out


def env_at(env, t):
    f = (t % (2 * math.pi)) / (2 * math.pi) * BINS - 0.5
    i = math.floor(f)
    a = f - i
    return env[i % BINS] * (1 - a) + env[(i + 1) % BINS] * a


def section_verts(bm, y):
    return [v for v in bm.verts if abs(v.co.y - y) < 2e-4]


def spine_part(src, y_hi, y_lo, tris, name, sockets_fn=None, glows=None):
    """Cut [y_lo, y_hi] (None = open) out of src, scale it to the standard, ease its cuts into the standard section,
    fill and plate them. Returns (bm, joint list in part space [(y, sign)], length, transform for points)."""
    bm = src.copy()
    if y_hi is not None:
        bisect(bm, (0, y_hi, 0), (0, 1, 0), True)
    if y_lo is not None:
        bisect(bm, (0, y_lo, 0), (0, 1, 0), False)
    joints = []  # (source y, sign: +1 the part lies above y)
    if y_hi is not None:
        joints.append((y_hi, -1))
    if y_lo is not None:
        joints.append((y_lo, +1))
    secs = []
    for jy, _s in joints:
        vs = section_verts(bm, jy)
        xs = [v.co.x for v in vs]
        zs = [v.co.z for v in vs]
        cz = (min(zs) + max(zs)) * 0.5
        w = 2 * max(abs(x) for x in xs)
        h = max(zs) - min(zs)
        secs.append((jy, cz, w, h))
    w = sum(s[2] for s in secs) / len(secs)
    h = sum(s[3] for s in secs) / len(secs)
    s_xy = SEC_W / w
    s_z = min(max(SEC_H / h, 0.75 * s_xy), 1.15 * s_xy)
    y_ref = joints[0][0]

    def cz_at(y):
        if len(secs) == 1:
            return secs[0][1]
        (y0, z0, _, _), (y1, z1, _, _) = secs[0], secs[1]
        t = min(max((y - y0) / (y1 - y0), 0.0), 1.0)
        return z0 + (z1 - z0) * t

    def place(p):
        return Vector((p.x * s_xy, (p.y - y_ref) * s_xy, (p.z - cz_at(p.y)) * s_z))

    for v in bm.verts:
        v.co = place(v.co)
    pj = [((jy - y_ref) * s_xy, sign) for jy, sign in joints]
    ys = [v.co.y for v in bm.verts]
    length = max(ys) - min(ys)
    reach = min(EASE_MAX, 0.5 * length)
    envs = []
    for jy, sign in pj:
        vs = section_verts(bm, jy)
        envs.append(envelope([(v.co.x, v.co.z) for v in vs]))

    def morph(p):
        t = math.atan2(p.z, p.x)
        k = 1.0
        for (jy, sign), env in zip(pj, envs):
            d = (p.y - jy) * sign
            if d < reach:
                u = 1.0 - max(d, 0.0) / reach
                wgt = u * u * u * (u * (u * 6 - 15) + 10)  # smootherstep: no crease where the ease ends
                k += (std_r(t) / max(env_at(env, t), 1e-3) - 1.0) * wgt
        return Vector((p.x * k, p.y, p.z * k))

    for v in bm.verts:
        v.co = morph(v.co)
    for jy, sign in pj:
        for v in bm.verts:
            if abs(v.co.y - jy) < 1e-3:
                v.co.y = jy
        nf, left = fill_plane(bm, (0, jy, 0), (0, 1, 0), cap_uv_xz)
        if left:
            # the hull's own fill left a gap: close the joint with a plain plate 1 cm inside it
            add_plate(bm, jy, sign)
        print("  %s joint at %.2f: %d fill faces, %d open edges left" % (name, jy, nf, left))
    print("SPINE %-12s scale %.2f (z %.2f) length %.2f m  ease %.2f m  sections %s" % (
        name, s_xy, s_z, length, reach, ["%.2fx%.2f" % (s[2], s[3]) for s in secs]))
    gl = [morph(place(Vector(p))) for p in (glows or [])]
    return bm, pj, length, gl


def hit(tree, origin, direction):
    loc, nrm, idx, dist = tree.ray_cast(Vector(origin), Vector(direction).normalized(), 50.0)
    if loc is None:
        raise RuntimeError("no skin under a socket ray from %s" % (origin,))
    return loc


def body_sockets(bm, name, L, tops, sides):
    """Top and side sockets on a body, on its skin: rays from above and from the right."""
    tm = bm.copy()
    bmesh.ops.triangulate(tm, faces=tm.faces)
    tree = BVHTree.FromBMesh(tm)
    js = []
    for i, f in enumerate(tops):
        y = -L * f
        # on the highest point of the skin under a gun's footprint, so a gun stands on ribs, not inside them
        p = hit(tree, (0, y, 20), (0, 0, -1))
        p.z = max(hit(tree, (gx, y + gy, 20), (0, 0, -1)).z for gx in (-0.45, 0.0, 0.45) for gy in (-0.6, 0.0, 0.6))
        js.append(("%s__sock_top_S_%d" % (name, i), axes_matrix(p, (0, 0, 1), (0, 1, 0))))
    for i, f in enumerate(sides):
        y = -L * f
        p = hit(tree, (20, y, 0), (-1, 0, 0))
        js.append(("%s__sock_side_M_%d_R" % (name, i), axes_matrix(p, (1, 0, 0), (0, 1, 0))))
    tm.free()
    return js


def side_part(key):
    s = SIDES[key]
    src = load_ship(s["model"], s["tile"])
    bm = src
    bisect(bm, (s["x_cut"], 0, 0), (1, 0, 0), False)
    vs = [v for v in bm.verts if abs(v.co.x - s["x_cut"]) < 2e-4]
    yc = (min(v.co.y for v in vs) + max(v.co.y for v in vs)) * 0.5
    zc = (min(v.co.z for v in vs) + max(v.co.z for v in vs)) * 0.5
    k = s["scale"]
    for v in bm.verts:
        v.co = Vector(((v.co.x - s["x_cut"]) * k - SINK, (v.co.y - yc) * k, (v.co.z - zc) * k))
    fill_plane(bm, (-SINK, 0, 0), (1, 0, 0), cap_uv_yz)
    js = [("%s__plug_side_M" % key, axes_matrix((0, 0, 0), (-1, 0, 0), (0, 1, 0)))]
    finish(key, bm, js, s["tris"], skip=[((-SINK, 0, 0), (1, 0, 0))])


def axes_matrix(pos, out, ref):
    out = Vector(out).normalized()
    ref = (Vector(ref) - out * out.dot(ref)).normalized()
    y = -ref
    x = y.cross(out)
    m = Matrix((x, y, out)).transposed().to_4x4()
    m.translation = Vector(pos)
    return m


# ---------------------------------------------------------------- the guns (modelled)
class Kit:
    """A small modelling kit: closed pieces into one bmesh, each face tagged plain (hull patch) or dark."""

    def __init__(self, patch):
        self.bm = bmesh.new()
        self.bm.loops.layers.uv.new("UVMap")
        self.dark = set()
        self.patch = patch

    def loft(self, rings, dark=False, cap=True):
        """Join rings (lists of Vector, same count, going round anticlockwise seen from the next ring)."""
        bm = self.bm
        vr = [[bm.verts.new(p) for p in r] for r in rings]
        fs = []
        n = len(rings[0])
        for a, b in zip(vr, vr[1:]):
            for i in range(n):
                j = (i + 1) % n
                fs.append(bm.faces.new((a[i], a[j], b[j], b[i])))
        if cap:
            fs.append(bm.faces.new(list(reversed(vr[0]))))
            fs.append(bm.faces.new(vr[-1]))
        self._fix(fs)
        if dark:
            self.dark.update(fs)
        return fs

    def _fix(self, fs):
        # outward: away from the piece's middle
        mid = Vector((0, 0, 0))
        vs = {v for f in fs for v in f.verts}
        for v in vs:
            mid += v.co
        mid /= len(vs)
        for f in fs:
            f.normal_update()
        # a lofted piece is convex-ish per ring: test each face against the middle of its own ring pair
        for f in fs:
            c = f.calc_center_median()
            if (c - mid).dot(f.normal) < 0:
                f.normal_flip()

    def ring(self, cx, cz, y, rx, rz, n=8, rot=0.0):
        """Points round the y axis (for a piece along y): anticlockwise seen from +y."""
        out = []
        for i in range(n):
            t = rot + 2 * math.pi * i / n
            out.append(Vector((cx - math.sin(t) * rx, y, cz + math.cos(t) * rz)))
        return out

    def ring_z(self, cx, cy, z, r, n=6, rot=0.0):
        """Points round the z axis (for a piece standing up): anticlockwise seen from +z."""
        return [Vector((cx + math.cos(rot + 2 * math.pi * i / n) * r, cy + math.sin(rot + 2 * math.pi * i / n) * r, z))
                for i in range(n)]

    def rect(self, x0, x1, z0, z1, y):
        return [Vector((x1, y, z0)), Vector((x1, y, z1)), Vector((x0, y, z1)), Vector((x0, y, z0))]

    def box(self, lo, hi, dark=False):
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        return self.loft([self.rect(x0, x1, z0, z1, y0), self.rect(x0, x1, z0, z1, y1)], dark)

    def bar(self, x, z, y0, y1, r, n=8, dark_end=True):
        """A round bar along y (a barrel), its front end a dark bore."""
        fs = self.loft([self.ring(x, z, y0, r, r, n), self.ring(x, z, y1, r, r, n)])
        if dark_end:
            # the bore: a dark disc just proud of the front
            self.loft([self.ring(x, z, y1 + 0.002, r * 0.62, r * 0.62, n), self.ring(x, z, y1 + 0.012, r * 0.62, r * 0.62, n)],
                      dark=True)
        return fs

    def finish_uv(self):
        """Box projection: each face into the hull patch (or the dark quadrant) by its main axis, 1 m = 0.4 of it,
        shifted so the face lies inside the quadrant."""
        uv = self.bm.loops.layers.uv.active
        for f in self.bm.faces:
            f.normal_update()
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            a, b = [(1, 2), (0, 2), (0, 1)][ax]
            pts = [(l.vert.co[a] * 0.4 + 0.5, l.vert.co[b] * 0.4 + 0.5) for l in f.loops]

            def slide(vals):
                # keep the face's place in the patch where it fits (so neighbours line up), else slide it in
                lo, hi = min(vals), max(vals)
                if lo < 0:
                    return -lo
                if hi > 1:
                    return 1 - hi
                return 0.0

            off_a = slide([p[0] for p in pts])
            off_b = slide([p[1] for p in pts])
            q = Q_DARK if f in self.dark else self.patch
            for l, (pa, pb) in zip(f.loops, pts):
                l[uv].uv = quad_uv(q, pa + off_a, pb + off_b)


def gun_cannon():
    k = Kit(Q_PATCH_A)
    # a long armoured housing, its base sunk, a sloped front; the barrel comes out of a slot in a mantlet
    def prof(y, sx=1.0, top=1.0):
        pts = [(0.55, -SINK), (0.52, 0.16), (0.34, 0.4 * top), (-0.34, 0.4 * top), (-0.52, 0.16), (-0.55, -SINK)]
        return [Vector((x * sx, y, z)) for x, z in pts]
    k.loft([prof(-1.05, 0.86, 0.7), prof(-0.88), prof(0.25), prof(0.6, 0.9, 0.55)])
    k.box((-0.2, 0.45, 0.02), (0.2, 0.78, 0.3))
    k.box((-0.42, -0.7, 0.4), (-0.26, 0.05, 0.47))
    k.bar(0.0, 0.16, 0.7, 1.55, 0.095, 8)
    k.loft([k.ring(0.0, 0.16, 1.32, 0.135, 0.135, 8), k.ring(0.0, 0.16, 1.55, 0.135, 0.135, 8)])
    k.loft([k.ring(0.0, 0.16, 1.552, 0.07, 0.07, 8), k.ring(0.0, 0.16, 1.562, 0.07, 0.07, 8)], dark=True)
    # dark vents along the flanks
    for x in (-0.535, 0.505):
        k.box((x, -0.6, -0.05), (x + 0.03, 0.05, 0.08), dark=True)
    muzzles = [(0.0, 1.57, 0.16)]
    return k, muzzles


def gun_turret():
    k = Kit(Q_PATCH_B)
    k.loft([k.ring_z(0, 0, -SINK, 0.8, 6, math.pi / 6), k.ring_z(0, 0, 0.08, 0.8, 6, math.pi / 6),
            k.ring_z(0, 0, 0.3, 0.62, 6, math.pi / 6), k.ring_z(0, 0, 0.37, 0.46, 6, math.pi / 6)])
    k.box((-0.3, 0.4, 0.06), (0.3, 0.78, 0.3))
    for x in (-0.15, 0.15):
        k.bar(x, 0.18, 0.7, 1.42, 0.06, 8)
    k.box((-0.34, -0.36, 0.36), (-0.1, -0.06, 0.46))
    k.box((-0.33, -0.35, 0.46), (-0.11, -0.07, 0.465), dark=True)
    muzzles = [(-0.15, 1.44, 0.18), (0.15, 1.44, 0.18)]
    return k, muzzles


def gun_missiles():
    k = Kit(Q_PATCH_A)
    def r(y, top, w=0.58):
        return k.rect(-w, w, -SINK, top, y)
    k.loft([r(-0.85, 0.12, 0.5), r(-0.7, 0.28), r(0.5, 0.28), r(0.78, 0.06, 0.5)])
    muzzles = []
    for y in (-0.42, -0.02, 0.38):
        for x in (-0.24, 0.24):
            k.loft([k.ring_z(x, y, 0.26, 0.16, 6), k.ring_z(x, y, 0.31, 0.16, 6)])
            k.loft([k.ring_z(x, y, 0.311, 0.115, 6), k.ring_z(x, y, 0.318, 0.115, 6)], dark=True)
            muzzles.append((x, y, 0.32))
    return k, muzzles


GUNS = {"gun_cannon": gun_cannon, "gun_turret": gun_turret, "gun_missiles": gun_missiles}


def build_gun(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    k, muzzles = GUNS[name]()
    k.finish_uv()
    vol = piece_volumes(k.bm)
    js = [("%s__plug_top_S" % name, axes_matrix((0, 0, 0), (0, 0, -1), (0, 1, 0)))]
    up = name == "gun_missiles"
    for i, m in enumerate(muzzles):
        js.append(("%s__muzzle_%d" % (name, i), axes_matrix(m, (0, 0, 1) if up else (0, 1, 0), (0, 1, 0) if up else (0, 0, 1))))
    print("GUN %s pieces %d, inside-out pieces %d (signed volume)" % (name, len(vol), sum(1 for v in vol if v <= 0)))
    # its pieces overlap (a barrel goes into its housing), so ray parity means nothing here: signed volumes instead
    finish(name, k.bm, js, 0, smooth=False, parity=False)
    REPORT[-1] = (name, REPORT[-1][1], sum(1 for v in vol if v <= 0), len(vol))


def piece_volumes(bm):
    """Signed volume of every connected piece (positive: faces point out)."""
    bm.faces.index_update()
    seen = set()
    vols = []
    for f in bm.faces:
        if f.index in seen:
            continue
        st = [f]
        seen.add(f.index)
        vol = 0.0
        while st:
            g = st.pop()
            vs = [v.co for v in g.verts]
            for i in range(1, len(vs) - 1):
                vol += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        st.append(h)
        vols.append(vol)
    return vols


# ---------------------------------------------------------------- checks, voxels, export
def inward_faces(me, skip=()):
    """Faces whose normal points into the part: a ray from the face along its normal crosses the skin an odd
    number of times. Returns (inward, tested)."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    bad = 0
    n = 0
    for f in bm.faces:
        if f.calc_area() < 1e-5:
            continue
        c = f.calc_center_median()
        # the joint faces (the hull's own fill and the plate 1 cm inside it) are left out: the plate lies inside
        # the solid on purpose, so a ray from it always crosses the fill once
        if any(abs((c - Vector(co)).dot(Vector(no))) < 0.03 for co, no in skip):
            continue
        n += 1
        odd = 0
        for jit in (Vector((0, 0, 0)), Vector((0.11, -0.07, 0.05))):
            d = (f.normal + jit).normalized()
            if d.dot(f.normal) <= 0.5:
                d = f.normal
            p = c + d * 1e-4
            hits = 0
            for _ in range(40):
                loc, nrm, idx, dist = tree.ray_cast(p, d, 100.0)
                if loc is None:
                    break
                hits += 1
                p = loc + d * 1e-4
            odd += hits % 2
        if odd == 2:
            bad += 1
            FLAGGED.append(c.copy())
    bm.free()
    return bad, n


def inside_test(tree, p):
    loc, nrm, idx, dist = tree.find_nearest(p)
    if loc is None:
        return False
    return (p - loc).dot(nrm) < 0


def voxelise(name, ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    cs = [v.co for v in bm.verts]
    lo = Vector((min(c.x for c in cs), min(c.y for c in cs), min(c.z for c in cs)))
    hi = Vector((max(c.x for c in cs), max(c.y for c in cs), max(c.z for c in cs)))
    glo = Vector((lo.x, lo.z, -hi.y))
    ghi = Vector((hi.x, hi.z, -lo.y))
    dims = [max(1, int(math.ceil((ghi[i] - glo[i]) / VOX))) for i in range(3)]
    bits = bytearray((dims[0] * dims[1] * dims[2] + 7) // 8)
    count = 0
    for iz in range(dims[2]):
        for iy in range(dims[1]):
            for ix in range(dims[0]):
                g = (glo.x + (ix + 0.5) * VOX, glo.y + (iy + 0.5) * VOX, glo.z + (iz + 0.5) * VOX)
                if inside_test(tree, Vector((g[0], -g[2], g[1]))):
                    k = ix + dims[0] * (iy + dims[1] * iz)
                    bits[k >> 3] |= 1 << (k & 7)
                    count += 1
    bm.free()
    with open(os.path.join(OUT, name + ".vox.json"), "w") as f:
        json.dump({"cell": VOX, "origin": [glo.x, glo.y, glo.z], "dims": dims,
                   "bits": base64.b64encode(bytes(bits)).decode()}, f)
    return count


REPORT = []
FLAGGED = []


def finish(name, bm, joints, tris, smooth=True, skip=(), parity=True):
    """Decimate, smooth, export with its joint empties, voxelise, check the winding."""
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    now = sum(len(p.vertices) - 2 for p in me.polygons)
    if tris and now > tris:
        mod = ob.modifiers.new("dec", "DECIMATE")
        mod.ratio = tris / now
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for p in me.polygons:
        p.use_smooth = smooth
    if smooth:
        me.set_sharp_from_angle(angle=math.radians(40))
    tri = sum(len(p.vertices) - 2 for p in me.polygons)
    d = ob.dimensions
    vox = voxelise(name, ob)
    FLAGGED.clear()
    bad, tested = inward_faces(me, skip) if parity else (0, 0)
    if FLAGGED and skip:
        near = sum(1 for c in FLAGGED if min(abs((c - Vector(co)).dot(Vector(no))) for co, no in skip) < 0.25)
        print("  flagged faces within 0.25 m of a joint: %d of %d" % (near, len(FLAGGED)))
    REPORT.append((name, tri, bad, tested))
    empties = []
    for jn, m in joints:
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
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_apply=True,
                              export_yup=True, export_materials="NONE", export_extras=False, export_tangents=False)
    print("PART %-12s tris %5d  %.1f x %.1f x %.1f m  joints %d  vox %d  inward faces %d of %d" % (
        name, tri, d.x, d.y, d.z, len(joints), vox, bad, tested))
    return ob


def build_ship(key):
    s = SHIPS[key]
    src = load_ship(s["model"], s["tile"])
    if s.get("x_keep"):
        xk = s["x_keep"]
        bisect(src, (xk, 0, 0), (1, 0, 0), True)
        bisect(src, (-xk, 0, 0), (1, 0, 0), False)
        for sx in (xk, -xk):
            # where the pods came off: a long wall in sight, so it gets hull plating, not the joints' seam colour
            fill_plane(src, (sx, 0, 0), (1, 0, 0), wall_uv_yz)
    y_n, y_e = s["cuts"]
    tris = s.get("tris", 2600)
    parts = []
    skips = []
    # nose: above y_n; its joint at its rear, at the origin
    name = key + "_nose"
    bm, pj, L, _ = spine_part(src, None, y_n, tris, name)
    parts.append((name, bm, [("%s__plug_cockpit_M" % name, axes_matrix((0, 0, 0), (0, -1, 0), (0, 0, 1)))], tris))
    skips.append([j[0] for j in pj])
    # body: between the cuts; front joint at the origin, rear at -L
    name = key + "_body"
    bm, pj, L, _ = spine_part(src, y_n, y_e, tris, name)
    Lb = -pj[1][0]
    js = [
        ("%s__plug_body_M" % name, axes_matrix((0, 0, 0), (0, 1, 0), (0, 0, 1))),
        ("%s__sock_cockpit_M_0" % name, axes_matrix((0, 0, 0), (0, 1, 0), (0, 0, 1))),
        ("%s__sock_body_M_0" % name, axes_matrix((0, -Lb, 0), (0, -1, 0), (0, 0, 1))),
        ("%s__sock_engine_M_0" % name, axes_matrix((0, -Lb, 0), (0, -1, 0), (0, 0, 1))),
    ]
    js += body_sockets(bm, name, Lb, s.get("tops", (0.5,)), s.get("sides", (0.5,)))
    parts.append((name, bm, js, s.get("body_tris", tris)))
    skips.append([j[0] for j in pj])
    # engine: below y_e; joint at its front, at the origin; glow points on the nozzles
    name = key + "_engine"
    noz = [Vector((gx, -gz, gy)) for gx, gy, gz in s["nozzles"]]  # Godot -> Blender
    bm, pj, L, gl = spine_part(src, y_e, None, tris, name, glows=noz)
    js = [("%s__plug_engine_M" % name, axes_matrix((0, 0, 0), (0, 1, 0), (0, 0, 1)))]
    for i, p in enumerate(gl):
        js.append(("%s__glow_%d" % (name, i), axes_matrix(p, (0, -1, 0), (0, 0, 1))))
    parts.append((name, bm, js, tris))
    skips.append([j[0] for j in pj])
    src.free()
    for (name, bm, js, t), sk in zip(parts, skips):
        finish(name, bm, js, t, skip=[((0, y, 0), (0, 1, 0)) for y in sk])


def main():
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_atlas()
    for key in SHIPS:
        build_ship(key)
    for key in SIDES:
        side_part(key)
    for key in GUNS:
        build_gun(key)
    print("WINDING (cut parts: faces whose normal points into the part, by ray parity from two directions;" +
          " guns: pieces with negative signed volume of all pieces):")
    for name, tri, bad, tested in REPORT:
        print("  %-12s %4d of %5d" % (name, bad, tested))
    print("CUT PARTS DONE")


main()
