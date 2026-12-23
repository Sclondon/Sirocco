# Speaker busts for the event box (the user, 2026-12-23: "We need character models in instead of just simple
# sillouhettes", then "The animated models should go here when they talk to you", an arch drawn over the box).
# Head and shoulders, shown as a hologram in the speaker's colour, about 210 x 190 px on a 390-wide phone.
#
#   blender -b --factory-startup -P tools/build_busts.py [-- --only pirate,karst] [--look <dir>]
#
# Each bust: one skinned mesh (parts joined, each part rigidly or blended onto a few bones), greyscale vertex colours
# (RGB = how light the surface is, ambient occlusion baked in; A = 1 where it glows: visors, lenses), one armature
# (chest, neck, head, jaw), three actions keyed here: idle (a slow breath, small head moves), talk (the jaw or mask
# working, nods, shoulders), react (a turn away or a nod). -> assets/models/busts/<name>.glb, art/busts/<name>.blend.
# Front is -Y in Blender (+Z in glTF: toward Godot's default camera), up +Z, metres, the cut at z = 0.
# All shapes are original. Shapes and numbers are Claude's picks.

import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "busts")
ART = os.path.join(ROOT, "art", "busts")
FPS = 30
BUDGET = 11000  # triangles a bust (shown up to ~600 px tall on a phone)

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = None
LOOK = None
for i, a in enumerate(args):
	if a == "--only":
		ONLY = args[i + 1].split(",")
	if a == "--look":
		LOOK = args[i + 1]


def clear():
	bpy.ops.wm.read_factory_settings(use_empty=True)


def smooth01(a, b, x):
	t = min(1.0, max(0.0, (x - a) / (b - a)))
	return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- shapes

def sring(cx, cy, z, rx, ry, n, p=2.0, a0=None, a1=None, jag=0.0, folds=0, fold_amp=0.0, phase=0.0, zf=None):
	"""A superellipse ring (closed) or an arc a0..a1 (degrees, counter-clockwise seen from above, -90 = front).
	folds: cloth folds, the radius rippled fold_amp (a share) that many times round; zf(x, y): a height change by place
	(a collar higher at the back); jag: a torn hem (alternate points up and down)."""
	pts = []
	if a0 is None:
		angs = [2 * math.pi * i / n for i in range(n)]
	else:
		angs = [math.radians(a0 + (a1 - a0) * i / (n - 1)) for i in range(n)]
	for i, a in enumerate(angs):
		c, s = math.cos(a), math.sin(a)
		k = 1.0
		if folds:
			k += fold_amp * (math.sin(a * folds + phase) + 0.45 * math.sin(a * folds * 2.3 + phase * 1.7))
		x = math.copysign(abs(c) ** (2.0 / p), c) * rx * k
		y = math.copysign(abs(s) ** (2.0 / p), s) * ry * k
		zz = z + (jag * (1 if i % 2 else -1) * (0.6 + 0.4 * math.sin(i * 2.7)) if jag else 0.0)
		if zf:
			zz += zf(x, y)
		pts.append(Vector((cx + x, cy + y, zz)))
	return pts


def bevel(ob, w=0.003, seg=2, angle=40):
	m = ob.modifiers.new("b", "BEVEL")
	m.width = w
	m.segments = seg
	m.limit_method = "ANGLE"
	m.angle_limit = math.radians(angle)
	bpy.context.view_layer.objects.active = ob
	bpy.ops.object.modifier_apply(modifier="b")


def loft(name, rings, cap0=True, cap1=True, closed=True, loop=False):
	"""Quads between rings (all the same count). Rings run counter-clockwise seen from above and go up, so faces point
	out. loop: the last ring joins the first (a tube folded back on itself, e.g. a collar)."""
	bm = bmesh.new()
	vs = [[bm.verts.new(p) for p in r] for r in rings]
	n = len(rings[0])
	m = n if closed else n - 1
	pairs = list(range(len(rings) - 1)) + ([len(rings) - 1] if loop else [])
	for k in pairs:
		a, b = vs[k], vs[(k + 1) % len(rings)]
		for i in range(m):
			j = (i + 1) % n
			bm.faces.new((a[i], a[j], b[j], b[i]))
	if closed and not loop:
		if cap0:
			bm.faces.new(list(reversed(vs[0])))
		if cap1:
			bm.faces.new(vs[-1])
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	return ob


def ellipsoid(name, c, r, seg=16, rings=10):
	pts = []
	for k in range(rings + 1):
		v = -math.pi / 2 + math.pi * k / rings
		z = math.sin(v)
		rr = math.cos(v)
		if k == 0 or k == rings:
			rr = 0.02
		pts.append(sring(0, 0, z, rr, rr, seg))
	ob = loft(name, pts)
	ob.scale = r
	ob.location = c
	return ob


def box(name, lo, hi, p=8.0, seg=16):
	cx, cy = (lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2
	rx, ry = (hi[0] - lo[0]) / 2, (hi[1] - lo[1]) / 2
	return loft(name, [sring(cx, cy, lo[2], rx, ry, seg, p), sring(cx, cy, hi[2], rx, ry, seg, p)])


def tube(name, pts, r, seg=8):
	"""A closed tube along a polyline (end caps)."""
	rings = []
	for i, p in enumerate(pts):
		d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
		up = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
		a = d.cross(up).normalized()
		b = d.cross(a).normalized()
		ring = []
		for k in range(seg):
			t = -2 * math.pi * k / seg
			ring.append(p + (a * math.cos(t) + b * math.sin(t)) * r)
		rings.append(ring)
	ob = loft(name, rings)
	fix_out(ob)
	return ob


def fix_out(ob):
	"""Turn a closed part's faces outward by its signed volume (for shapes whose winding isn't known by construction)."""
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	if bm.calc_volume(signed=True) < 0:
		for f in bm.faces:
			f.normal_flip()
	bm.to_mesh(ob.data)
	bm.free()


def subdiv(ob, lvl=1, crease=None):
	m = ob.modifiers.new("s", "SUBSURF")
	m.levels = lvl
	m.render_levels = lvl
	bpy.context.view_layer.objects.active = ob
	for o in bpy.context.selected_objects:
		o.select_set(False)
	ob.select_set(True)
	bpy.ops.object.modifier_apply(modifier="s")


def solidify(ob, t):
	m = ob.modifiers.new("t", "SOLIDIFY")
	m.thickness = t
	m.offset = -1
	m.use_even_offset = True
	bpy.context.view_layer.objects.active = ob
	bpy.ops.object.modifier_apply(modifier="t")


def place(ob, loc=(0, 0, 0), rot=(0, 0, 0), scale=None):
	ob.location = loc
	ob.rotation_euler = [math.radians(a) for a in rot]
	if scale:
		ob.scale = scale
	bpy.context.view_layer.objects.active = ob
	for o in bpy.context.selected_objects:
		o.select_set(False)
	ob.select_set(True)
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	return ob


PARTS = []  # (object, value, glow, weights: bone or callable(z) -> {bone: w})


def part(ob, value, bone="chest", glow=0.0, lvl=1, hard=False):
	"""Adds a part: smoothed (subdivided lvl times) or, hard, kept crisp with small bevels on its edges."""
	if hard:
		bevel(ob)
	elif lvl:
		subdiv(ob, lvl)
	PARTS.append((ob, value, glow, bone))
	return ob


def blend(lo, hi, a="chest", b="head"):
	return lambda p: {a: 1 - smooth01(lo, hi, p.z), b: smooth01(lo, hi, p.z)}


# ---------------------------------------------------------------- the two busts

# A man's chest and shoulders, cut well below the chest (the cut dissolves into light in the game): the chest, the
# deltoids at the shoulder line, the trapezius sloping up to the neck. (z, half width, half depth, squareness, y)
TORSO = [(-0.08, 0.195, 0.112, 2.6, 0.0), (0.02, 0.2, 0.116, 2.6, 0.0), (0.09, 0.212, 0.12, 2.7, 0.0),
	(0.14, 0.222, 0.116, 2.8, 0.005), (0.17, 0.222, 0.106, 2.8, 0.01), (0.19, 0.19, 0.098, 2.6, 0.012),
	(0.205, 0.15, 0.09, 2.4, 0.014), (0.22, 0.112, 0.08, 2.2, 0.015), (0.235, 0.08, 0.068, 2.0, 0.015),
	(0.25, 0.058, 0.058, 2.0, 0.015)]


def body(widen=1.0, value=0.36):
	part(loft("torso", [sring(0, cy, z, rx * widen, ry, 28, p) for z, rx, ry, p, cy in TORSO]), value)
	for sx in (-1, 1):  # the upper arms hanging from the shoulders
		part(loft("arm", [sring(sx * 0.2 * widen, 0.008, z, r, r * 1.05, 14) for z, r in
			((-0.09, 0.05), (0.05, 0.056), (0.13, 0.06), (0.175, 0.05))]), value)
	part(loft("neck", [sring(0, 0.012, z, r, r * 1.02, 14) for z, r in ((0.22, 0.058), (0.28, 0.048), (0.34, 0.046))]), 0.3, "neck")
	part(ellipsoid("skull", (0, 0.0, 0.405), (0.08, 0.097, 0.117), 20, 14), 0.45, "head")


def pirate():
	"""A raider: a close cloth hood with folds, peaked back; a heavy respirator with a beak-like snout and a jaw
	guard that works when he talks; a slit visor; hoses to the chest; a torn mantle in folds over the shoulders; one
	shoulder in scavenged plates stacked like scales, with a high guard up beside the head (asymmetric)."""
	body(1.0, 0.34)
	# the mantle: cloth over the shoulders in folds, torn at the hem
	mantle = []
	for i, (z, rx, ry, p, cy) in enumerate(TORSO[1:]):
		jag = 0.03 if i == 0 else 0.0
		amp = 0.05 * (1.0 - i / 8.0)
		mantle.append(sring(0, cy + 0.003, z - (0.03 if i == 0 else 0.0), rx + 0.03 - i * 0.002, ry + 0.022, 40, p,
			jag=jag, folds=7, fold_amp=amp, phase=0.8))
	ob = loft("mantle", mantle, cap0=False, cap1=False)
	solidify(ob, 0.01)
	part(ob, 0.5, blend(0.2, 0.3))
	# the hood: close round the head, folds falling from the crown, the opening narrowing to the throat
	hood = []
	spec = ((0.245, 0.1, 0.1, 0.02, 30), (0.3, 0.112, 0.122, 0.02, 50), (0.36, 0.117, 0.13, 0.02, 57),
		(0.42, 0.116, 0.13, 0.024, 60), (0.47, 0.11, 0.126, 0.03, 62), (0.51, 0.098, 0.116, 0.038, 64),
		(0.54, 0.078, 0.1, 0.05, 66), (0.56, 0.05, 0.074, 0.066, 68), (0.57, 0.018, 0.04, 0.085, 70))
	for i, (z, rx, ry, cy, half) in enumerate(spec):
		hood.append(sring(0, cy, z, rx, ry, 33, 2.0, a0=-90 + half, a1=270 - half, folds=6,
			fold_amp=0.035 * (1.0 - i / len(spec)), phase=0.3 + i * 0.25))
	ob = loft("hood", hood, closed=False)
	solidify(ob, 0.012)
	part(ob, 0.56, blend(0.26, 0.34))
	# the respirator: a long snout over nose and mouth, pointing down and forward, a ridge on top
	part(loft("snout", [sring(0, cy, z, rx, ry, 20, 2.8) for z, rx, ry, cy in
		((0.318, 0.042, 0.034, -0.1), (0.335, 0.06, 0.055, -0.092), (0.36, 0.07, 0.065, -0.085),
		(0.385, 0.066, 0.058, -0.075), (0.4, 0.05, 0.044, -0.066))]), 0.74, "head", hard=True)
	part(box("ridge", (-0.008, -0.148, 0.335), (0.008, -0.09, 0.402), 6, 12), 0.85, "head", hard=True)
	part(loft("jawguard", [sring(0, cy, z, rx, ry, 20, 2.6) for z, rx, ry, cy in
		((0.272, 0.032, 0.03, -0.068), (0.288, 0.052, 0.045, -0.078), (0.31, 0.06, 0.052, -0.082),
		(0.326, 0.056, 0.05, -0.08))]), 0.62, "jaw", hard=True)
	for i, z in enumerate((0.289, 0.299, 0.309, 0.319)):
		part(box("slot%d" % i, (-0.032, -0.137, z - 0.0022), (0.032, -0.126, z + 0.0022), 6, 10), 0.06, "jaw", lvl=0)
	for sx in (-1, 1):
		c = loft("can", [sring(0, 0, z, r, r, 16) for z, r in ((-0.055, 0.014), (-0.048, 0.022), (0.03, 0.022), (0.036, 0.017))])
		fix_out(c)
		place(c, (sx * 0.075, -0.108, 0.33), (40, 0, -sx * 38))
		part(c, 0.66, "head", hard=True)
		for k, dz in enumerate((-0.015, 0.0, 0.015)):
			rim = loft("canrim", [sring(0, 0, z, 0.028, 0.028, 16) for z in (dz - 0.003, dz + 0.003)])
			place(rim, (sx * 0.075, -0.108, 0.33), (40, 0, -sx * 38))
			part(rim, 0.22, "head", lvl=0)
		part(tube("hose", [Vector((sx * 0.092, -0.118, 0.3)), Vector((sx * 0.105, -0.135, 0.255)),
			Vector((sx * 0.118, -0.135, 0.2)), Vector((sx * 0.122, -0.128, 0.15)), Vector((sx * 0.118, -0.122, 0.12))], 0.011, 10),
			0.3, blend(0.2, 0.29), lvl=1)
	band = loft("band", [sring(0, -0.004, z, 0.09, 0.106, 24, 2.0, a0=-162, a1=-18) for z in (0.408, 0.446)], closed=False)
	solidify(band, 0.012)
	part(band, 0.12, "head", lvl=0)
	slit = loft("slit", [sring(0, -0.004, z, 0.0925, 0.1085, 24, 2.0, a0=-150, a1=-30) for z in (0.421, 0.431)], closed=False)
	solidify(slit, 0.004)
	part(slit, 0.95, "head", glow=1.0, lvl=0)
	# the armoured shoulder (the figure's right, x < 0): three lames, shells over the shoulder's cap stepping down the
	# arm, each the top half of a flattened ellipsoid tilted out with it
	for i in range(3):
		rings = []
		for k in range(7):
			v = math.radians(90.0 * k / 6.0)
			rr = max(0.04, math.cos(v))
			rings.append(sring(0, 0, math.sin(v) * 0.05, 0.1 * rr, 0.125 * rr, 24, 2.4))
		sh = loft("lame%d" % i, rings, cap0=False)
		solidify(sh, 0.01)
		place(sh, (-0.2 - i * 0.022, 0.006, 0.168 - i * 0.05), (0, -24 - i * 16, 0), (1.0 - i * 0.1, 1.0 - i * 0.08, 1.0))
		part(sh, 0.84 - i * 0.06, "chest", hard=True)
	# a gorget round the throat under the hood, and a harness: a strap over the armoured shoulder to a buckle plate
	part(loft("gorget", [sring(0, 0.012, z, rx, ry, 28, 2.2) for z, rx, ry in
		((0.225, 0.1, 0.09), (0.245, 0.098, 0.088), (0.262, 0.075, 0.07), (0.268, 0.062, 0.06))]), 0.7, "chest", hard=True)
	part(tube("strap", [Vector((0.2, -0.105, 0.02)), Vector((0.08, -0.13, 0.08)), Vector((-0.06, -0.128, 0.15)),
		Vector((-0.15, -0.1, 0.2)), Vector((-0.17, -0.02, 0.23))], 0.013, 8), 0.26, "chest", lvl=0)
	part(tube("strap2", [Vector((-0.2, -0.1, 0.02)), Vector((-0.12, -0.124, 0.05)), Vector((-0.01, -0.13, 0.09))], 0.011, 8),
		0.26, "chest", lvl=0)
	part(box("buckle", (-0.03, -0.145, 0.07), (0.03, -0.118, 0.12), 8, 16), 0.8, "chest", hard=True)


def karst():
	"""A Karst foundry trader (an older, heavy-set man): a tall square collar rising higher at the back, framing a
	face plate with square goggle lenses and a grille jaw that drops when he talks; a tall flat-topped square helm
	flaring upward like an anvil's face; slab plates on the shoulders; two stacks rising behind. Square throughout,
	after Karst's black slab hulls and stacks."""
	body(1.12, 0.4)
	# higher at the back and sides, cut low in front: a tapering block that frames the face, not a bucket
	back_high = lambda x, y: 0.1 * max(0.0, y) / 0.14 - 0.04 * max(0.0, -y) / 0.14 + 0.03 * abs(x) / 0.16
	rings = [sring(0, 0.015, z, rx, ry, 40, 7.0, zf=(back_high if top else None)) for z, rx, ry, top in
		((0.19, 0.19, 0.15, False), (0.25, 0.174, 0.143, False), (0.3, 0.162, 0.138, False), (0.33, 0.158, 0.136, True))]
	rings.append(sring(0, 0.015, 0.338, 0.147, 0.125, 40, 7.0, zf=back_high))
	rings += [sring(0, 0.015, z, rx, ry, 40, 7.0, zf=(back_high if top else None)) for z, rx, ry, top in
		((0.33, 0.136, 0.114, True), (0.28, 0.126, 0.11, False), (0.2, 0.118, 0.104, False))]
	part(loft("collar", rings, loop=True), 0.78, "chest", hard=True)
	for z, rx, ry in ((0.2, 0.194, 0.153), (0.235, 0.184, 0.148)):
		part(loft("collarband", [sring(0, 0.015, zz, rx, ry, 40, 7.0) for zz in (z, z + 0.014)]), 0.52, "chest", hard=True)
	for sx in (-1, 1):
		for k in range(2):
			sl = box("slab", (-0.07, -0.09, -0.016), (0.07, 0.09, 0.016), 10, 20)
			place(sl, (sx * (0.215 + k * 0.03), 0.008, 0.19 - k * 0.045), (0, sx * (18 + k * 16), 0))
			part(sl, 0.7 - k * 0.08, "chest", hard=True)
		part(loft("stack", [sring(sx * 0.14, 0.1, z, 0.026, 0.026, 16) for z in (0.13, 0.52)]), 0.58, "chest", hard=True)
		part(loft("stackrim", [sring(sx * 0.14, 0.1, z, 0.032, 0.032, 16) for z in (0.49, 0.53)]), 0.16, "chest", hard=True)
		part(loft("stackband", [sring(sx * 0.14, 0.1, z, 0.03, 0.03, 16) for z in (0.42, 0.432)]), 0.3, "chest", lvl=0)
	part(loft("plate", [sring(0, cy, z, rx, ry, 24, 5.0) for z, rx, ry, cy in
		((0.35, 0.08, 0.05, -0.05), (0.38, 0.085, 0.056, -0.054), (0.425, 0.085, 0.056, -0.054), (0.445, 0.075, 0.05, -0.05))]),
		0.7, "head", hard=True)
	# a heavy brow, and down the middle of the plate one tall narrow sight slot, dimly lit (no eyes: a furnace's
	# spy-hole, not a face)
	part(box("brow", (-0.088, -0.13, 0.42), (0.088, -0.07, 0.448), 8, 20), 0.82, "head", hard=True)
	part(box("slotrim", (-0.014, -0.114, 0.355), (0.014, -0.1, 0.422), 8, 16), 0.08, "head", hard=True)
	part(box("sight", (-0.006, -0.117, 0.362), (0.006, -0.111, 0.416), 8, 16), 0.7, "head", glow=0.7, lvl=0)
	part(loft("grille", [sring(0, cy, z, rx, ry, 24, 5.0) for z, rx, ry, cy in
		((0.27, 0.05, 0.04, -0.06), (0.29, 0.072, 0.052, -0.064), (0.33, 0.08, 0.054, -0.062), (0.35, 0.076, 0.052, -0.058))]),
		0.62, "jaw", hard=True)
	for i, z in enumerate((0.288, 0.3, 0.312, 0.324, 0.336)):
		part(box("bar%d" % i, (-0.058, -0.126, z - 0.0028), (0.058, -0.11, z + 0.0028), 8, 12), 0.12, "jaw", lvl=0)
	# a foundry apron of plate down the chest, riveted, over the coat; a seam either side of it
	part(box("apron", (-0.095, -0.142, -0.08), (0.095, -0.1, 0.185), 8, 20), 0.62, "chest", hard=True)
	for x in (-0.07, 0.07):
		for z in (0.0, 0.07, 0.14):
			part(box("rivet", (x - 0.008, -0.148, z - 0.008), (x + 0.008, -0.138, z + 0.008), 4, 12), 0.85, "chest", lvl=0)
		part(box("seam", (x * 1.75 - 0.005, -0.136, -0.08), (x * 1.75 + 0.005, -0.12, 0.15), 6, 10), 0.15, "chest", lvl=0)
	# the cap: a low square plate on the skull under an anvil's face, a slab wider than the head
	part(loft("helm", [sring(0, cy, z, rx, ry, 32, 7.0) for z, rx, ry, cy in
		((0.45, 0.092, 0.106, 0.002), (0.49, 0.096, 0.11, 0.0), (0.505, 0.085, 0.1, 0.0))]), 0.7, "head", hard=True)
	part(loft("anvil", [sring(0, cy, z, rx, ry, 32, 8.0) for z, rx, ry, cy in
		((0.5, 0.09, 0.1, 0.0), (0.512, 0.122, 0.112, -0.004), (0.536, 0.124, 0.114, -0.004))]), 0.8, "head", hard=True)
	part(box("visorbar", (-0.098, -0.128, 0.452), (0.098, -0.09, 0.47), 8, 20), 0.66, "head", hard=True)


BUSTS = {"pirate": pirate, "karst": karst}

# ---------------------------------------------------------------- rig and keys

BONES = [("chest", None, (0, 0, 0.02), (0, 0, 0.2)), ("neck", "chest", (0, 0.01, 0.2), (0, 0.01, 0.31)),
	("head", "neck", (0, 0.01, 0.31), (0, 0.01, 0.5)), ("jaw", "head", (0, -0.02, 0.34), (0, -0.09, 0.3))]


def rig():
	arm = bpy.data.armatures.new("rig")
	ob = bpy.data.objects.new("rig", arm)
	bpy.context.scene.collection.objects.link(ob)
	bpy.context.view_layer.objects.active = ob
	bpy.ops.object.mode_set(mode="EDIT")
	for name, parent, h, t in BONES:
		b = arm.edit_bones.new(name)
		b.head = h
		b.tail = t
		if parent:
			b.parent = arm.edit_bones[parent]
	bpy.ops.object.mode_set(mode="OBJECT")
	for pb in ob.pose.bones:
		pb.rotation_mode = "XYZ"
	return ob


def key(arm, act, f, bone, rot=(0, 0, 0), loc=(0, 0, 0)):
	pb = arm.pose.bones[bone]
	pb.rotation_euler = [math.radians(a) for a in rot]
	pb.location = loc
	pb.keyframe_insert("rotation_euler", frame=f)
	pb.keyframe_insert("location", frame=f)


def actions(arm, who):
	"""idle, talk and react, keyed. Bone axes: x nods (+ chin down), y turns (the bone's own axis), z tilts."""
	arm.animation_data_create()
	made = []

	def new(name, length):
		a = bpy.data.actions.new(name)
		arm.animation_data.action = a
		made.append((a, length))
		return a

	# idle: 4 s, a breath (chest lifts and opens), a slow look aside and back
	new("idle", 120)
	for f, br, turn, tilt in ((0, 0, 0, 0), (30, 1, 4, 1), (60, 0, 5, 0), (90, 1, -2, -1.5), (120, 0, 0, 0)):
		key(arm, None, f, "chest", (-1.2 * br, 0, 0), (0, 0.004 * br, 0))
		key(arm, None, f, "neck", (0.6 * br, turn * 0.3, 0))
		key(arm, None, f, "head", (1.0 - 0.8 * br, turn * 0.7, tilt))
		key(arm, None, f, "jaw", (0.3 * br, 0, 0))
	# talk: 2 s, the jaw working at speech pace, small nods on the stresses, shoulders lifting with breath
	new("talk", 60)
	open_ = [0, 9, 2, 7, 1, 10, 3, 8, 0, 6, 2, 9, 0]  # degrees open, every 5 frames
	for i, o in enumerate(open_):
		f = i * 5
		key(arm, None, f, "jaw", (o if who == "karst" else o * 0.7, 0, 0), (0, 0, 0))
	for f, nod, turn, sh in ((0, 0, 0, 0), (12, 4, 3, 1), (24, -1, 5, 0), (36, 3, -2, 1), (48, -2, -4, 0), (60, 0, 0, 0)):
		key(arm, None, f, "head", (nod, turn, -turn * 0.3))
		key(arm, None, f, "neck", (nod * 0.3, turn * 0.3, 0))
		key(arm, None, f, "chest", (-1.5 * sh, turn * 0.2, 0), (0, 0.005 * sh, 0))
	# react: 1.2 s. The pirate turns away with a shrug of the armoured shoulder; the trader gives one firm nod.
	new("react", 36)
	if who == "pirate":
		for f, turn, nod, ch in ((0, 0, 0, 0), (8, -24, -6, -8), (22, -20, -4, -6), (36, 0, 0, 0)):
			key(arm, None, f, "head", (nod, turn, turn * 0.15))
			key(arm, None, f, "neck", (0, turn * 0.35, 0))
			key(arm, None, f, "chest", (0, ch, ch * 0.3), (0, 0, 0))
			key(arm, None, f, "jaw", (0, 0, 0))
	else:
		for f, nod in ((0, 0), (7, 14), (13, 13), (24, -3), (36, 0)):
			key(arm, None, f, "head", (nod, 0, 0))
			key(arm, None, f, "neck", (nod * 0.4, 0, 0))
			key(arm, None, f, "chest", (-nod * 0.1, 0, 0))
			key(arm, None, f, "jaw", (0, 0, 0))
	for a, length in made:
		for fc in a.fcurves:
			for kp in fc.keyframe_points:
				kp.interpolation = "BEZIER"
		a.use_fake_user = True
	# every action on its own NLA track, so the exporter writes all three
	arm.animation_data.action = None
	for a, length in made:
		tr = arm.animation_data.nla_tracks.new()
		tr.name = a.name
		tr.strips.new(a.name, 0, a)
		tr.mute = True


# ---------------------------------------------------------------- checks, colour, weights

def inside_out(ob):
	"""Faces whose normal points into their own closed part: a ray from the face's middle along its normal leaves the
	part's skin an odd number of times."""
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	bmesh.ops.triangulate(bm, faces=bm.faces)
	tree = BVHTree.FromBMesh(bm)
	bad = 0
	for f in bm.faces:
		o = f.calc_center_median() + f.normal * 1e-5
		n = 0
		p = o
		for _ in range(50):
			hit = tree.ray_cast(p, f.normal)
			if hit[0] is None:
				break
			n += 1
			p = hit[0] + f.normal * 1e-5
		if n % 2 == 1:
			bad += 1
	total = len(bm.faces)
	bm.free()
	return bad, total


def join(name):
	"""Joins the parts into one mesh: the vertex colour from each part's value and glow, the bone weights."""
	col_name = "Col"
	for ob, value, glow, bone in PARTS:
		me = ob.data
		ca = me.color_attributes.new(col_name, "FLOAT_COLOR", "CORNER")
		for d in ca.data:
			d.color = (value, value, value, glow)
		for b, _, _, _ in BONES:
			ob.vertex_groups.new(name=b)
		for v in me.vertices:
			w = bone(ob.matrix_world @ v.co) if callable(bone) else {bone: 1.0}
			for b, x in w.items():
				if x > 0:
					ob.vertex_groups[b].add([v.index], x, "REPLACE")
	bad_all = 0
	for ob, *_ in PARTS:
		bad, total = inside_out(ob)
		bad_all += bad
		if bad:
			print("INSIDE-OUT %s %d of %d" % (ob.name, bad, total))
	for o in bpy.context.selected_objects:
		o.select_set(False)
	for ob, *_ in PARTS:
		ob.select_set(True)
	bpy.context.view_layer.objects.active = PARTS[0][0]
	bpy.ops.object.join()
	body = bpy.context.view_layer.objects.active
	body.name = name + "_bust"
	body.data.name = name + "_bust"
	tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
	if tris > BUDGET:
		m = body.modifiers.new("d", "DECIMATE")
		m.ratio = BUDGET / tris
		bpy.ops.object.modifier_apply(modifier="d")
	bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
	print("INSIDE-OUT faces in all parts: %d" % bad_all)
	return body


def bake_ao(body):
	"""Ambient occlusion baked into the vertex colours (multiplied into the value; glow kept in alpha)."""
	sc = bpy.context.scene
	sc.render.engine = "CYCLES"
	sc.cycles.samples = 48
	sc.cycles.device = "CPU"
	me = body.data
	ao = me.color_attributes.new("AO", "FLOAT_COLOR", "CORNER")
	me.color_attributes.active_color = ao
	mat = bpy.data.materials.new("bake")
	mat.use_nodes = True
	me.materials.append(mat)
	for o in bpy.context.selected_objects:
		o.select_set(False)
	body.select_set(True)
	bpy.context.view_layer.objects.active = body
	world = bpy.data.worlds.new("w")
	sc.world = world
	bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
	col = me.color_attributes["Col"]
	ao = me.color_attributes["AO"]
	c = np.zeros(len(col.data) * 4, np.float32)
	a = np.zeros(len(ao.data) * 4, np.float32)
	col.data.foreach_get("color", c)
	ao.data.foreach_get("color", a)
	c = c.reshape(-1, 4)
	a = a.reshape(-1, 4)
	occ = a[:, 0]
	c[:, :3] *= (0.35 + 0.65 * occ)[:, None]
	col.data.foreach_set("color", c.ravel())
	me.color_attributes.remove(me.color_attributes["AO"])
	me.color_attributes.active_color = me.color_attributes["Col"]
	me.color_attributes.render_color_index = 0
	me.materials.clear()
	print("AO mean %.2f min %.2f" % (float(occ.mean()), float(occ.min())))


def look(name, body, arm, out):
	"""Front, three-quarter, side, back and above, in workbench with the vertex colours, into one strip."""
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_WORKBENCH"
	sc.display.shading.light = "STUDIO"
	sc.display.shading.color_type = "VERTEX"
	sc.display.shading.show_cavity = True
	sc.render.resolution_x = 420
	sc.render.resolution_y = 460
	sc.render.film_transparent = False
	world = sc.world or bpy.data.worlds.new("w")
	sc.world = world
	cam_d = bpy.data.cameras.new("c")
	cam_d.type = "ORTHO"
	cam_d.ortho_scale = 0.72
	cam = bpy.data.objects.new("c", cam_d)
	sc.collection.objects.link(cam)
	sc.camera = cam
	mid = Vector((0, 0, 0.3))
	shots = []
	for tag, yaw, pitch in (("front", 0, 0), ("three", 35, 8), ("side", 90, 0), ("back", 180, 0), ("left", -90, 0), ("above", 0, 60)):
		d = Vector((math.sin(math.radians(yaw)) * math.cos(math.radians(pitch)), -math.cos(math.radians(yaw)) * math.cos(math.radians(pitch)),
			math.sin(math.radians(pitch))))
		cam.location = mid + d * 2.0
		cam.rotation_euler = (d * -1).to_track_quat("-Z", "Y").to_euler()
		p = os.path.join(out, "%s_%s.png" % (name, tag))
		sc.render.filepath = p
		bpy.ops.render.render(write_still=True)
		shots.append(p)
	imgs = [bpy.data.images.load(p) for p in shots]
	w, h = imgs[0].size
	strip = np.zeros((h, w * len(imgs), 4), np.float32)
	for i, im in enumerate(imgs):
		px = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
		strip[:, i * w:(i + 1) * w] = px
	out_img = bpy.data.images.new(name + "_look", w * len(imgs), h)
	out_img.pixels = strip.ravel()
	out_img.filepath_raw = os.path.join(out, "%s_look.png" % name)
	out_img.file_format = "PNG"
	out_img.save()


def build(name):
	clear()
	PARTS.clear()
	bpy.context.scene.render.fps = FPS
	BUSTS[name]()
	body = join(name)
	tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
	print("BUST %s triangles %d" % (name, tris))
	bake_ao(body)
	arm = rig()
	body.parent = arm
	m = body.modifiers.new("arm", "ARMATURE")
	m.object = arm
	actions(arm, name)
	os.makedirs(OUT, exist_ok=True)
	os.makedirs(ART, exist_ok=True)
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, name + ".blend"))
	for o in bpy.context.selected_objects:
		o.select_set(False)
	body.select_set(True)
	arm.select_set(True)
	bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True,
		export_animations=True, export_animation_mode="ACTIONS", export_skins=True, export_vertex_color="ACTIVE",
		export_all_vertex_colors=False, export_materials="NONE", export_apply=False)
	print("WROTE", name)
	if LOOK:
		os.makedirs(LOOK, exist_ok=True)
		look(name, body, arm, LOOK)


for n in BUSTS:
	if ONLY is None or n in ONLY:
		build(n)
print("BUSTS DONE")
