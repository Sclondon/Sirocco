# Speaker busts v2: modelled properly, after the concept sheets (the coordinator, 2026-12-23, on the user's "Perhaps
# just model them yourself?": "Quality first, on ONE: the Ossuren trader"). First: the Ossuren trader, from the third
# figure of art/concept/characters/sheet_B_karst_ossuren.jpg (a hooded old woman with a long bone mask, a gold bead
# necklace, an arch of four bound bone ribs with a gold star behind her, torn cloth hanging from its ends, one hand
# offering palm up, bandaged forearms, a sash).
#
#   blender -b --factory-startup -P tools/build_bust_v2.py -- [--look DIR] [--fast] [--res 1024]
#
# Two builds of the same shapes: LIGHT (what the game draws: ~14k triangles, decimated) and DENSE (cloth subdivided and
# wrinkled, the mask and hands voxel-remeshed and pitted, bandages wound, ~0.5M triangles). The dense model is baked
# onto the light one's UVs: colour (full colour, painted per part), normal (tangent space, OpenGL), occlusion.
# -> assets/models/busts/<name>.glb (skinned, idle/talk/react, UVs + tangents, no materials) and <name>_col.png,
# _nrm.png, _ao.png (512); art/busts/v2/<name>.blend, the 1024 bakes, the dense model's .blend.
# Rig: chest, neck, head, jaw (as v1) plus the offering hand and two three-bone chains for the hanging cloth, keyed
# with a little follow-through (lag) in each action. Front is -Y, up +Z, metres, the cut at z 0. Original shapes;
# shapes, colours and numbers are Claude's picks after the sheet.

import bpy, bmesh, math, os, sys, random
import numpy as np
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "busts")
ART = os.path.join(ROOT, "art", "busts", "v2")
FPS = 30
BUDGET = 15000
GAME_RES = 512

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
LOOK = None
FAST = False
RES = 1024
NAME = "ossuren"
for i, a in enumerate(args):
	if a == "--look":
		LOOK = args[i + 1]
	if a == "--fast":
		FAST = True
	if a == "--res":
		RES = int(args[i + 1])


def clear():
	bpy.ops.wm.read_factory_settings(use_empty=True)


def sm(a, b, x):
	t = min(1.0, max(0.0, (x - a) / (b - a)))
	return t * t * (3 - 2 * t)


def lerp(a, b, t):
	return a + (b - a) * t


def table(tab, v):
	"""Piecewise smooth lookup in [(x, y), ...] (x rising)."""
	if v <= tab[0][0]:
		return tab[0][1]
	for (x0, y0), (x1, y1) in zip(tab, tab[1:]):
		if v <= x1:
			t = (v - x0) / (x1 - x0)
			t = t * t * (3 - 2 * t)
			return y0 + (y1 - y0) * t
	return tab[-1][1]


def lin(c):
	return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


# ---------------------------------------------------------------- mesh helpers

def sring(cx, cy, z, rx, ry, n, p=2.0, a0=None, a1=None, jag=0.0, folds=0, fold_amp=0.0, phase=0.0, zf=None):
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


def link(name, bm):
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	return ob


def loft(name, rings, cap0=True, cap1=True, closed=True, loop=False):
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
	return link(name, bm)


def frames(pts):
	"""Parallel-transported frames (d, a, b) along a polyline."""
	out = []
	a = None
	for i, p in enumerate(pts):
		d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
		if a is None:
			up = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
			a = d.cross(up).normalized()
		else:
			a = (a - d * a.dot(d)).normalized()
		out.append((d, a, d.cross(a).normalized()))
	return out


def tube(name, pts, r, seg=8, rf=None):
	"""A closed tube along pts. r: a radius or one per point. rf(i, s, phi) -> radius, if given, replaces r."""
	rings = []
	fr = frames(pts)
	L = len(pts) - 1
	for i, p in enumerate(pts):
		d, a, b = fr[i]
		ring = []
		for k in range(seg):
			t = -2 * math.pi * k / seg
			rr = rf(i, i / L, t) if rf else (r[i] if isinstance(r, (list, tuple)) else r)
			ring.append(p + (a * math.cos(t) + b * math.sin(t)) * rr)
		rings.append(ring)
	ob = loft(name, rings)
	fix_out(ob)
	return ob


def ellipsoid(name, c, r, seg=16, rings=10):
	pts = []
	for k in range(rings + 1):
		v = -math.pi / 2 + math.pi * k / rings
		rr = math.cos(v)
		if k == 0 or k == rings:
			rr = 0.02
		pts.append(sring(0, 0, math.sin(v), rr, rr, seg))
	ob = loft(name, pts)
	ob.scale = r
	ob.location = c
	apply_tf(ob)
	return ob


def torus(name, c, R, r, axis, n=24, seg=6):
	"""A ring of radius R round axis (through c), tube r."""
	ax = Vector(axis).normalized()
	u = ax.orthogonal().normalized()
	v = ax.cross(u)
	rings = []
	for i in range(n):
		t = 2 * math.pi * i / n
		rad = u * math.cos(t) + v * math.sin(t)
		ring = []
		for k in range(seg):
			q = 2 * math.pi * k / seg
			ring.append(Vector(c) + rad * (R + r * math.cos(q)) + ax * (r * math.sin(q)))
		rings.append(ring)
	ob = loft(name, rings, loop=True)
	fix_out(ob)
	return ob


def select_only(ob):
	for o in bpy.context.selected_objects:
		o.select_set(False)
	ob.select_set(True)
	bpy.context.view_layer.objects.active = ob


def apply_tf(ob):
	select_only(ob)
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	return ob


def fix_out(ob):
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	if bm.calc_volume(signed=True) < 0:
		for f in bm.faces:
			f.normal_flip()
	bm.to_mesh(ob.data)
	bm.free()


def modify(ob, kind, **kw):
	m = ob.modifiers.new("m", kind)
	for k, v in kw.items():
		setattr(m, k, v)
	select_only(ob)
	bpy.ops.object.modifier_apply(modifier=m.name)
	return ob


def subdiv(ob, lvl):
	if lvl:
		modify(ob, "SUBSURF", levels=lvl, render_levels=lvl)
	return ob


def solidify(ob, t, offset=-1.0):
	modify(ob, "SOLIDIFY", thickness=t, offset=offset, use_even_offset=True)
	fix_out(ob)
	return ob


def boolean(ob, cutter, op="DIFFERENCE", solver="EXACT"):
	m = ob.modifiers.new("b", "BOOLEAN")
	m.operation = op
	m.object = cutter
	m.solver = solver
	select_only(ob)
	bpy.ops.object.modifier_apply(modifier="b")
	bpy.data.objects.remove(cutter, do_unlink=True)
	return ob


def remesh(ob, voxel, smooth=2):
	modify(ob, "REMESH", mode="VOXEL", voxel_size=voxel)
	if smooth:
		modify(ob, "SMOOTH", factor=0.5, iterations=smooth)
	return ob


def join_objs(obs, name):
	for o in bpy.context.selected_objects:
		o.select_set(False)
	for o in obs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = obs[0]
	bpy.ops.object.join()
	ob = bpy.context.view_layer.objects.active
	ob.name = name
	ob.data.name = name
	return ob


# ---------------------------------------------------------------- surface detail (dense build only)

def d_cloth(p):
	a = noise.noise(p * 38.0) * 0.0011 + noise.noise(p * 95.0) * 0.00035
	q = Vector((p.x * 22, p.y * 22, p.z * 6)) + Vector((noise.noise(p * 9.0) * 1.5, 0, 0))
	r = 1 - abs(noise.noise(q))
	return a + r ** 5 * 0.0042 - 0.0011


def d_bone(p):
	pit = -max(0.0, noise.noise(p * 150.0) - 0.5) * 0.0025
	return pit + noise.noise(p * 230.0) * 0.00022 + noise.noise(Vector((p.x * 30, p.y * 30, p.z * 140))) * 0.00035


def d_skin(p):
	q = Vector((p.x * 60, p.y * 60, p.z * 260))
	return noise.noise(p * 160.0) * 0.00012 - (1 - abs(noise.noise(q))) ** 8 * 0.00025


def d_metal(p):
	return noise.noise(p * 140.0) * 0.00025


def d_cord(p):
	return noise.noise(p * 300.0) * 0.0002


DETAIL = {"cloth": d_cloth, "bone": d_bone, "skin": d_skin, "metal": d_metal, "cord": d_cord, "none": None}


DISP = {}  # part name -> each vertex's detail displacement (creases and pits are painted darker, raised folds lighter)


def detail(ob, kind, amp):
	f = DETAIL.get(kind)
	if f is None or amp == 0:
		return
	me = ob.data
	me.update()
	n = len(me.vertices)
	co = np.zeros(n * 3, np.float32)
	nr = np.zeros(n * 3, np.float32)
	me.vertices.foreach_get("co", co)
	me.vertices.foreach_get("normal", nr)
	co = co.reshape(-1, 3)
	nr = nr.reshape(-1, 3)
	d = np.array([f(Vector(c)) for c in co], np.float32) * amp
	DISP[ob.name] = d
	co += nr * d[:, None]
	me.vertices.foreach_set("co", co.ravel())
	me.update()


# ---------------------------------------------------------------- paint

def tint(base, var=0.06, scale=25.0, low=None, high=None):
	"""A colour function: base (sRGB) varied by noise; low=(z0, z1, k): darker (x k) below z0 fading out by z1."""
	def f(p):
		k = 1 + var * noise.noise(p * scale) + 0.5 * var * noise.noise(p * scale * 3.1)
		if low:
			k *= lerp(low[2], 1.0, sm(low[0], low[1], p.z))
		return tuple(min(1.0, x * k) for x in base)
	return f


ROBE = (0.62, 0.53, 0.40)
COWL = (0.71, 0.63, 0.49)
HOOD = (0.68, 0.6, 0.46)
LINEN = (0.76, 0.7, 0.58)
BONEC = (0.85, 0.8, 0.69)
RIBC = (0.84, 0.78, 0.65)
CORD = (0.42, 0.32, 0.22)
GOLD = (0.83, 0.63, 0.25)
SKIN = (0.74, 0.5, 0.42)
DARK = (0.16, 0.13, 0.11)
SASH = (0.6, 0.51, 0.39)
LEATHER = (0.4, 0.27, 0.17)
VANE = (0.76, 0.69, 0.55)


# ---------------------------------------------------------------- parts

HI = False
PARTS = []   # dicts: ob, col, bone, kind
CACHE = {}   # things worked out once and shared by both builds (bead places, the simulated cloth)


def add(ob, col, bone="chest", kind="cloth", lo=1, hi=3, rem=None, amp=1.0):
	"""A part: LIGHT build subdivided lo times; DENSE subdivided hi times (or voxel-remeshed at rem) and detailed by
	kind. col: an sRGB colour or a function of the place. bone: a bone name or a function of the place -> weights."""
	if HI:
		if rem:
			remesh(ob, rem)
		else:
			subdiv(ob, hi)
		detail(ob, kind, amp)
	else:
		subdiv(ob, lo)
	PARTS.append({"ob": ob, "col": col, "bone": bone, "kind": kind})
	return ob


def blend(lo, hi, a="chest", b="head"):
	return lambda p: {a: 1 - sm(lo, hi, p.z), b: sm(lo, hi, p.z)}


# The robe: (z, half width, half depth, squareness, centre y)
ROBE_ROWS = [(-0.17, 0.152, 0.106, 2.3, 0.0), (-0.1, 0.146, 0.103, 2.3, 0.0), (-0.045, 0.137, 0.099, 2.4, 0.0),
	(0.0, 0.128, 0.094, 2.4, 0.0), (0.045, 0.138, 0.099, 2.5, 0.0), (0.09, 0.149, 0.103, 2.6, 0.0),
	(0.135, 0.158, 0.104, 2.7, 0.004), (0.17, 0.162, 0.1, 2.7, 0.008), (0.195, 0.15, 0.095, 2.6, 0.012),
	(0.215, 0.126, 0.088, 2.4, 0.014), (0.235, 0.097, 0.078, 2.2, 0.015), (0.255, 0.072, 0.07, 2.0, 0.015)]


def robe():
	rows = []
	for z, rx, ry, p, cy in ROBE_ROWS:
		below = sm(0.0, -0.1, z)       # folds hang from the sash
		above = sm(0.0, 0.06, z) * (1 - sm(0.12, 0.2, z))  # bloused over it
		amp = 0.05 * below + 0.028 * above + 0.004
		folds = 11 if z < 0 else 9
		rows.append(sring(0, cy, z, rx, ry, 44, p, folds=folds, fold_amp=amp, phase=0.6 + z * 9.0))
	ob = loft("robe", rows, cap0=True, cap1=False)
	add(ob, tint(ROBE, low=(-0.17, 0.05, 0.8)), "chest", lo=0, hi=3)
	# the sash: three wound bands, and a leather strap under it
	for k, (zc, tilt, w, grow) in enumerate(((0.02, 4.0, 0.019, 0.0), (0.002, -5.0, 0.02, 0.002), (-0.016, 3.0, 0.019, 0.001),
			(0.008, -1.5, 0.014, 0.005))):
		t = math.tan(math.radians(tilt))
		zf = lambda x, y, t=t: -y * t
		b = loft("sash", [sring(0, 0, zc + dz, 0.134 + 0.06 * abs(zc) + grow, 0.099 + 0.04 * abs(zc) + grow, 64 if HI else 28, 2.4, zf=zf, folds=5, fold_amp=0.008,
			phase=k * 1.3) for dz in (-w / 2, w / 2)], cap0=False, cap1=False)
		solidify(b, 0.003)
		add(b, tint(SASH, 0.08), "chest", lo=0, hi=3)
	zf = lambda x, y: -0.06 * (-y) - 0.0
	st = loft("strap", [sring(0, 0, -0.05 + dz, 0.147, 0.105, 64 if HI else 28, 2.3, zf=lambda x, y: y * 0.12 + x * 0.1) for dz in (-0.005, 0.005)],
		cap0=False, cap1=False)
	solidify(st, 0.004)
	add(st, tint(LEATHER, 0.1), "chest", lo=0, hi=2, kind="metal")


def cowl():
	"""The shawl round the neck and over the shoulders: the front hangs lower in stacked U folds, the hem frayed."""
	n = 56
	rings = []
	T = 22
	prof = [(0.0, 0.18, 0.124, 0.198), (0.12, 0.178, 0.122, 0.205), (0.3, 0.162, 0.115, 0.218), (0.5, 0.138, 0.106, 0.234),
		(0.68, 0.112, 0.097, 0.252), (0.82, 0.093, 0.092, 0.268), (0.92, 0.085, 0.09, 0.284), (1.0, 0.082, 0.09, 0.302)]
	for j in range(T):
		t = j / (T - 1)
		rx = table([(a, b) for a, b, c, d in prof], t)
		ry = table([(a, c) for a, b, c, d in prof], t)
		cy = lerp(0.002, 0.006, t)
		z0 = table([(a, d) for a, b, c, d in prof], t)
		ring = []
		for i in range(n):
			a = 2 * math.pi * i / n
			c, s = math.cos(a), math.sin(a)
			front = max(0.0, -s)
			k = 1 + 0.075 * front ** 2 * math.sin(t * math.pi * 3.3 + 0.5) * (1 - t * 0.5) + 0.03 * (1 - t) * math.sin(a * 7 + 0.6)
			x = math.copysign(abs(c) ** (2.0 / 2.3), c) * rx * k
			y = math.copysign(abs(s) ** (2.0 / 2.3), s) * ry * k + cy
			z = z0 - 0.03 * front ** 1.6 * (1 - t) ** 1.2 - 0.012 * c * c * (1 - t)
			if j == 0:
				z += 0.004 * (1 if i % 2 else -1) * (0.5 + 0.5 * math.sin(i * 2.3))
			ring.append(Vector((x, y, z)))
		rings.append(ring)
	ob = loft("cowl", rings, cap0=False, cap1=False)
	solidify(ob, 0.009)
	add(ob, tint(COWL, low=(0.18, 0.24, 0.88)), blend(0.26, 0.31, "chest", "neck"), lo=0, hi=3)


HOOD_SPEC = [  # z, half width, half depth, centre y, half the opening (degrees)
	(0.262, 0.104, 0.112, 0.0, 22), (0.3, 0.112, 0.126, -0.002, 31), (0.34, 0.117, 0.134, -0.003, 38),
	(0.38, 0.12, 0.138, -0.004, 40), (0.42, 0.12, 0.139, -0.004, 40), (0.46, 0.115, 0.137, -0.002, 36),
	(0.49, 0.104, 0.128, 0.004, 28), (0.508, 0.088, 0.112, 0.01, 18), (0.522, 0.066, 0.09, 0.018, 9),
	(0.533, 0.04, 0.06, 0.03, 4), (0.54, 0.012, 0.024, 0.046, 2)]


def hood():
	seg = 41
	rings = []
	for i, (z, rx, ry, cy, half) in enumerate(HOOD_SPEC):
		amp = 0.035 * (1 - i / len(HOOD_SPEC))
		rings.append(sring(0, cy, z, rx, ry, seg, 2.0, a0=-90 + half, a1=270 - half, folds=5, fold_amp=amp,
			phase=0.3 + i * 0.22))
	ob = loft("hood", rings, closed=False)
	solidify(ob, 0.013)
	add(ob, tint(HOOD), blend(0.27, 0.36), lo=0, hi=3)


def head_col(p):
	"""The wrapped head: linen, in shadow toward the face (dark behind the mask's eyes)."""
	c = tint(LINEN, 0.08, 40.0)(p)
	k = lerp(1.0, 0.22, sm(-0.02, -0.06, p.y) * sm(0.36, 0.4, p.z) * sm(0.5, 0.47, p.z))
	return tuple(x * k for x in c)


def head():
	"""What the hood holds: a dark wrapped head, wraps round the neck under the mask and across the brow."""
	add(ellipsoid("head", (0, 0.016, 0.405), (0.064, 0.08, 0.097), 24 if HI else 14, 14 if HI else 9), head_col, "head", lo=0, hi=1,
		kind="cloth")
	rnd = random.Random(4)
	for k, (z, rx, ry, cy, tx, ty, w) in enumerate(((0.27, 0.072, 0.085, -0.004, 8, 0, 0.03), (0.287, 0.07, 0.084, -0.006, -6, 4, 0.03),
			(0.304, 0.067, 0.082, -0.006, 9, -3, 0.028), (0.32, 0.063, 0.078, -0.002, -5, 2, 0.026),
			(0.5, 0.06, 0.075, 0.018, -7, 0, 0.018), (0.514, 0.056, 0.072, 0.02, 5, 3, 0.016))):
		ax, ay = math.tan(math.radians(tx)), math.tan(math.radians(ty))
		zf = lambda x, y, ax=ax, ay=ay: y * ax + x * ay
		b = loft("wrap", [sring(0, cy, z + dz, rx, ry, 48 if HI else 22, 2.0, zf=zf, folds=4, fold_amp=0.02, phase=k) for dz in (-w / 2, w / 2)],
			cap0=False, cap1=False)
		solidify(b, 0.003, 0.0)
		add(b, tint(LINEN, 0.07), "head" if z > 0.4 else blend(0.27, 0.33, "neck", "head"), lo=0, hi=3)
	add(tube("throat", [Vector((0, 0.0, 0.25)), Vector((0, 0.004, 0.36))], 0.06, 20 if HI else 12), tint(LINEN, 0.07, low=(0.25, 0.34, 0.6)),
		blend(0.27, 0.33, "neck", "head"), lo=0, hi=2)
	# skin between the brow wraps (an ochre mark on the forehead)
	add(ellipsoid("brow_skin", (0, -0.068, 0.505), (0.018, 0.008, 0.006), 12, 6), (0.8, 0.5, 0.3), "head", lo=0, hi=2, kind="skin")


MASK_W = [(0, 0.0095), (0.12, 0.012), (0.25, 0.019), (0.36, 0.034), (0.48, 0.052), (0.56, 0.057), (0.66, 0.055),
	(0.8, 0.054), (0.92, 0.05), (1, 0.04)]
MZ0, MZ1 = 0.31, 0.5


def mask_point(u, v):
	w = table(MASK_W, v)
	au = abs(u)
	x = u * w
	z = lerp(MZ0, MZ1, v) + 0.004 * (1 - au) * sm(0.9, 1.0, v)
	y0 = table([(0, -0.107), (0.2, -0.114), (0.36, -0.111), (0.55, -0.104), (0.75, -0.1), (1, -0.096)], v)
	ridge = table([(0, 0.004), (0.15, 0.01), (0.3, 0.012), (0.5, 0.016), (0.68, 0.012), (0.8, 0.006), (1, 0.004)], v)
	wrap = table([(0, 0.012), (0.3, 0.02), (0.55, 0.04), (0.75, 0.046), (1, 0.04)], v)
	y = y0 - ridge * (1 - au) + wrap * au * au
	y += 0.012 * sm(0.6, 0.46, v) * max(0.0, au - 0.3) / 0.7   # the cheek turns back under a cheekbone line
	y -= 0.004 * math.exp(-((v - 0.79) / 0.05) ** 2) * sm(1.0, 0.8, au)  # a brow ridge over the eyes
	return Vector((x, y, z))


def mask():
	nu, nv = (81, 121) if HI else (17, 27)
	bm = bmesh.new()
	vs = [[bm.verts.new(mask_point(-1 + 2 * i / (nu - 1), j / (nv - 1))) for i in range(nu)] for j in range(nv)]
	for j in range(nv - 1):
		for i in range(nu - 1):
			bm.faces.new((vs[j][i], vs[j + 1][i], vs[j + 1][i + 1], vs[j][i + 1]))
	# the mouth: a narrow upright slot through the snout (faces taken out before the shell is thickened)
	for fc in [fc for fc in bm.faces if abs(fc.calc_center_median().x) < 0.0026 and 0.318 < fc.calc_center_median().z < 0.346]:
		bm.faces.remove(fc)
	bm.normal_update()
	if sum(f.normal.y for f in bm.faces) > 0:
		for f in bm.faces:
			f.normal_flip()
	ob = link("mask", bm)
	solidify(ob, 0.006, -1.0)
	for sx in (-1, 1):  # almond eye holes, slanted down toward the nose
		pts = []
		for k in range(24):
			t = 2 * math.pi * k / 24
			x = 0.0185 * math.cos(t)
			z = 0.0074 * math.sin(t) * (1 - 0.3 * math.cos(t) * sx)
			a = math.radians(20 * sx)
			pts.append((x * math.cos(a) - z * math.sin(a), x * math.sin(a) + z * math.cos(a)))
		cx, cz = sx * 0.026, 0.438
		cut = loft("eyecut", [[Vector((cx + x, y, cz + z)) for x, z in pts] for y in (-0.2, 0.0)])
		fix_out(cut)
		boolean(ob, cut)
	if HI:  # a crack down the left cheek
		pts = []
		for x, z in ((-0.036, 0.409), (-0.041, 0.395), (-0.039, 0.382), (-0.045, 0.37), (-0.043, 0.356)):
			v = (z - MZ0) / (MZ1 - MZ0)
			u = x / table(MASK_W, v)
			pts.append(mask_point(u, v))
		fine = []
		for a, b in zip(pts, pts[1:]):
			for s in range(4):
				fine.append(a.lerp(b, s / 4))
		fine.append(pts[-1])
		boolean(ob, tube("crack", fine, [0.0013] * len(fine), 8))
	add(ob, tint(BONEC, 0.05, 30.0), "head", lo=0, rem=0.0008, kind="bone")


def beads():
	if "beads" not in CACHE:
		tree = CACHE["front"]
		pos = []
		n = 23
		for k in range(n):
			th = math.pi * (0.15 + 0.7 * k / (n - 1))
			x = 0.095 * math.cos(th)
			z = 0.29 - 0.098 * math.sin(th) ** 1.3
			hit = tree.ray_cast(Vector((x, -0.4, z)), Vector((0, 1, 0)))
			y = hit[0].y if hit[0] else -0.12
			pos.append(Vector((x, y - 0.0098, z)))
		CACHE["beads"] = pos
	for p in CACHE["beads"]:
		add(ellipsoid("bead", tuple(p), (0.0092, 0.0092, 0.0092), 16 if HI else 6, 10 if HI else 4), tint(GOLD, 0.05, 80.0),
			"chest", lo=0, hi=1, kind="metal")
	ps = CACHE["beads"]
	add(tube("string", [p + Vector((0, 0.004, 0)) for p in ps], 0.0016, 6 if HI else 4), CORD, "chest", lo=0, hi=0, kind="none")


ARCH_C = Vector((0, 0.168, 0.37))
RIB_R = (0.16, 0.185, 0.21, 0.235)


def arch():
	C = ARCH_C
	step = 3 if HI else 7
	for i, R in enumerate(RIB_R):
		y = C.y + 0.005 * i
		pts = [Vector((math.cos(math.radians(a)) * R, y, C.z + math.sin(math.radians(a)) * R)) for a in range(-3, 184, step)]
		rnd = random.Random(10 + i)
		bumps = [rnd.uniform(-1, 1) for _ in range(len(pts))]

		def rf(k, s, phi, bumps=bumps):
			r = 0.0062 * (1 - 0.6 * sm(0.03, 0.0, s) - 0.6 * sm(0.97, 1.0, s)) + 0.0008 * math.sin(s * 37 + i)
			if HI:
				r += 0.0006 * bumps[k]
			return r
		add(tube("rib", pts, 0, 14 if HI else 7, rf), tint(RIBC, 0.06, 40.0), "chest", lo=0, hi=1, kind="bone")
	for sx in (-1, 1):
		bar = [Vector((sx * (0.125 + 0.175 * t), C.y - 0.006, C.z - 0.004)) for t in [k / 14 for k in range(15)]]
		add(tube("bar", bar, [0.0076 if t < 0.82 else 0.0076 * (1 - (t - 0.82) / 0.18) + 0.0004 for t in [k / 14 for k in range(15)]],
			14 if HI else 7), tint(RIBC, 0.06, 40.0), "chest", lo=0, hi=1, kind="bone")
		th = math.radians(90 - 46 * sx)
		d = Vector((math.cos(th), 0, math.sin(th)))
		peg = [Vector((0, C.y - 0.012, C.z)) + d * (0.146 + 0.12 * t) for t in [k / 10 for k in range(11)]]
		add(tube("peg", peg, [0.0058 if t < 0.75 else 0.0058 * (1 - (t - 0.75) / 0.25) + 0.0004 for t in [k / 10 for k in range(11)]],
			12 if HI else 6), tint(RIBC, 0.06, 40.0), "chest", lo=0, hi=1, kind="bone")
		# the post up the back to the bar
		post = [Vector((sx * 0.1, 0.088, 0.215)).lerp(Vector((sx * 0.135, C.y - 0.004, C.z - 0.004)), t / 8) for t in range(9)]
		add(tube("post", post, 0.0068, 12 if HI else 6), tint(RIBC, 0.06, 40.0), "chest", lo=0, hi=1, kind="bone")
		# bindings where each rib crosses the bar and the peg: a wound band and a cross of cord
		for i, R in enumerate(RIB_R):
			for pdir, p in ((Vector((1, 0, 0)), Vector((sx * R, C.y - 0.004, C.z - 0.004))),
					(d, Vector((0, C.y - 0.008, C.z)) + d * R)):
				band = [p - pdir * 0.007 + pdir * 0.014 * t / (3 if HI else 1) for t in range(4 if HI else 2)]
				add(tube("knot", band, 0.0098, 10 if HI else 5), tint(CORD, 0.1, 90.0), "chest", lo=0, hi=1, kind="cord")
				ribdir = Vector((-p.z + C.z, 0, p.x)).normalized() if True else None
				for sgn in ((-1, 1) if HI else (1,)):
					ax = (pdir + ribdir * sgn).normalized().cross(Vector((0, 1, 0)))
					add(torus("knot", p + Vector((0, 0.0, 0)), 0.0095, 0.0017, ax, 16 if HI else 6, 6 if HI else 3),
						tint(CORD, 0.1, 90.0), "chest", lo=0, hi=0, kind="cord")
	star()


def star():
	"""Eight points (four long, four short), faceted: a ridge to each point, raised in the middle front and back."""
	c = Vector((0, ARCH_C.y + 0.004, ARCH_C.z + RIB_R[-1] + 0.002))
	bm = bmesh.new()
	f = bm.verts.new(c + Vector((0, -0.01, 0)))
	b = bm.verts.new(c + Vector((0, 0.01, 0)))
	rim = []
	for k in range(16):
		a = math.radians(90 + k * 22.5)
		r = (0.046 if k % 4 == 0 else 0.026) if k % 2 == 0 else 0.011
		rim.append(bm.verts.new(c + Vector((math.cos(a) * r, 0, math.sin(a) * r))))
	for k in range(16):
		p, q = rim[k], rim[(k + 1) % 16]
		bm.faces.new((f, q, p))
		bm.faces.new((b, p, q))
	ob = link("star", bm)
	fix_out(ob)
	add(ob, tint(GOLD, 0.04, 60.0), "chest", lo=0, hi=0, kind="none")
	add(torus("star_ring", c + Vector((0, 0.006, 0)), 0.012, 0.0028, (0, 1, 0), 24 if HI else 12, 8 if HI else 5),
		tint(GOLD, 0.04, 60.0), "chest", lo=0, hi=0, kind="metal")


def streamer_sim(key, x0, x1, y, top, length, seed):
	"""Torn cloth hanging from the bar: a strip gathered at the top, simulated hanging (Blender's cloth), kept as a mesh."""
	if key in CACHE:
		return CACHE[key]
	rnd = random.Random(seed)
	nx, ny = 15, 46
	bm = bmesh.new()
	vs = [[bm.verts.new((lerp(x0, x1, i / (nx - 1)), y + rnd.uniform(-0.0015, 0.0015), top - length * j / (ny - 1)))
		for i in range(nx)] for j in range(ny)]
	cut = []
	tails = [rnd.random() < 0.3 for _ in range(nx - 1)]
	for i in range(nx - 1):
		c = 0.7 + rnd.uniform(0, 0.14) + (0.18 if tails[i] else 0.0)
		cut.append(int(min(1.0, c) * (ny - 1)))
	for j in range(ny - 1):
		for i in range(nx - 1):
			if j < cut[i]:
				bm.faces.new((vs[j][i], vs[j][i + 1], vs[j + 1][i + 1], vs[j + 1][i]))
	for v in list(bm.verts):
		if not v.link_faces:
			bm.verts.remove(v)
	ob = link("vane_sim", bm)
	pins = ob.vertex_groups.new(name="pin")
	top_idx = [v.index for v in ob.data.vertices if abs(v.co.z - top) < 1e-6]
	pins.add(top_idx, 1.0, "REPLACE")
	# gather the top edge (shape key, eased in over the first frames): pinned points follow it, the slack falls in folds
	ob.shape_key_add(name="basis")
	sk = ob.shape_key_add(name="gather")
	mid = (x0 + x1) / 2
	for i in top_idx:
		co = ob.data.vertices[i].co
		k = (co.x - mid) / ((x1 - x0) / 2)
		sk.data[i].co = Vector((mid + k * (x1 - x0) / 2 * 0.72, y + 0.0045 * math.sin(k * 7.0 + seed), top))
	sk.value = 0.0
	sk.keyframe_insert("value", frame=1)
	sk.value = 1.0
	sk.keyframe_insert("value", frame=14)
	m = ob.modifiers.new("cloth", "CLOTH")
	s = m.settings
	s.quality = 8
	s.mass = 0.12
	s.air_damping = 3.0
	s.tension_stiffness = 12
	s.compression_stiffness = 12
	s.shear_stiffness = 4
	s.bending_stiffness = 0.06
	s.vertex_group_mass = "pin"
	s.pin_stiffness = 1.0
	m.point_cache.frame_start = 1
	m.point_cache.frame_end = 90
	sc = bpy.context.scene
	for f in range(1, 91):
		sc.frame_set(f)
	dg = bpy.context.evaluated_depsgraph_get()
	me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	sc.frame_set(1)
	bpy.data.objects.remove(ob, do_unlink=True)
	CACHE[key] = me
	return me


def streamers():
	C = ARCH_C
	for sx, (a, b), length, seed in ((-1, (0.19, 0.28), 0.31, 3), (1, (0.2, 0.272), 0.29, 8)):
		me = streamer_sim("vane%d" % sx, sx * a, sx * b, C.y - 0.002, C.z - 0.012, length, seed)
		ob = bpy.data.objects.new("vane", me.copy())
		bpy.context.scene.collection.objects.link(ob)
		solidify(ob, 0.0025, 0.0)
		side = "l" if sx < 0 else "r"
		top = C.z - 0.012

		def wf(p, side=side, top=top, length=length):
			d = (top - p.z) / length * 3.0  # 0 .. 3 down the strip
			w = {}
			for k in range(3):
				x = max(0.0, 1 - abs(d - (k + 0.5)))
				if x > 0:
					w["vane_%s%d" % (side, k)] = x
			if d < 0.5:
				w = {"vane_%s0" % side: 1.0}
			if d > 2.5:
				w = {"vane_%s2" % side: 1.0}
			return w
		add(ob, tint(VANE, 0.07, 30.0, low=(C.z - 0.012 - length, C.z - 0.1, 0.78)), wf, lo=0, hi=2)


def sleeve(name, A, B, r0, r1, phase):
	A, B = Vector(A), Vector(B)
	d = (B - A).normalized()
	u = d.cross(Vector((0, 0, 1))).normalized()
	if u.length < 0.1:
		u = Vector((1, 0, 0))
	v = u.cross(d).normalized()
	rings = []
	T = 9
	n = 32
	for j in range(T):
		t = j / (T - 1)
		c = A.lerp(B, t) + Vector((0, 0, -0.022 * t * t))
		r = lerp(r0, r1, t ** 1.4)
		ring = []
		for i in range(n):
			a = 2 * math.pi * i / n
			k = 1 + 0.07 * t * math.sin(a * 6 + phase) + 0.03 * math.sin(a * 11 + phase * 2)
			droop = 0.02 * t * max(0.0, -math.sin(a))  # the loose cloth hangs lower under the arm
			p = c + (u * math.cos(a) + v * math.sin(a)) * r * k - Vector((0, 0, droop))
			if j == T - 1:
				p.z += 0.006 * (1 if i % 2 else -1) * (0.4 + 0.6 * abs(math.sin(i * 1.9)))
			ring.append(p)
		rings.append(ring)
	ob = loft(name, rings, cap0=False, cap1=False)
	solidify(ob, 0.006, 0.0)
	add(ob, tint(ROBE, low=(0.06, 0.14, 0.85)), "chest", lo=0, hi=3)


def bandaged(name, pts, r0, r1, bone):
	L = sum((b - a).length for a, b in zip(pts, pts[1:]))

	def rf(i, s, phi):
		r = lerp(r0, r1, s)
		if HI:
			w = s * L / 0.021 + phi / (2 * math.pi) * 0.85
			f = w - math.floor(w)
			r += 0.0032 * f * f + 0.001 * sm(0.0, 0.06, f) * sm(1.0, 0.92, f) + 0.0005 * math.sin(phi * 3 + s * 40)
		return r
	fine = []
	for a, b in zip(pts, pts[1:]):
		for s in range(40 if HI else 3):
			fine.append(a.lerp(b, s / (40 if HI else 3)))
	fine.append(pts[-1])
	ob = tube(name, fine, 0, 28 if HI else 10, rf)
	add(ob, tint(LINEN, 0.08, 50.0), bone, lo=0, hi=1, kind="cloth", amp=0.5)


ELBOW = Vector((-0.166, -0.05, 0.052))
WRIST = Vector((-0.004, -0.172, 0.112))
HAND_D = Vector((1.0, -0.22, 0.1)).normalized()
_n = Vector((0, -0.55, 1.0))
HAND_N = (_n - HAND_D * _n.dot(HAND_D)).normalized()
HAND_T = HAND_D.cross(HAND_N)   # toward the thumb (forward)


def arm_weight(p):
	s = (p - ELBOW).dot((WRIST - ELBOW).normalized()) / (WRIST - ELBOW).length
	w = sm(0.05, 0.35, s)
	return {"chest": 1 - w, "hand": w}


def hand():
	"""Her right hand, palm up, offered: a thin old hand, the fingers a little curled, the thumb out to the front."""
	d, n, t = HAND_D, HAND_N, HAND_T
	pc = WRIST + d * 0.04
	obs = []
	rows = []
	for k in range(9):  # the palm: rounded slab, broader at the knuckles
		s = -0.04 + 0.08 * k / 8
		w = lerp(0.028, 0.036, sm(-0.04, 0.03, s))
		h = lerp(0.014, 0.011, sm(-0.04, 0.04, s)) * (1 - 0.5 * sm(0.03, 0.042, s))
		ring = []
		for i in range(20):
			a = 2 * math.pi * i / 20
			c, sn = math.cos(a), math.sin(a)
			x = math.copysign(abs(c) ** (2 / 2.6), c) * w
			y = math.copysign(abs(sn) ** (2 / 2.2), sn) * h
			y -= 0.004 * (1 - (x / w) ** 2) * (1 if sn > 0 else 0)   # cupped: the palm's middle lower
			ring.append(pc + d * s + t * x + n * y)
		rows.append(ring)
	obs.append(loft("palm", rows))
	fix_out(obs[-1])
	obs.append(ellipsoid("thenar", (0, 0, 0), (1, 1, 1), 12, 8))
	m = Matrix((t * 0.016, d * 0.026, n * 0.01)).transposed().to_4x4()
	m.translation = pc + t * 0.016 - d * 0.012 + n * 0.004
	obs[-1].matrix_world = m
	apply_tf(obs[-1])
	fingers = (((0.037, 0.023, 0.019), 0.0076, 0.0225, -3), ((0.041, 0.026, 0.02), 0.0078, 0.0068, -0.5),
		((0.038, 0.024, 0.019), 0.0074, -0.0088, 2), ((0.029, 0.019, 0.017), 0.0066, -0.0235, 6))
	for k, (segs, r, off, fan) in enumerate(fingers):
		fa = math.radians(fan)
		dd = (d * math.cos(fa) - t * math.sin(fa)).normalized()
		p = pc + d * (0.038 - 0.003 * abs(k - 1.2)) + t * off + n * 0.001
		pts = [p]
		radii = [r]
		for j, L in enumerate(segs):
			bend = math.radians((10, 14, 10)[j])
			dd = (dd * math.cos(bend) + n * math.sin(bend)).normalized()
			for q in range(1, 4):
				pts.append(pts[-1] + dd * L / 3)
				radii.append(r * (1 - 0.22 * (j + q / 3) / 3) * (1.06 if q == 3 and j < 2 else 1.0))
			if HI and j < 2:
				obs.append(ellipsoid("knuckle", tuple(pts[-1]), (r * 1.08, r * 1.08, r * 1.08), 12, 8))
		radii[-1] *= 0.75
		pts.append(pts[-1] + dd * r * 0.5)
		radii.append(r * 0.45)
		obs.append(tube("finger", pts, radii, 14 if HI else 9))
	tb = pc - d * 0.022 + t * 0.026 - n * 0.002
	td = (d * 0.45 + t * 0.75 + n * 0.45).normalized()
	pts = [tb]
	radii = [0.0098]
	for j, L in enumerate((0.032, 0.026, 0.022)):
		bend = math.radians(18)
		td = (td * math.cos(bend) + d * math.sin(bend)).normalized()
		for q in range(1, 4):
			pts.append(pts[-1] + td * L / 3)
			radii.append(lerp(0.0098, 0.0072, (j + q / 3) / 3))
	pts.append(pts[-1] + td * 0.004)
	radii.append(0.004)
	obs.append(tube("thumb", pts, radii, 14 if HI else 9))
	if HI:
		ob = join_objs(obs, "hand")
		add(ob, tint(SKIN, 0.07, 60.0), arm_weight, rem=0.0006, kind="skin")
	else:
		for o in obs:
			add(o, tint(SKIN, 0.07, 60.0), arm_weight, lo=0, kind="skin")


def arms():
	# her right arm, offering: the upper arm in the wide sleeve, the bandaged forearm across to the hand
	add(tube("upper", [Vector((-0.125, 0.0, 0.2)), ELBOW], 0.03, 10), (0.36, 0.3, 0.23), "chest", lo=0, hi=1, kind="none")
	sleeve("sleeve", (-0.118, 0.0, 0.205), (-0.168, -0.058, 0.07), 0.055, 0.085, 0.4)
	fore = [ELBOW, ELBOW.lerp(WRIST, 0.5) + Vector((0, 0, 0.012)), WRIST + HAND_D * 0.01]
	bandaged("fore", fore, 0.03, 0.021, arm_weight)
	hand()
	# the other hangs at her side
	add(tube("upper", [Vector((0.125, 0.0, 0.2)), Vector((0.172, 0.006, 0.07))], 0.03, 10), (0.36, 0.3, 0.23), "chest", lo=0, hi=1, kind="none")
	sleeve("sleeve", (0.118, 0.0, 0.205), (0.178, 0.004, 0.08), 0.055, 0.082, 2.1)
	bandaged("fore", [Vector((0.172, 0.006, 0.085)), Vector((0.18, -0.006, -0.04)), Vector((0.186, -0.016, -0.16))], 0.03, 0.024, "chest")


def ossuren():
	robe()
	cowl()
	hood()
	head()
	mask()
	if "front" not in CACHE:  # what the beads lie on
		obs = [p["ob"] for p in PARTS if p["ob"].name.split(".")[0] in ("cowl", "hood", "robe", "wrap")]
		bm = bmesh.new()
		for o in obs:
			tmp = bmesh.new()
			tmp.from_mesh(o.data)
			tmp.to_mesh(o.data)
			tmp.free()
		dg = bpy.context.evaluated_depsgraph_get()
		pts, tris = [], []
		for o in obs:
			me = o.data
			base = len(pts)
			pts += [v.co.copy() for v in me.vertices]
			for p in me.polygons:
				vi = list(p.vertices)
				for k in range(1, len(vi) - 1):
					tris.append((base + vi[0], base + vi[k], base + vi[k + 1]))
		bm.free()
		CACHE["front"] = BVHTree.FromPolygons(pts, tris)
	beads()
	arch()
	streamers()
	arms()


# ---------------------------------------------------------------- build, checks

BONES = [("chest", None, (0, 0, 0.02), (0, 0, 0.2)), ("neck", "chest", (0, 0.01, 0.2), (0, 0.01, 0.31)),
	("head", "neck", (0, 0.01, 0.31), (0, 0.01, 0.5)), ("jaw", "head", (0, -0.02, 0.34), (0, -0.09, 0.3)),
	("hand", "chest", tuple(ELBOW), tuple(WRIST))]
for _sx, _s in ((-1, "l"), (1, "r")):
	_x = _sx * 0.235
	_z = ARCH_C.z - 0.012
	for _k in range(3):
		BONES.append(("vane_%s%d" % (_s, _k), "chest" if _k == 0 else "vane_%s%d" % (_s, _k - 1),
			(_x, ARCH_C.y, _z - 0.087 * _k), (_x, ARCH_C.y, _z - 0.087 * (_k + 1))))


def inside_out(ob):
	"""Faces turned the wrong way. A closed part whose faces all wind alike (each edge run both ways) and whose volume is
	positive has none; anything else is tested by ray parity (a ray from the face along its normal leaves the part an
	odd number of times: it started inside)."""
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	closed = all(len(e.link_faces) == 2 for e in bm.edges)
	if closed:
		same = 0
		for e in bm.edges:
			a, b = e.link_faces
			runs = []
			for f in (a, b):
				vs = list(f.verts)
				i = vs.index(e.verts[0])
				runs.append(vs[(i + 1) % len(vs)] == e.verts[1])
			same += runs[0] == runs[1]
		if same == 0 and bm.calc_volume(signed=True) > 0:
			total = len(bm.faces)
			bm.free()
			return 0, total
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


UVK = {"mask": 2.0, "palm": 1.6, "finger": 1.6, "thumb": 1.6, "thenar": 1.6, "hood": 1.2, "head": 0.6, "upper": 0.4,
	"throat": 0.7}


def paint(ob, col):
	me = ob.data
	at = me.attributes.new("uvk", "FLOAT", "FACE")
	kk = UVK.get(ob.name.split(".")[0], 1.0)
	for d in at.data:
		d.value = kk
	ca = me.color_attributes.new("Paint", "FLOAT_COLOR", "POINT")
	disp = DISP.get(ob.name)
	for v, d in zip(me.vertices, ca.data):
		c = col(v.co) if callable(col) else col
		if disp is not None and len(disp) == len(me.vertices):
			k = min(1.1, max(0.75, 1 + float(disp[v.index]) * 45.0))
			c = tuple(min(1.0, x * k) for x in c)
		c = lin(c)
		d.color = (c[0], c[1], c[2], 1.0)


def weights(ob, bone):
	for b in BONES:
		ob.vertex_groups.new(name=b[0])
	for v in ob.data.vertices:
		w = bone(v.co) if callable(bone) else {bone: 1.0}
		for b, x in w.items():
			if x > 0:
				ob.vertex_groups[b].add([v.index], x, "REPLACE")


def clip_report():
	"""Faces of one part crossing another's, for the pairs that should never meet (the light build)."""
	trees = {}
	for p in PARTS:
		ob = p["ob"]
		bm = bmesh.new()
		bm.from_mesh(ob.data)
		trees.setdefault(ob.name.split(".")[0], []).append(BVHTree.FromBMesh(bm))
		bm.free()
	pairs = [("mask", "hood"), ("mask", "rim"), ("mask", "wrap"), ("mask", "bead"), ("rib", "hood"), ("rib", "rim"),
		("bar", "hood"), ("peg", "hood"), ("vane", "sleeve"), ("vane", "cowl"), ("vane", "robe"), ("palm", "robe"),
		("finger", "robe"), ("finger", "cowl"), ("thumb", "cowl"), ("thumb", "robe"), ("bead", "hood"), ("star", "hood"),
		("finger", "finger"), ("palm", "sleeve"), ("fore", "cowl"), ("fore", "robe"), ("star", "rib"), ("rim", "wrap")]
	for a, b in pairs:
		n = 0
		for ta in trees.get(a, []):
			for tb in trees.get(b, []):
				if ta is tb:
					continue
				n += len(ta.overlap(tb))
		print("CLIP %s/%s %d" % (a, b, n))


def build(hi):
	global HI
	HI = hi
	PARTS.clear()
	ossuren()
	if not hi:
		bad_all = 0
		for p in PARTS:
			bad, total = inside_out(p["ob"])
			if bad:
				print("INSIDE-OUT %s %d of %d" % (p["ob"].name, bad, total))
			bad_all += bad
		print("INSIDE-OUT faces in all parts: %d" % bad_all)
		clip_report()
	for p in PARTS:
		paint(p["ob"], p["col"])
		if not hi:
			weights(p["ob"], p["bone"])
	if not hi:  # the face, hands, beads and star keep every triangle; the rest share what is left of the budget
		keep = ("mask", "palm", "thenar", "finger", "thumb", "bead", "star", "rib", "bar", "peg", "post", "knot", "string", "eye", "sash", "strap", "wrap")
		tri = lambda o: sum(len(q.vertices) - 2 for q in o.data.polygons)
		kept = sum(tri(p["ob"]) for p in PARTS if p["ob"].name.startswith(keep))
		rest = sum(tri(p["ob"]) for p in PARTS if not p["ob"].name.startswith(keep))
		r = (BUDGET - kept) / rest
		print("LIGHT kept %d, the rest %d x %.3f" % (kept, rest, r))
		if r < 1:
			for p in PARTS:
				if not p["ob"].name.startswith(keep):
					modify(p["ob"], "DECIMATE", ratio=r, use_collapse_triangulate=True)
	ob = join_objs([p["ob"] for p in PARTS], NAME + ("_dense" if hi else "_bust"))
	tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
	print("%s triangles %d" % ("DENSE" if hi else "LIGHT", tris))
	if not hi:
		select_only(ob)
		bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
		print("LIGHT after decimate %d" % sum(len(p.vertices) - 2 for p in ob.data.polygons))
	else:
		select_only(ob)
		bpy.ops.object.shade_smooth()
	return ob


# ---------------------------------------------------------------- UVs and bakes

def unwrap(ob):
	modify(ob, "TRIANGULATE")
	select_only(ob)
	ob.data.uv_layers.new(name="UV")
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.002, area_weight=0.0)
	bpy.ops.object.mode_set(mode="OBJECT")
	# texel share by part: the face and the hand get more of the map, what is hidden or far behind less
	me = ob.data
	k = me.attributes.get("uvk")
	if k is not None:
		uv = me.uv_layers["UV"].data
		for poly in me.polygons:
			s = k.data[poly.index].value
			for li in poly.loop_indices:
				uv[li].uv = uv[li].uv * s
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.select_all(action="SELECT")
	bpy.ops.uv.pack_islands(margin=0.002, rotate=True, shape_method="CONCAVE")
	bpy.ops.object.mode_set(mode="OBJECT")


def bake(lo, hi, res, outdir):
	sc = bpy.context.scene
	sc.render.engine = "CYCLES"
	sc.cycles.device = "CPU"
	mh = bpy.data.materials.new("dense")
	mh.use_nodes = True
	nt = mh.node_tree
	nt.nodes.clear()
	at = nt.nodes.new("ShaderNodeAttribute")
	at.attribute_name = "Paint"
	em = nt.nodes.new("ShaderNodeEmission")
	o = nt.nodes.new("ShaderNodeOutputMaterial")
	nt.links.new(at.outputs["Color"], em.inputs["Color"])
	nt.links.new(em.outputs[0], o.inputs["Surface"])
	hi.data.materials.clear()
	hi.data.materials.append(mh)
	ml = bpy.data.materials.new("light")
	ml.use_nodes = True
	tex = ml.node_tree.nodes.new("ShaderNodeTexImage")
	ml.node_tree.nodes.active = tex
	lo.data.materials.clear()
	lo.data.materials.append(ml)
	b = sc.render.bake
	b.use_selected_to_active = True
	b.cage_extrusion = 0.007
	b.max_ray_distance = 0.03
	b.margin = 6
	for o2 in bpy.context.selected_objects:
		o2.select_set(False)
	hi.select_set(True)
	lo.select_set(True)
	bpy.context.view_layer.objects.active = lo
	sc.world = sc.world or bpy.data.worlds.new("w")
	sc.world.light_settings.distance = 0.06  # occlusion reach: folds and crevices, not the whole figure
	out = {}
	for kind, typ, cs, samples in (("col", "EMIT", "sRGB", 4), ("nrm", "NORMAL", "Non-Color", 4), ("ao", "AO", "Non-Color", 96)):
		img = bpy.data.images.new("%s_%s" % (NAME, kind), res, res, alpha=False)
		img.colorspace_settings.name = cs
		img.generated_color = (0.5, 0.5, 1.0, 1.0) if kind == "nrm" else (0.0, 0.0, 0.0, 1.0)
		tex.image = img
		sc.cycles.samples = samples
		if typ == "NORMAL":
			b.normal_space = "TANGENT"
		bpy.ops.object.bake(type=typ)
		if True:  # rays that found no dense surface, or its back (a normal turned away): fill from the good pixels round them
			px = np.array(img.pixels[:], np.float32).reshape(res, res, 4)
			if kind == "nrm":
				miss = px[..., 2] < 0.55
			else:
				miss = px[..., :3].max(-1) < 0.002  # Cycles writes a miss as pure black; nothing is painted that dark
			print("BAKE MISSES", kind, int(miss.sum()))
			for _ in range(64):
				if not miss.any():
					break
				ok = ~miss
				acc = np.zeros_like(px[..., :3])
				cnt = np.zeros(miss.shape, np.float32)
				for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
					o = np.roll(ok, (dy, dx), (0, 1))
					acc += np.roll(px[..., :3], (dy, dx), (0, 1)) * o[..., None]
					cnt += o
				fill = miss & (cnt > 0)
				px[fill, :3] = acc[fill] / cnt[fill][:, None]
				miss &= ~fill
			img.pixels = px.ravel()
		if kind == "ao":  # a floor: where the light model shows a surface the dense one hides, grey, not black
			px = np.array(img.pixels[:], np.float32).reshape(-1, 4)
			px[:, :3] = 0.3 + 0.7 * px[:, :3]
			img.pixels = px.ravel()
		img.filepath_raw = os.path.join(outdir, "%s_%s_%d.png" % (NAME, kind, res))
		img.file_format = "PNG"
		img.save()
		small = img.copy()
		small.scale(GAME_RES, GAME_RES)
		small.filepath_raw = os.path.join(OUT, "%s_%s.png" % (NAME, kind))
		small.file_format = "PNG"
		small.save()
		out[kind] = small
		print("BAKED", kind)
	lo.data.materials.clear()
	return out


# ---------------------------------------------------------------- rig and keys

def rig():
	arm = bpy.data.armatures.new("rig")
	ob = bpy.data.objects.new("rig", arm)
	bpy.context.scene.collection.objects.link(ob)
	select_only(ob)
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


def key(arm, f, bone, rot=(0, 0, 0), loc=(0, 0, 0)):
	pb = arm.pose.bones[bone]
	pb.rotation_euler = [math.radians(a) for a in rot]
	pb.location = loc
	pb.keyframe_insert("rotation_euler", frame=f)
	pb.keyframe_insert("location", frame=f)


def actions(arm):
	"""idle, talk, react as v1's trader (a firm nod), plus the offering hand, and the hanging cloth following the body
	a few frames late, the lower bones later and further (follow-through)."""
	arm.animation_data_create()
	made = []

	def new(name, length):
		a = bpy.data.actions.new(name)
		arm.animation_data.action = a
		made.append((a, length))

	def vanes(length, sway):
		"""sway(f) -> (swing forward-back, sideways) in degrees for the top bone; each lower one later and bigger."""
		for f in range(0, length + 1, 3):
			for s in ("l", "r"):
				for k in range(3):
					sw, side = sway(f - 4 * (k + 1))
					g = (1.0, 1.25, 1.5)[k]
					key(arm, f, "vane_%s%d" % (s, k), (sw * g, 0, side * g * (1 if s == "l" else 1)))

	new("idle", 120)
	for f, br, turn, tilt in ((0, 0, 0, 0), (30, 1, 4, 1), (60, 0, 5, 0), (90, 1, -2, -1.5), (120, 0, 0, 0)):
		key(arm, f, "chest", (-1.2 * br, 0, 0), (0, 0.004 * br, 0))
		key(arm, f, "neck", (0.6 * br, turn * 0.3, 0))
		key(arm, f, "head", (1.0 - 0.8 * br, turn * 0.7, tilt))
		key(arm, f, "jaw")
		key(arm, f, "hand", (1.5 * br, 0, 0.5 * br))
	vanes(120, lambda f: (2.0 * math.sin(2 * math.pi * f / 60.0), 1.2 * math.sin(2 * math.pi * f / 120.0)))
	new("talk", 60)
	for f, nod, turn, sh, hd in ((0, 0, 0, 0, 0), (12, 4, 3, 1, 3), (24, -1, 5, 0, -1), (36, 3, -2, 1, 4), (48, -2, -4, 0, 0),
			(60, 0, 0, 0, 0)):
		key(arm, f, "head", (nod, turn, -turn * 0.3))
		key(arm, f, "neck", (nod * 0.3, turn * 0.3, 0))
		key(arm, f, "chest", (-1.5 * sh, turn * 0.2, 0), (0, 0.005 * sh, 0))
		key(arm, f, "jaw")
		key(arm, f, "hand", (-hd, 0, hd * 0.6))
	vanes(60, lambda f: (2.5 * math.sin(2 * math.pi * f / 30.0), 1.5 * math.sin(2 * math.pi * f / 60.0)))
	new("react", 36)
	for f, nod in ((0, 0), (7, 14), (13, 13), (24, -3), (36, 0)):
		key(arm, f, "head", (nod, 0, 0))
		key(arm, f, "neck", (nod * 0.4, 0, 0))
		key(arm, f, "chest", (-nod * 0.1, 0, 0))
		key(arm, f, "jaw")
		key(arm, f, "hand", (-nod * 0.5, 0, nod * 0.2))

	def settle(f):
		if f <= 0:
			return (0.0, 0.0)
		return (7.0 * math.sin(f / 36.0 * 3 * math.pi) * math.exp(-f / 14.0), 0.0)
	vanes(36, settle)
	for a, length in made:
		for fc in a.fcurves:
			for kp in fc.keyframe_points:
				kp.interpolation = "BEZIER"
		a.use_fake_user = True
	arm.animation_data.action = None
	for a, length in made:
		tr = arm.animation_data.nla_tracks.new()
		tr.name = a.name
		tr.strips.new(a.name, 0, a)
		tr.mute = True


# ---------------------------------------------------------------- pictures

def cam_rig(scale, res):
	sc = bpy.context.scene
	sc.render.resolution_x, sc.render.resolution_y = res
	cd = bpy.data.cameras.new("c")
	cd.type = "ORTHO"
	cd.ortho_scale = scale
	cam = bpy.data.objects.new("c", cd)
	sc.collection.objects.link(cam)
	sc.camera = cam
	return cam


def shoot(cam, mid, yaw, pitch, path):
	d = Vector((math.sin(math.radians(yaw)) * math.cos(math.radians(pitch)), -math.cos(math.radians(yaw)) * math.cos(math.radians(pitch)),
		math.sin(math.radians(pitch))))
	cam.location = mid + d * 3.0
	cam.rotation_euler = (d * -1).to_track_quat("-Z", "Y").to_euler()
	bpy.context.scene.render.filepath = path
	bpy.ops.render.render(write_still=True)


VIEWS = (("front", 0, 3), ("three", -32, 6), ("side", 90, 2), ("back", 180, 3), ("left", -90, 2))


def look_paint(ob, out, tag):
	"""Workbench, the Paint colours: four sides, three-quarter, and the head close."""
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_WORKBENCH"
	sc.display.shading.light = "STUDIO"
	sc.display.shading.color_type = "VERTEX"
	sc.display.shading.show_cavity = True
	sc.display.shading.cavity_type = "BOTH"
	sc.render.film_transparent = False
	sc.world = sc.world or bpy.data.worlds.new("w")
	sc.world.color = (0.42, 0.42, 0.42)
	sc.view_settings.view_transform = "Standard"
	me = ob.data
	me.color_attributes.active_color = me.color_attributes["Paint"]
	me.color_attributes.render_color_index = list(me.color_attributes).index(me.color_attributes["Paint"])
	hidden = [o for o in sc.objects if o.type == "MESH" and o is not ob]
	for o in hidden:
		o.hide_render = True
	cam = cam_rig(0.84, (560, 760))
	for v, yaw, pitch in VIEWS:
		shoot(cam, Vector((0, 0.03, 0.24)), yaw, pitch, os.path.join(out, "%s_%s_%s.png" % (NAME, tag, v)))
	cam.data.ortho_scale = 0.3
	for v, yaw, pitch in (("face", -20, 4), ("hand", 25, 30)):
		mid = Vector((0, -0.05, 0.41)) if v == "face" else WRIST + HAND_D * 0.05
		shoot(cam, mid, yaw, pitch, os.path.join(out, "%s_%s_%s.png" % (NAME, tag, v)))
	bpy.data.objects.remove(cam, do_unlink=True)
	for o in hidden:
		o.hide_render = False


def look_full(ob, maps, out):
	"""Cycles, the baked 512 maps on the light model (colour x occlusion, the normal map): what the game holds."""
	sc = bpy.context.scene
	sc.render.engine = "CYCLES"
	sc.cycles.samples = 48
	sc.cycles.use_denoising = True
	sc.render.film_transparent = False
	sc.view_settings.view_transform = "Standard"
	m = bpy.data.materials.new("full")
	m.use_nodes = True
	nt = m.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	bsdf.inputs["Roughness"].default_value = 0.8
	tc = nt.nodes.new("ShaderNodeTexImage")
	tc.image = maps["col"]
	ta = nt.nodes.new("ShaderNodeTexImage")
	ta.image = maps["ao"]
	tn = nt.nodes.new("ShaderNodeTexImage")
	tn.image = maps["nrm"]
	mul = nt.nodes.new("ShaderNodeMix")
	mul.data_type = "RGBA"
	mul.blend_type = "MULTIPLY"
	mul.inputs["Factor"].default_value = 1.0
	nt.links.new(tc.outputs["Color"], mul.inputs[6])
	nt.links.new(ta.outputs["Color"], mul.inputs[7])
	nt.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
	nm = nt.nodes.new("ShaderNodeNormalMap")
	nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
	nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
	ob.data.materials.clear()
	ob.data.materials.append(m)
	w = bpy.data.worlds.new("w")
	sc.world = w
	w.use_nodes = True
	w.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.36, 0.36, 1)
	w.node_tree.nodes["Background"].inputs[1].default_value = 0.7
	sun_d = bpy.data.lights.new("sun", "SUN")
	sun_d.energy = 3.2
	sun_d.angle = math.radians(8)
	sun = bpy.data.objects.new("sun", sun_d)
	sc.collection.objects.link(sun)
	sun.rotation_euler = (math.radians(50), 0, math.radians(-35))
	hidden = [o for o in sc.objects if o.type == "MESH" and o is not ob]
	for o in hidden:
		o.hide_render = True
	cam = cam_rig(0.84, (560, 760))
	for v, yaw, pitch in VIEWS:
		sun.rotation_euler = (math.radians(50), 0, math.radians(-35 + yaw))
		shoot(cam, Vector((0, 0.03, 0.24)), yaw, pitch, os.path.join(out, "%s_full_%s.png" % (NAME, v)))
	cam.data.ortho_scale = 0.3
	sun.rotation_euler = (math.radians(50), 0, math.radians(-50))
	for v, yaw, pitch in (("face", -20, 4), ("hand", 25, 30)):
		mid = Vector((0, -0.05, 0.41)) if v == "face" else WRIST + HAND_D * 0.05
		shoot(cam, mid, yaw, pitch, os.path.join(out, "%s_full_%s.png" % (NAME, v)))
	ob.data.materials.clear()
	for o in hidden:
		o.hide_render = False


# ---------------------------------------------------------------- main

clear()
bpy.context.scene.render.fps = FPS
os.makedirs(ART, exist_ok=True)
lo = build(False)
hi = build(True)
print("BUILT")
if LOOK:
	os.makedirs(LOOK, exist_ok=True)
	look_paint(lo, LOOK, "light")
	look_paint(hi, LOOK, "dense")
if not FAST:
	unwrap(lo)
	maps = bake(lo, hi, RES, ART)
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, NAME + "_dense.blend"))
	if LOOK:
		look_full(lo, maps, LOOK)
	bpy.data.objects.remove(hi, do_unlink=True)
	arm = rig()
	lo.parent = arm
	m = lo.modifiers.new("arm", "ARMATURE")
	m.object = arm
	actions(arm)
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, NAME + ".blend"))
	for o in bpy.context.selected_objects:
		o.select_set(False)
	lo.select_set(True)
	arm.select_set(True)
	bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME + ".glb"), export_format="GLB", use_selection=True,
		export_animations=True, export_animation_mode="ACTIONS", export_skins=True, export_texcoords=True,
		export_normals=True, export_tangents=True, export_vertex_color="NONE", export_materials="NONE", export_apply=False)
	print("WROTE", NAME)
print("BUST V2 DONE")
