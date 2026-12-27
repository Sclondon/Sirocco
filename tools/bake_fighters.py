# Paints and exports the four fighters (tools/build_fighters_v2.py) with tools/ship_bake.py: the Drifter's tan plates and
# gunmetal on one set of maps for all four. Writes assets/models/fighters/fighters.glb, a mesh a kind.
#   blender -b --factory-startup art/ship/fighters/v2/fighters.blend --python tools/bake_fighters.py
import math, os, sys
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_fighters_v2 as bf
import ship_bake as sb
import ship_parts as sp
from bake_corith import blocks, seen_only

sb.SHIPS = os.path.join(sb.ROOT, "assets", "models", "fighters")


def prep(parts):
    """Drops what is buried in another body of the same craft."""
    dirs = []
    for i in range(48):
        z = 1 - (i + 0.5) / 48
        a, r = i * 2.399963, math.sqrt(1 - z * z)
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    for k in bf.KINDS:
        vs, fs = [], []
        for n, m in ((k, 1), (k + "_R", 1), (k + "_R", -1)):
            me = bpy.data.objects[n].data
            b = len(vs)
            vs += [Vector((v.co.x * m, v.co.y, v.co.z)) for v in me.vertices]
            fs += [tuple(b + i for i in (p.vertices if m > 0 else reversed(p.vertices))) for p in me.polygons]
        tree = BVHTree.FromPolygons(vs, fs)
        for n in (k, k + "_R"):
            seen_only(bpy.data.objects[n], tree, dirs)


def copies(stage, parts):
    if stage == "ship":
        for k in bf.KINDS:
            o = bf.one(k)
            o.parent = bpy.data.objects["Fighters"]
            print("FIGHTER", k, sum(len(p.vertices) - 2 for p in o.data.polygons))


def planes(c):
    y = c.pos[:, :, 1] * 100
    for i, k in enumerate(bf.KINDS):
        m = c.is_obj(k)
        y = np.where(m, y + bf.GAP * i * 100, y)
    c.y, c.x, c.h = y, np.abs(c.pos[:, :, 0]) * 100, c.pos[:, :, 2] * 100
    return {"yx": (c.y, c.x), "yz": (c.y, c.h)}


SEAMS = []
for i, k in enumerate(bf.KINDS):
    tan = lambda c, k=k: c.is_obj(k) & (c.rid == 0)
    SEAMS += [(lambda c, tan=tan: tan(c) & (np.abs(c.nz) > 0.5), "yx", blocks(-250, 250, -8, 230, 52, 27, 5 + i, 0.35)),
              (lambda c, tan=tan: tan(c) & (np.abs(c.nz) <= 0.5), "yz", blocks(-250, 250, -140, 140, 46, 25, 25 + i, 0.35))]


def look(c, img):
    # brown weather in broad flat patches, as the sheet has it
    tan = np.isin(c.rid, [0, 6])
    n = c.vnoise(c.y / 21.0, c.x / 17.0, c.h / 17.0 + c.obj * 3.7)
    n2 = c.vnoise(c.y / 7.0, c.x / 7.0, c.h / 7.0 + 40)
    k = (np.clip((0.7 * n + 0.3 * n2 - 0.52) * 9, 0, 1) * 0.42 * tan)[..., None]
    img[:] = img * (1 - k) + c.col(0.50, 0.385, 0.26) * k
    # little dark hatches here and there
    h = lambda a, b: np.modf(np.abs(np.sin(np.floor(a) * 12.9898 + np.floor(b) * 78.233 + 3.1) * 43758.5453))[0]
    up = np.abs(c.nz) > 0.5
    b = np.where(up, c.x, c.h + 300)
    m = tan & (h(c.y / 19.0, b / 14.0) > 0.91) & (np.abs((c.y / 19.0) % 1.0 - 0.5) < 0.24) & (np.abs((b / 14.0) % 1.0 - 0.5) < 0.17)
    img[m] = c.col(0.27, 0.255, 0.25)
    # the cockpit's glass catches the sky along its top
    g = c.rid == 3
    img[g] = (c.col(0.09, 0.125, 0.17) * (0.8 + 1.1 * np.clip((c.h % 40) / 40, 0, 1) ** 2)[..., None])[g]


def glow(c):
    emi = np.zeros(c.on.shape + (3,), np.float32)
    emi[c.rid == 4] = c.col(1.0, 0.40, 0.09)
    return emi


if __name__ == "__main__":
    sb.run(dict(name="fighters", art=bf.ART, seams=SEAMS, plates=[], glow=glow, look=look, cull=(), prep=prep, planes=planes, copies=copies, sym=bf.KINDS, far=False,
                line=1.45, seam_col=(0.29, 0.235, 0.185), base=(0.635, 0.568, 0.480), gun=(0.225, 0.238, 0.268), stain=0.6, chips=0.6, gold=(0.86, 0.60, 0.16), glow_col=(0.95, 0.50, 0.18), role_small={"black": 0.5, "steel": 0.7, "dark": 0.6}, ao=0.22))
    d = os.environ.get("LOOK")
    if d:
        bpy.ops.wm.open_mainfile(filepath=os.path.join(bf.ART, "fighters_painted.blend"))
        bf.look(d, True)
