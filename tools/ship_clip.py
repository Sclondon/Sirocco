"""Do moving parts run into each other? For poses at both ends of every channel: triangles of one part crossing another's, for the
pairs that must stay clear; and whether any stowed part shows. blender -b -P tools/ship_clip.py -- nacre2 | astrel2"""
import bpy, sys, os, math, itertools
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
name = sys.argv[-1]
bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "art", "ship", "houses", name[:-1], "v3", name + ".blend"))
X, Z = Vector((1, 0, 0)), Vector((0, 0, 1))
ob = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
rest = {n: o.matrix_local.copy() for n, o in ob.items()}
# the moves of ShipRig.HULLS, in Blender's axes (x, y, z) = Godot's (x, -z, y): turns keep their sign, right side given
T = {"nacre2": {
    "Hood": lambda c: (X, .12 * c["fold"] + .04 * c["fire"] + .03 * c["recoil"], (0, 0, 0)),
    "Cheek_R": lambda c: (Z, -.13 * c["fold"] - .03 * c["fire"] + .014 * c["turn"] + .03 * c["snap"], (0, 0, 0)),
    "Keel_R": lambda c: (X, -.11 * c["fold"] - .02 * c["fire"], (0, 0, -.235 * c["land"])),
    "Gun": lambda c: (X, 0, (0, .5 * c["fire"] - .35 * c["recoil"], 0)),
    "Bell_R": lambda c: (Z, .10 * c["turn"], (0, -.05 * c["power"], 0)),
    "Bell_C": lambda c: (Z, .10 * c["turn"], (0, -.05 * c["power"], 0)),
    "Leg_R": lambda c: (X, 0, (0, 0, -1.485 * c["land"]))},
    "astrel2": {
    "Blade_R": lambda c: (Z, -.16 * c["fold"] + .02 * c["power"] + .04 * c["turn"] + .06 * c["snap"], (0, 0, 0)),
    "Gun_R": lambda c: (X, 0, (0, .32 * c["fire"] - .2 * c["recoil"], 0)),
    "Bell_R": lambda c: (Z, .10 * c["turn"], (0, -.05 * c["power"], 0)),
    "Bell_C": lambda c: (Z, .10 * c["turn"], (0, -.05 * c["power"], 0)),
    "LegF_R": lambda c: (X, 0, (0, 0, -.905 * c["land"])),
    "LegB_R": lambda c: (X, 0, (0, 0, -.869 * c["land"]))}}[name]
CLEAR = {"nacre2": [("Hood", "Cheek_R"), ("Hood", "Cheek_L"), ("Cheek_R", "Keel_R"), ("Cheek_L", "Keel_L"), ("Keel_R", "Keel_L"), ("Gun", "Hood"), ("Gun", "Cheek_R"), ("Gun", "Cheek_L"), ("Gun", "Keel_R"),
                    ("Throat", "Hood"), ("Throat", "Cheek_R"), ("Bell_C", "Bell_R"), ("Bell_C", "Bell_L"), ("Bell_R", "Hull"), ("Bell_L", "Hull"), ("Bell_C", "Hull"), ("Leg_R", "Keel_R"), ("Leg_R", "Cheek_R"), ("Leg_R", "Bell_R")],
         "astrel2": [("Blade_R", "Blade_L"), ("Blade_R", "Bay"), ("Blade_L", "Bay"), ("Blade_R", "Bell_R"), ("Blade_L", "Bell_L"), ("Bell_C", "Bell_R"), ("Bell_C", "Bell_L"), ("Bell_R", "Hull"), ("Bell_L", "Hull"), ("Bell_C", "Hull"),
                     ("LegB_R", "Bell_R"), ("LegB_R", "Blade_R"), ("LegB_L", "Blade_L")]}[name]
OPEN = {"nacre2": [("Hull", p) for p in ("Hood", "Cheek_R", "Cheek_L", "Keel_R", "Keel_L")], "astrel2": [("Hull", "Blade_R"), ("Hull", "Blade_L")]}[name]  # (joined on purpose, the arms through the hull and the blades into their roots: counted, not failed; it also shows the test sees)
POSES = {"rest": {}, "fold": dict(fold=1), "fold over": dict(fold=1.12), "power": dict(power=1), "turn right": dict(turn=1, power=1), "turn left": dict(turn=-1, power=1),
         "dash": dict(snap=-.6), "dash back": dict(snap=.35), "fire": dict(fire=1), "recoil": dict(fire=1, recoil=1), "recoil at rest": dict(recoil=1), "land": dict(land=1), "turn in a fold": dict(fold=1, turn=1, power=1)}


def tree(o):
    return BVHTree.FromPolygons([o.matrix_world @ v.co for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons])


bad = 0
for pose, ch in POSES.items():
    c = dict.fromkeys(("fold", "power", "turn", "snap", "fire", "recoil", "land"), 0.)
    c.update(ch)
    for n, f in T.items():
        for side in ((n, 1),) if not n.endswith("_R") else ((n, 1), (n[:-1] + "L", -1)):
            cc = dict(c)
            if side[1] < 0:  # the left: mirrored, but turn goes the same way about
                cc["turn"] = -c["turn"]
            ax, an, sl = f(cc)
            if side[1] < 0 and ax == Z:
                an = -an
            m = rest[side[0]]
            ob[side[0]].matrix_local = Matrix.Translation(m.translation + Vector(sl)) @ Matrix.Rotation(an, 4, ax)
    bpy.context.view_layer.update()
    t = {n: tree(o) for n, o in ob.items()}
    hits = [(a, b, len(t[a].overlap(t[b]))) for a, b in CLEAR]
    hits = [h for h in hits if h[2]]
    bad += len(hits)
    low = min((o.matrix_world @ v.co).z for n, o in ob.items() if (pose == "land") or not n.startswith(("Leg", "Vent")) for v in o.data.vertices)
    print("CLIP %-15s %s  lowest %.2f" % (pose, hits or "clear", low), [(b, len(t[a].overlap(t[b]))) for a, b in OPEN])
    if pose == "land":
        print("     feet at", {n: round(min((o.matrix_world @ v.co).z for v in o.data.vertices), 3) for n, o in ob.items() if n.startswith(("Leg", "Keel"))})
print("CLIP fails", bad)
