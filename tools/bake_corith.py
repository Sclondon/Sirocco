# Paints and exports Corith (tools/build_corith.py) with tools/ship_bake.py: pale worn stone in great blocks, black bands,
# bronze clamps, the gallery's gold light. The 72 degrees that were built are painted once and turned round five times.
#   blender -b --factory-startup art/ship/houses/corith/v2/corith.blend --python tools/bake_corith.py
import math, os, random, sys
import bpy, bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_corith as bc
import ship_bake as sb
import ship_parts as sp
from ship_bake import rect


def with_normals(ob, change):
    """Runs change(bmesh) on a part and gives what is left of it the normals it had (they were set by hand)."""
    me = ob.data
    key = lambda v: (round(v[0], 4), round(v[1], 4), round(v[2], 4))
    ns = {key(p.center): {me.loops[li].vertex_index: me.corner_normals[li].vector.copy() for li in p.loop_indices} for p in me.polygons}
    co = {key(p.center): {key(me.vertices[me.loops[li].vertex_index].co): me.corner_normals[li].vector.copy() for li in p.loop_indices} for p in me.polygons}
    bm = bmesh.new()
    bm.from_mesh(me)
    change(bm)
    bm.to_mesh(me)
    bm.free()
    out = []
    for p in me.polygons:
        t = co.get(key(p.center), {})
        for li in p.loop_indices:
            n = t.get(key(me.vertices[me.loops[li].vertex_index].co))
            out.append(tuple(n if n is not None else p.normal))
    me.normals_split_custom_set(out)


def seen_only(ob, tree, dirs):
    """Drops the faces of a part that nothing outside can see past the rest of the ship."""
    n = [0]

    def go(bm):
        kill = []
        for f in bm.faces:
            q = f.normal.to_track_quat("Z", "Y")
            c = f.calc_center_median()
            vs = [v.co for v in f.verts]
            pts = [c] + [c.lerp(v, k) for v in vs for k in (0.9, 0.5)]
            for i in range(1, len(vs) - 1):
                for j in range(8):
                    a, b = (j * 0.7549 + 0.17) % 1.0, (j * 0.5698 + 0.41) % 1.0
                    if a + b > 1:
                        a, b = 1 - a, 1 - b
                    pts.append(vs[0] + (vs[i] - vs[0]) * (a * 0.96 + 0.01) + (vs[i + 1] - vs[0]) * (b * 0.96 + 0.01))
            if not any(tree.ray_cast(p + f.normal * 0.001, q @ d)[0] is None for p in pts for d in dirs):
                kill.append(f)
        n[0] = sum(len(f.verts) - 2 for f in kill)
        bmesh.ops.delete(bm, geom=kill, context="FACES")
    with_normals(ob, go)
    print("HIDDEN", ob.name, n[0])


def tree_of(obs):
    vs, fs = [], []
    for o in obs:
        b = len(vs)
        vs += [o.matrix_world @ v.co for v in o.data.vertices]
        fs += [tuple(b + i for i in p.vertices) for p in o.data.polygons]
    return BVHTree.FromPolygons(vs, fs)


def BACK(f):
    """The drum's back and top, against the gallery's own."""
    c = f.calc_center_median()
    r = math.hypot(c.x, c.y)
    return r > 3.7 and (f.normal.x * c.x + f.normal.y * c.y) / r > -0.3


def HUNG(f):
    c = f.calc_center_median()
    r = math.hypot(c.x, c.y)
    return len(f.verts) == 4 and f.calc_area() < 0.08 and ((abs(r - 5.72) < 0.03 and (f.normal.x * c.x + f.normal.y * c.y) / r < -0.9) or (f.normal.z < -0.9 and abs(c.z - 1.0) < 0.01))


def prep(parts):
    src = [o for o in parts if o.name.split("_")[0] in bc.COPIED]
    all_ = {o.name: [bc.turned(o, "tmp", k) for k in range(bc.FOLD)] for o in src}
    kind = lambda *k: [c for n, cs in all_.items() if n.split("_")[0] in k for c in cs]
    dirs = []
    for i in range(40):
        z = 1 - (i + 0.5) / 40
        a, r = i * 2.399963, math.sqrt(1 - z * z)
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    still = tree_of(kind("Wall", "Tower"))
    gallery = tree_of(kind("Wall", "Drum"))         # (the drum turns, so the piers in front of it do not count)
    for o in src:
        k = o.name.split("_")[0]
        if k in ("Wall", "Tower"):
            seen_only(o, still, dirs)
            if k == "Wall":             # (the undersides of the clamps, a finger off the wall)
                with_normals(o, lambda bm: bmesh.ops.delete(bm, geom=[f for f in bm.faces if HUNG(f)], context="FACES"))
        elif k == "Drum":
            seen_only(o, gallery, dirs)
            with_normals(o, lambda bm: bmesh.ops.delete(bm, geom=[f for f in bm.faces if BACK(f)], context="FACES"))
        elif k == "Cap":
            seen_only(o, tree_of(all_[o.name][:1]), dirs)
    for cs in all_.values():
        for c in cs:
            bpy.data.objects.remove(c)


def copies(stage, parts):
    src = [o for o in parts if o.name.split("_")[0] in bc.COPIED]
    if stage == "ao":
        for o in src:
            for k in range(1, bc.FOLD):
                bc.turned(o, "%s_t%d_L" % (o.name, k), k)
        return
    rt = next(o for o in bpy.context.scene.objects if o.type == "EMPTY" and o.parent is None)
    for o in bc.fuse(bc.ring(src)):
        o.parent = rt
    for o in src:
        bpy.data.objects.remove(o)


# ------------------------------------------------------------------ where the lines go, in cm

def planes(c):
    x, y, z = (c.pos[:, :, i] * 100 for i in range(3))
    ang = np.degrees(np.arctan2(x, y))
    r = np.hypot(x, y)
    wall = c.is_obj("Wall", "Drum", "Skirt")
    mid = np.where(wall, np.round(ang / 36) * 36, np.round((ang - 18) / 36) * 36 + 18)
    rel = np.radians(ang - mid)
    c.arc, c.r, c.h = rel * 560, r, z
    c.rt, c.tt = r * np.cos(rel), r * np.sin(rel)          # a tower's own frame: out, along
    c.k = (np.round((ang - np.where(wall, 0, 18)) / 36) % 2).astype(int)
    m = np.radians(mid)
    c.out = c.nor[:, :, 0] * np.sin(m) + c.nor[:, :, 1] * np.cos(m)
    c.side = c.nor[:, :, 0] * np.cos(m) - c.nor[:, :, 1] * np.sin(m)
    return {"az": (c.arc, c.h), "ar": (c.arc, c.r), "tz": (c.tt, c.h), "rz": (c.rt, c.h), "tr": (c.tt, c.rt)}


def blocks(x0, x1, y0, y1, bw, bh, seed, gap=0.12):
    """The joints of a wall of great uneven blocks: courses, with upright joints that never line up; some left out."""
    rnd = random.Random(seed)
    out = []
    y = y0
    last = []
    while y < y1 - bh * 0.4:
        h = min(bh * rnd.uniform(0.75, 1.3), y1 - y)
        if y > y0:
            out.append([(x0, y), (x1, y)])
        x = x0 + bw * rnd.uniform(0.3, 1.0)
        now = []
        while x < x1 - bw * 0.2:
            if any(abs(x - l) < bw * 0.18 for l in last):
                x += bw * 0.25
            if rnd.random() > gap:
                out.append([(x, y), (x, min(y + h, y1))])
                if rnd.random() < 0.28:          # a smaller stone let in beside the joint
                    q = y + h * rnd.uniform(0.35, 0.65)
                    out.append([(x, q), (min(x + bw * 0.45, x1), q)])
            now.append(x)
            x += bw * rnd.uniform(0.7, 1.35)
        last = now
        y += h
    return out


def build_seams():
    S = []
    for k in (0, 1):
        w = lambda c, k=k: c.is_obj("Wall_%d" % k) & (c.rid == 0)
        S += [(lambda c, w=w: w(c) & (c.r > 555) & (np.abs(c.nz) < 0.5), "az", blocks(-150, 150, -66, 56, 74, 61, 3 + k, 0.2)),
              (lambda c, w=w: w(c) & (c.nz > 0.5) & (c.r < 508), "ar", blocks(-176, 176, 362, 507, 88, 73, 11 + k, 0.1)),
              (lambda c, w=w: w(c) & (c.h > 84) & (c.r > 510), "ar", [[(a, 505), (a, 580)] for a in (-133, -76, 0, 57, 114)]),
              (lambda c, w=w: w(c) & (c.r < 400) & (np.abs(c.nz) < 0.6), "az", [[(a, -125), (a, 60)] for a in (-120, -60, 0, 60, 120)])]
        t = lambda c, k=k: c.is_obj("Tower_%d" % k, "Cap_%d" % k) & (c.rid == 0)
        for sg in (1, -1):
            S.append((lambda c, t=t, sg=sg: t(c) & (c.out * sg > 0.6) & (c.rt > 430), "tz", blocks(-90, 90, -205, 238, 62, 55, 21 + k + 5 * sg, 0.35)))
            S.append((lambda c, t=t, sg=sg: t(c) & (c.side * sg > 0.6), "rz", blocks(300, 705, -205, 238, 84, 55, 41 + k + 5 * sg, 0.25)))
        S.append((lambda c, t=t: t(c) & (c.nz > 0.6), "tr", [[(-95, r), (95, r)] for r in (360, 415, 470, 585, 640)]))
        S.append((lambda c, t=t: t(c) & (c.nz < -0.4), "tr", [[(-95, r), (95, r)] for r in (560, 640)] + [[(0, 500), (0, 700)]]))
    S.append((lambda c: c.is_obj("Skirt") & (np.abs(c.nz) < 0.95), "ar", [[(a, 400), (a, 560)] for a in range(-170, 171, 34)]))
    S.append((lambda c: c.is_obj("Wall") & (c.rid == 5), "ar", [[(a, 330), (a, 460)] for a in range(-165, 171, 47)] + [[(-180, 400), (180, 400)]]))
    return S


def look(c, img):
    # (painted cooler than the sheet: the game's warm light turns its grey stone to sand)
    # rain and rust: dark runs down the walls, strongest under the bronze and the bands
    steep = np.abs(c.nz) < 0.6
    across = np.where(c.is_obj("Tower", "Cap"), np.where(np.abs(c.side) > 0.6, c.rt, c.tt), c.arc)
    n = c.vnoise(across / 6.5, c.h / 85.0, c.k * 7.0 + 3)
    runs = np.clip((n - 0.55) * 5.0, 0, 1) * steep
    under = np.zeros_like(runs)
    for z0, deep in ((56, 75), (118, 90), (-72, 25), (-112, 60)):
        under = np.maximum(under, np.where(c.h < z0, np.clip(1 - (z0 - c.h) / deep, 0, 1), 0))
    stone = np.isin(c.rid, [0, 6])
    k = (runs * (0.22 + 0.55 * under))[..., None] * stone[..., None]
    img[:] = img * (1 - k) + c.col(0.30, 0.265, 0.245) * k
    # broad cloudy staining, so no two walls are one flat tone
    m = np.clip((c.vnoise(across / 38.0, c.h / 30.0, c.k * 9.0 + 11) - 0.5) * 2.2, 0, 1)[..., None] * 0.24 * stone[..., None]
    img[:] = img * (1 - m) + c.col(0.40, 0.40, 0.42) * m
    # the bronze is dark, and bright only where it is rubbed
    au = np.isin(c.rid, [10, 11])
    img[au] *= (0.62 + 0.5 * c.wear * np.clip(c.fine * 2 - 0.5, 0, 1) + 0.25 * (c.mid - 0.5))[..., None][au]
    # gold and black courses painted round the wall: under the clamps, round the open middle
    w = c.is_obj("Wall") & (c.rid == 0)
    gold, black = c.col(0.60, 0.44, 0.20) * (0.7 + 0.6 * c.fine)[..., None], c.col(0.13, 0.13, 0.14) * (0.8 + 0.4 * c.mid)[..., None]
    for r0, r1, z0, z1, paint in ((555, 566, 49, 54, gold), (330, 350, 51, 57, gold), (330, 350, 40, 51, black), (330, 350, 34, 40, gold), (330, 350, -106, -100, gold), (330, 350, -114, -106, black)):
        m = w & (c.r > r0) & (c.r < r1) & (c.h > z0) & (c.h < z1) & (np.abs(c.nz) < 0.75)
        img[m] = paint[m]
    # openings in the inside of the parapet
    m = w & (c.r > 505) & (c.r < 513) & (c.h > 83) & (c.h < 98) & (np.abs(c.nz) < 0.9) & (np.abs((c.arc / 21.0) % 1.0 - 0.5) < 0.33)
    img[m] = black[m] * 1.1
    # what stands in the gallery's light is warmer
    warm = ((c.r < 412) & stone & (c.h < 45))[..., None] * 0.22
    img[:] = img * (1 - warm) + c.col(0.95, 0.75, 0.46) * warm


def glow(c):
    emi = np.zeros(c.on.shape + (3,), np.float32)
    stone = np.isin(c.rid, [0, 6])
    emi[stone] = c.col(0.150, 0.166, 0.205)        # (even, no direction: the game's warm light turned pale stone tan)
    gal = (c.r < 412) & (c.h < 45) & (c.is_obj("Wall", "Tower"))
    k = np.clip(1.0 - (c.h + 130) / 200, 0.25, 1.0)[..., None]
    emi = np.where(gal[..., None], np.maximum(emi, c.col(0.62, 0.43, 0.20) * k * np.where(c.rid == 2, 0.55, 0.8)[..., None]), emi)
    emi[(c.rid == 4)] = c.col(1.0, 0.76, 0.36)
    emi[(c.rid == 4) & c.is_obj("Bell")] = c.col(1.0, 0.86, 0.55)
    d = c.is_obj("Drum") & (c.rid != 4)
    emi[d] = c.col(0.12, 0.08, 0.035)
    return emi


if __name__ == "__main__":
    sb.run(dict(name="corith", art=bc.ART, seams=build_seams(), plates=[], glow=glow, look=look, cull=(), far_drop=("Gun",), prep=prep, planes=planes, copies=copies,
                stain=0.45, base=(0.675, 0.70, 0.755), gun=(0.135, 0.140, 0.155), grime=(0.56, 0.55, 0.55), pale=(0.80, 0.83, 0.88), seam_col=(0.27, 0.26, 0.265), chips=0.35,
                chip_col=(0.38, 0.37, 0.37), dust=0.12, edge=0.75, edge2=0.5, slab=0.0, gold=(0.62, 0.46, 0.22), line=1.35, glow_col=(0.70, 0.50, 0.24), rough=0.85, metallic=0.05,
                small={"Drum": 0.7, "Skirt": 0.55, "Bell": 0.6, "Gun": 0.6}, role_small={"black": 0.35, "steel": 0.6, "dark": 0.7}, ao=0.7))
    d = os.environ.get("LOOK")
    if d:
        bpy.ops.wm.open_mainfile(filepath=os.path.join(bc.ART, "corith_painted.blend"))
        bc.look(d, True)
