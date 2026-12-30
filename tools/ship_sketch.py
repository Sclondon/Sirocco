"""Shared parts for the rough house ship designs (art/ship/houses/<house>/v3): lofted tubes, lathes, distance-field
skins, plain materials, and the pictures for their sheets. Nose +Y, up +Z."""
import bpy, os, math
import numpy as np
from mathutils import Vector

MATS = {  # colour, rough, metal, coat, glow colour, glow strength
    "pearl": ((.80, .60, .74), .34, 0, .5, None, 0),
    "mauve": ((.34, .17, .42), .42, 0, .4, None, 0),
    "plum": ((.10, .035, .14), .55, 0, .2, None, 0),
    "bud": ((.16, .03, .22), .15, 0, .8, (.75, .2, .9), .16),
    "glow_n": ((.4, .1, .45), .5, 0, 0, (.95, .25, .85), 1.5),
    "blue": ((.011, .028, .095), .42, .1, .25, None, 0),
    "night": ((.006, .012, .035), .55, 0, .1, None, 0),
    "bronze": ((.42, .24, .10), .36, .8, 0, None, 0),
    "parch": ((.66, .57, .42), .55, 0, .1, None, 0),
    "mirror": ((.035, .07, .15), .16, .7, 0, (.25, .5, 1.0), .0),
    "glow_a": ((.2, .4, .6), .5, 0, 0, (.40, .70, 1.0), 1.7),
}


def mat(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    col, ro, me, coat, gc, gs = MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*col, 1)
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = ro
    b.inputs["Metallic"].default_value = me
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = .25
    if name == "pearl":  # rose when seen square on, pale violet-blue at the edges
        t = m.node_tree
        lw, mx = t.nodes.new("ShaderNodeLayerWeight"), t.nodes.new("ShaderNodeMixRGB")
        lw.inputs["Blend"].default_value = .45
        mx.inputs[1].default_value = (*col, 1)
        mx.inputs[2].default_value = (.50, .52, .84, 1)
        t.links.new(lw.outputs["Facing"], mx.inputs[0])
        t.links.new(mx.outputs[0], b.inputs["Base Color"])
    if gc:
        b.inputs["Emission Color"].default_value = (*gc, 1)
        b.inputs["Emission Strength"].default_value = gs
    return m


def mesh(name, V, F, mats, idx=None):
    """An object from arrays. The faces are turned outward by the signed volume."""
    V = np.asarray(V, float)
    F = np.asarray(F, int)
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    vol = np.einsum("ij,ij->", a, np.cross(b, c))
    if F.shape[1] == 4:
        vol += np.einsum("ij,ij->", a, np.cross(c, V[F[:, 3]]))
    if vol < 0:
        F = F[:, ::-1]
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(V))
    me.vertices.foreach_set("co", V.ravel())
    n = F.shape[1]
    me.loops.add(F.size)
    me.loops.foreach_set("vertex_index", F.ravel())
    me.polygons.add(len(F))
    me.polygons.foreach_set("loop_start", np.arange(len(F)) * n)
    for m in mats:
        me.materials.append(mat(m))
    if idx is not None:
        me.polygons.foreach_set("material_index", np.asarray(idx, np.int32))
    me.polygons.foreach_set("use_smooth", np.ones(len(F), bool))
    me.update(calc_edges=True)
    me.validate()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def grid_faces(n, m, closed=True):
    i, j = np.meshgrid(np.arange(n - 1), np.arange(m if closed else m - 1), indexing="ij")
    k = (j + 1) % m
    return np.stack([i * m + j, (i + 1) * m + j, (i + 1) * m + k, i * m + k], -1).reshape(-1, 4)


def spline(P, n):
    """Catmull-Rom through the points, evenly spaced by length. Columns past the third (radii) come along."""
    P = np.asarray(P, float)
    Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out = []
    for i in range(1, len(Q) - 2):
        t = np.linspace(0, 1, 60, endpoint=False)[:, None]
        a, b, c, d = Q[i - 1], Q[i], Q[i + 1], Q[i + 2]
        out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    out = np.vstack(out + [P[-1:]])
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(out[:, :3], axis=0), axis=1))]
    u = np.linspace(0, s[-1], n)
    return np.stack([np.interp(u, s, out[:, k]) for k in range(P.shape[1])], 1)


def frames(P, up=(1, 0, 0)):
    """Two directions across a curve, the first kept as near `up` as it can be."""
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1)[:, None]
    up = np.asarray(up, float)
    A = up - T * (T @ up)[:, None]
    A /= np.linalg.norm(A, axis=1)[:, None]
    return A, np.cross(T, A)


def tube(name, P, ra, rb, mats, groove=0, count=12, m=128, up=(1, 0, 0), twist=0., mask=None, sharp=.5, power=1.):
    """A loft along P with half-widths ra (along `up`) and rb. groove is the depth as a part of the radius."""
    P = np.asarray(P, float)
    n = len(P)
    ra, rb = (np.broadcast_to(np.asarray(x, float), n) for x in (ra, rb))
    A, B = frames(P, up)
    th = np.linspace(0, 2 * np.pi, m, endpoint=False)
    t = np.linspace(0, 1, n)[:, None]
    g = np.abs(np.sin(count * .5 * th[None] + twist * t * np.pi)) ** sharp
    k = 1 - groove * (1 - g)
    c, s = np.cos(th), np.sin(th)
    c, s = np.sign(c) * np.abs(c) ** power, np.sign(s) * np.abs(s) ** power
    V = P[:, None] + A[:, None] * (ra[:, None] * c * k)[..., None] + B[:, None] * (rb[:, None] * s * k)[..., None]
    V = np.vstack([V.reshape(-1, 3), P[0], P[-1]])
    Q = grid_faces(n, m)
    j = np.arange(m)
    j2 = (j + 1) % m
    F = np.vstack([Q[:, [0, 1, 2]], Q[:, [0, 2, 3]], np.stack([np.full(m, n * m), j, j2], 1),
                   np.stack([np.full(m, n * m + 1), (n - 1) * m + j2, (n - 1) * m + j], 1)])
    idx = None
    if mask is not None:
        q = (np.asarray(mask(t, th[None], g)).astype(int) * np.ones((n, m), int))[:-1].ravel()
        idx = np.r_[q, q, np.zeros(2 * m, int)]
    return mesh(name, V, F, mats, idx)


def lathe(name, prof, mod, mats, m=720, mask=None):
    """prof: (n, 2) of radius and height, meeting the axis at both ends. mod(r, z, th, t) -> r, z."""
    prof = np.asarray(prof, float)
    n = len(prof)
    th = np.linspace(0, 2 * np.pi, m, endpoint=False)[None]
    t = np.linspace(0, 1, n)[:, None]
    r, z = mod(prof[:, :1] * np.ones((1, m)), prof[:, 1:] * np.ones((1, m)), th, t)
    V = np.stack([r * np.cos(th), r * np.sin(th), z], -1).reshape(-1, 3)
    idx = None if mask is None else (np.asarray(mask(t, th)).astype(int) * np.ones((n, m), int))[:-1].ravel()
    return mesh(name, V, grid_faces(n, m), mats, idx)


def sdf_mesh(lo, hi, res, f):
    """The skin where f(X, Y, Z) = 0, as vertices and quads."""
    import pyopenvdb as vdb
    lo, hi = np.asarray(lo, float), np.asarray(hi, float)
    ax = [np.arange(lo[k], hi[k] + res, res, dtype=np.float32) for k in range(3)]
    D = np.empty([len(a) for a in ax], np.float32)
    Y, Z = np.meshgrid(ax[1], ax[2], indexing="ij")
    for i, x in enumerate(ax[0]):
        D[i] = f(float(x), Y, Z)
    g = vdb.FloatGrid(4 * res)
    g.copyFromArray(np.clip(D, -4 * res, 4 * res), tolerance=0)
    P, Q = g.convertToQuads(isovalue=0)
    return P.astype(float) * res + lo, Q.astype(int)


def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def cone(x, Y, Z, a, b, ra, rb):
    """Distance to a capsule whose radius runs from ra to rb, over a slice at x."""
    d = b - a
    h = np.clip(((x - a[0]) * d[0] + (Y - a[1]) * d[1] + (Z - a[2]) * d[2]) / (d @ d), 0, 1)
    return np.sqrt((x - a[0] - d[0] * h) ** 2 + (Y - a[1] - d[1] * h) ** 2 + (Z - a[2] - d[2] * h) ** 2) - (ra + (rb - ra) * h)


def co(ob):
    V = np.empty(len(ob.data.vertices) * 3)
    ob.data.vertices.foreach_get("co", V)
    return V.reshape(-1, 3)


def set_co(ob, V):
    ob.data.vertices.foreach_set("co", np.asarray(V, float).ravel())
    ob.data.update()


def turn(obs, deg, about=(0, 0, 0)):
    """Tip parts nose-ward (positive: the top goes forward) about the X axis."""
    a = math.radians(-deg)
    R = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
    for o in obs:
        set_co(o, (co(o) - about) @ R.T + about)


# ---------------------------------------------------------------- pictures
VIEWS = {"hero": ((-.80, 1.0, .42), 1600, 1200), "side": ((-1, 0, 0.0), 900, 600), "front": ((0, 1, 0.0), 900, 600),
         "rear": ((.35, -1, .62), 900, 600)}


def shoot(out, name, col, views=None, samples=48, scale=1.):
    """The views in the light of the sheet of all house ships, on a clear background."""
    sc = bpy.context.scene
    P = []
    tris = 0
    for o in [o for o in sc.objects if o.type == "MESH"]:
        o.data.calc_loop_triangles()
        tris += len(o.data.loop_triangles)
        M = np.array(o.matrix_world)
        P.append(co(o) @ M[:3, :3].T + M[:3, 3])
    P = np.vstack(P)
    print("SIZE", name, "w l h", np.round(P.max(0) - P.min(0), 2), "triangles", tris)
    cd = bpy.data.cameras.new("c")
    cam = bpy.data.objects.new("c", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    cd.lens = 70
    for vec, e, cl, ang in [((-.2, 1.0, 1.1), 4.0, (1, .95, .88), 4), ((1, -.6, .35), 5.0, col, 8), ((-1, .2, -.1), 1.1, (.75, .85, 1), 30)]:
        l = bpy.data.lights.new("s", "SUN")
        l.energy, l.color, l.angle = e, cl, math.radians(ang)
        o = bpy.data.objects.new("s", l)
        o.rotation_euler = (-Vector(vec)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (.022, .025, .032, 1)
    bg.inputs[1].default_value = 1.6
    sc.render.engine = "CYCLES"
    pr = bpy.context.preferences.addons["cycles"].preferences
    pr.compute_device_type = "OPTIX"
    pr.get_devices()
    for q in pr.devices:
        q.use = q.type == "OPTIX"
    sc.cycles.device = "GPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = .3
    for v in views or VIEWS:
        d, pw, ph = VIEWS[v]
        d = Vector(d).normalized()
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        bpy.context.view_layer.update()
        sc.render.resolution_x, sc.render.resolution_y = int(pw * scale), int(ph * scale)
        R = np.array(cam.matrix_world.to_3x3())
        rx, ry, dn = R[:, 0], R[:, 1], np.array(d)
        us, vs = P @ rx, P @ ry
        c = rx * (us.max() + us.min()) / 2 + ry * (vs.max() + vs.min()) / 2 + dn * ((P @ dn).max() + (P @ dn).min()) / 2
        tx = 18 / 70 * .88
        ty = 18 / 70 * ph / pw * .84
        q = P - c
        dist = (np.maximum(np.abs(q @ rx) / tx, np.abs(q @ ry) / ty) + q @ dn).max()
        cam.location = c + dn * dist
        cd.clip_end = dist * 10
        sc.render.filepath = os.path.join(out, "%s_%s.png" % (name, v))
        bpy.ops.render.render(write_still=True)
