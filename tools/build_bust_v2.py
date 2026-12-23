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


def solidify(ob, t, offset=-1.0, even=True):
	modify(ob, "SOLIDIFY", thickness=t, offset=offset, use_even_offset=even, thickness_clamp=2.0 if not even else 0.0)
	fix_out(ob)
	return ob


def boolean(ob, cutter, op="DIFFERENCE", solver="EXACT"):
	before = ob.data.copy()
	nf = len(ob.data.polygons)
	m = ob.modifiers.new("b", "BOOLEAN")
	m.operation = op
	m.object = cutter
	m.solver = solver
	select_only(ob)
	bpy.ops.object.modifier_apply(modifier="b")
	bpy.data.objects.remove(cutter, do_unlink=True)
	if len(ob.data.polygons) < nf * 0.6:  # a failed cut (it can return the cutter, or nothing): keep the part uncut
		print("BOOLEAN FAILED on %s, left uncut" % ob.name)
		old = ob.data
		ob.data = before
		bpy.data.meshes.remove(old)
	else:
		bpy.data.meshes.remove(before)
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
SKIN = (0.64, 0.5, 0.43)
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
ROBE_ROWS = [(-0.17, 0.138, 0.1, 2.3, 0.0), (-0.1, 0.138, 0.1, 2.3, 0.0), (-0.045, 0.137, 0.099, 2.4, 0.0),
	(0.0, 0.128, 0.094, 2.4, 0.0), (0.045, 0.138, 0.099, 2.5, 0.0), (0.09, 0.149, 0.103, 2.6, 0.0),
	(0.135, 0.158, 0.104, 2.7, 0.004), (0.17, 0.162, 0.1, 2.7, 0.008), (0.195, 0.15, 0.095, 2.6, 0.012),
	(0.215, 0.126, 0.088, 2.4, 0.014), (0.235, 0.097, 0.078, 2.2, 0.015), (0.255, 0.072, 0.07, 2.0, 0.015)]


def robe():
	rows = []
	for z, rx, ry, p, cy in ROBE_ROWS:
		below = sm(0.0, -0.1, z)       # folds hang from the sash
		above = sm(0.0, 0.06, z) * (1 - sm(0.12, 0.2, z))  # bloused over it
		amp = 0.012 * below + 0.016 * above + 0.004
		folds = 11 if z < 0 else 9
		rows.append(sring(0, cy, z, rx * 0.88, ry * 0.94, 44, p, folds=folds, fold_amp=amp, phase=0.6 + z * 9.0))
	ob = loft("robe", rows, cap0=True, cap1=False)
	add(ob, tint(ROBE, low=(-0.17, 0.05, 0.8)), "chest", lo=0, hi=3)
	# the sash: three wound bands, and a leather strap under it
	for k, (zc, tilt, w, grow) in enumerate(((0.022, 7.0, 0.019, 0.0), (0.002, -8.0, 0.02, 0.003), (-0.018, 5.0, 0.019, 0.0015),
			(0.01, -3.0, 0.014, 0.006))):
		t = math.tan(math.radians(tilt))
		zf = lambda x, y, t=t: -y * t
		b = loft("sash", [sring(0, 0, zc + dz, (0.134 + 0.06 * abs(zc)) * 0.88 + grow, (0.099 + 0.04 * abs(zc)) * 0.94 + grow, 64 if HI else 28, 2.4, zf=zf, folds=9, fold_amp=0.012,
			phase=k * 1.3) for dz in (-w / 2, w / 2)], cap0=False, cap1=False)
		solidify(b, 0.003)
		add(b, tint(SASH, 0.08), "chest", lo=0, hi=3)
	zf = lambda x, y: -0.06 * (-y) - 0.0
	st = loft("strap", [sring(0, 0, -0.05 + dz, 0.147 * 0.88, 0.105 * 0.94, 64 if HI else 28, 2.3, zf=lambda x, y: y * 0.12 + x * 0.1) for dz in (-0.005, 0.005)],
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


# The head is smaller than the first pass and sits on a longer neck, tilted and turned a little toward the offered hand
# (the coordinator's review, 2026-12-23: "head and hood are too large and wide for the body").
HEAD_S = 0.86
HEAD_PIVOT = Vector((0, 0, 0.30))
HEAD_LIFT = 0.016
HEAD_ROT = Matrix.Rotation(math.radians(-5), 4, "Y") @ Matrix.Rotation(math.radians(-8), 4, "Z")


def head_tf(p):
	return (HEAD_ROT @ ((Vector(p) - HEAD_PIVOT) * HEAD_S)) + HEAD_PIVOT + Vector((0, 0, HEAD_LIFT))


def head_inv(p):
	return (HEAD_ROT.inverted() @ (Vector(p) - HEAD_PIVOT - Vector((0, 0, HEAD_LIFT)))) / HEAD_S + HEAD_PIVOT


def move_parts(first, f):
	"""Moves every part added since index first through f (the dense displacement stays with its vertex)."""
	for p in PARTS[first:]:
		me = p["ob"].data
		for v in me.vertices:
			v.co = f(v.co)
		me.update()


def proxies():
	"""Smooth closed stand-ins for what the cloth falls on (head and mask, neck, shoulders, arms): thin shells and
	open edges in the real parts threw cloth points out in spikes."""
	obs = [ellipsoid("px", tuple(head_tf(Vector((0, 0.022, 0.412)))), (0.074 * HEAD_S, 0.09 * HEAD_S, 0.104 * HEAD_S), 20, 12),
		ellipsoid("px", tuple(head_tf(Vector((0, -0.055, 0.405)))), (0.05 * HEAD_S, 0.05 * HEAD_S, 0.1 * HEAD_S), 20, 12),
		tube("px", [Vector((0, 0, 0.2)), Vector((0, 0.004, 0.34))], 0.048, 16),
		ellipsoid("px", (0, 0.005, 0.12), (0.155, 0.1, 0.13), 32, 16),
		tube("px", [Vector((-0.11, 0.0, 0.2)), Vector((-0.17, -0.06, 0.065))], 0.048, 12),
		tube("px", [Vector((0.11, 0.0, 0.2)), Vector((0.185, 0.0, -0.05))], 0.048, 12),
		tube("px", [ELBOW, WRIST], 0.03, 12)]
	return obs


def garment_sim():
	"""Hood and cowl as ONE cloth: a full shell from the crown to a hem over the chest and shoulders, a little larger
	than what it covers and fuller in front, with a hole for the face whose rim is held round the mask; Blender's cloth
	lets it fall onto the head, neck, shoulders and arms, so it fits the skull, folds round the face and hangs in heavy
	folds over the chest. Kept as a mesh (shared by both builds)."""
	if "garment" in CACHE:
		return CACHE["garment"]
	colliders = proxies()
	T, N = 64, 96
	face_c = head_tf(Vector((0, -0.06, 0.41)))
	rings = []
	for j in range(T):
		t = j / (T - 1)
		# crown .. brow .. chin .. neck .. shoulders .. hem; (t, z, half width, half depth, centre y)
		z = table([(0, 0.53), (0.1, 0.518), (0.3, 0.43), (0.45, 0.335), (0.55, 0.29), (0.72, 0.235), (1.0, 0.16)], t)
		rx = table([(0, 0.02), (0.1, 0.07), (0.3, 0.09), (0.45, 0.1), (0.55, 0.122), (0.72, 0.19), (1.0, 0.205)], t)
		ry = table([(0, 0.022), (0.1, 0.09), (0.3, 0.118), (0.45, 0.11), (0.55, 0.11), (0.72, 0.13), (1.0, 0.142)], t)
		cy = table([(0, 0.012), (0.3, -0.004), (0.5, 0.0), (1.0, 0.0)], t)
		ring = []
		for i in range(N):
			a = 2 * math.pi * i / N
			c, s = math.cos(a), math.sin(a)
			front = max(0.0, -s)
			full = 1 + (0.1 + 0.12 * front) * sm(0.55, 0.75, t)  # cloth to spare below the neck, most in front: it falls in folds
			x = c * rx * full
			y = s * ry * full + cy
			zz = z - (0.045 * front ** 1.5 + 0.015 * c * c) * sm(0.6, 1.0, t)   # the cowl dips lowest in front
			raw = Vector((x, y, zz))
			ring.append(raw.lerp(head_tf(raw), sm(0.62, 0.42, t)))
		rings.append(ring)
	bm = bmesh.new()
	vs = [[bm.verts.new(p) for p in r] for r in rings]
	# the face: an opening from the brow to the chin, widest at the eyes (in the head's own frame)
	hole = set()
	for j in range(T):
		for i in range(N):
			q = (HEAD_ROT.inverted() @ ((vs[j][i].co - HEAD_PIVOT - Vector((0, 0, HEAD_LIFT))))) / HEAD_S + HEAD_PIVOT
			if q.y < -0.02:
				zz = q.z
				half = table([(0.3, 0.0), (0.325, 0.036), (0.37, 0.058), (0.43, 0.068), (0.48, 0.06), (0.505, 0.0)], zz)
				if abs(q.x) < half:
					hole.add((j, i))
	for j in range(T - 1):
		for i in range(N):
			k = (i + 1) % N
			quad = ((j, i), (j, k), (j + 1, k), (j + 1, i))
			if any(c in hole for c in quad):
				continue
			bm.faces.new([vs[a][b] for a, b in quad])
	bm.faces.new([vs[0][i] for i in reversed(range(N))])
	for v in list(bm.verts):
		if not v.link_faces:
			bm.verts.remove(v)
	bm.normal_update()
	ob = link("garment_sim", bm)
	# held: the rim of the face opening (where it frames the mask)
	pins = ob.vertex_groups.new(name="pin")
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	rim = [v.index for v in bm.verts if v.is_boundary and v.co.z > 0.25]
	bm.free()
	pins.add(rim, 1.0, "REPLACE")
	for c in colliders:
		c.modifiers.new("col", "COLLISION")
		c.collision.thickness_outer = 0.003
		c.collision.thickness_inner = 0.002
		c.collision.cloth_friction = 20
	start = [v.co.copy() for v in ob.data.vertices]
	m = ob.modifiers.new("cloth", "CLOTH")
	s = m.settings
	s.quality = 10
	s.mass = 0.4
	s.air_damping = 2.0
	s.tension_stiffness = 30
	s.compression_stiffness = 30
	s.shear_stiffness = 8
	s.bending_stiffness = 1.2
	s.vertex_group_mass = "pin"
	s.pin_stiffness = 1.0
	cs = m.collision_settings
	cs.distance_min = 0.003
	cs.use_self_collision = False
	cs.self_distance_min = 0.002
	m.point_cache.frame_start = 1
	m.point_cache.frame_end = 70
	sc = bpy.context.scene
	for f in range(1, 71):
		sc.frame_set(f)
	dg = bpy.context.evaluated_depsgraph_get()
	me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	sc.frame_set(1)
	bpy.data.objects.remove(ob, do_unlink=True)
	# points flung away (a run of them, so despike alone misses it): put back where they started, then smoothed in
	bm = bmesh.new()
	bm.from_mesh(me)
	bm.verts.ensure_lookup_table()
	bad = set()
	for e in bm.edges:
		if e.calc_length() > 0.04:
			bad.update(v.index for v in e.verts)
	for v in bm.verts:
		if (v.co - start[v.index]).length > 0.2:
			bad.add(v.index)
	for i in bad:
		bm.verts[i].co = start[i]
	for _ in range(8):
		for i in bad:
			v = bm.verts[i]
			nb = [e.other_vert(v).co for e in v.link_edges]
			v.co = v.co.lerp(sum(nb, Vector()) / len(nb), 0.5)
	print("FLUNG points put back %d" % len(bad))
	bm.to_mesh(me)
	bm.free()
	despike(me)
	sculpt_folds(me)
	for c in colliders:
		bpy.data.objects.remove(c, do_unlink=True)
	CACHE["garment"] = me
	return me


def sculpt_folds(me):
	"""The big folds, sculpted onto the fallen cloth: three heavy U folds of the cowl hanging one under another over the
	chest, a roll round the back of the neck, and the face opening's edge turned back into a thick soft rim."""
	bm = bmesh.new()
	bm.from_mesh(me)
	bm.normal_update()
	rim = {v for v in bm.verts if v.is_boundary and v.co.z > 0.25}
	for _ in range(30):  # the face opening was cut on the grid in steps: relax its edge along itself into a smooth curve
		new = {}
		for v in rim:
			nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
			if len(nb) == 2:
				new[v] = v.co.lerp((nb[0].co + nb[1].co) / 2, 0.6)
		for v, c in new.items():
			v.co = c
	for _ in range(6):  # and the ring behind it follows
		for v in rim:
			for e in v.link_edges:
				o = e.other_vert(v)
				if not o.is_boundary:
					nb = [x.other_vert(o).co for x in o.link_edges]
					o.co = o.co.lerp(sum(nb, Vector()) / len(nb), 0.5)
	near = {}
	for v in rim:  # how far each point is from the face opening (a few rings in)
		near[v] = 0
	front = set(rim)
	for d in range(1, 5):
		nxt = set()
		for v in front:
			for e in v.link_edges:
				o = e.other_vert(v)
				if o not in near:
					near[o] = d
					nxt.add(o)
		front = nxt
	for v in bm.verts:
		p = v.co
		out = Vector((p.x, p.y, 0.0))
		out = out.normalized() if out.length > 1e-6 else Vector((0, -1, 0))
		push = 0.0
		f = max(0.0, -out.y) ** 1.5   # how much this point faces front
		for k, (z0, a) in enumerate(((0.272, 0.011), (0.232, 0.014), (0.194, 0.012))):
			zk = z0 + 5.0 * p.x * p.x   # a U: the middle hangs lowest
			push += a * gauss(p.z, zk, 0.012 + 0.002 * k) * f * sm(0.18, 0.09, abs(p.x))
			push -= 0.3 * a * gauss(p.z, zk - 0.02, 0.007) * f * sm(0.18, 0.09, abs(p.x))   # the crease under each
		back = max(0.0, out.y)
		push += 0.012 * gauss(p.z, 0.28, 0.018) * back   # the roll of cloth at the back of the neck
		if v in near:  # the rim round the face: rolled back and thickened
			push += 0.006 * (1 - near[v] / 5.0)
		v.co = p + (v.normal if v.normal.dot(out) >= 0 else -v.normal) * push
	bm.to_mesh(me)
	bm.free()


def despike(me):
	"""Points the cloth threw out of place (far from their neighbours) are pulled back among them."""
	bm = bmesh.new()
	bm.from_mesh(me)
	moved = 0
	for _ in range(6):
		for v in bm.verts:
			nb = [e.other_vert(v).co for e in v.link_edges]
			if not nb:
				continue
			m = sum(nb, Vector()) / len(nb)
			avg = sum(((q - m).length for q in nb)) / len(nb)
			if (v.co - m).length > max(0.006, avg * 2.5):
				v.co = m
				moved += 1
	bm.to_mesh(me)
	bm.free()
	print("DESPIKE moved %d" % moved)


def garment():
	me = garment_sim()
	ob = bpy.data.objects.new("hood", me.copy())
	bpy.context.scene.collection.objects.link(ob)
	if HI:
		modify(ob, "SMOOTH", factor=0.5, iterations=2)
	else:
		modify(ob, "DECIMATE", ratio=1900.0 / max(1, sum(len(q.vertices) - 2 for q in ob.data.polygons)), use_collapse_triangulate=True)
	solidify(ob, 0.008, 0.0, even=False)
	add(ob, tint(HOOD, low=(0.1, 0.24, 0.85)), blend(0.27, 0.36), lo=0, hi=2)


def head_col(p):
	"""The wrapped head: linen, in shadow toward the face (dark behind the mask's eyes)."""
	c = tint(LINEN, 0.08, 40.0)(p)
	p = head_inv(p)
	k = lerp(1.0, 0.22, sm(-0.02, -0.06, p.y) * sm(0.36, 0.4, p.z) * sm(0.5, 0.47, p.z))
	return tuple(x * k for x in c)


def head():
	"""What the hood holds: a dark wrapped head, wraps round the neck under the mask and across the brow."""
	add(ellipsoid("head", (0, 0.016, 0.405), (0.064, 0.08, 0.097), 24 if HI else 14, 14 if HI else 9), head_col, "head", lo=0, hi=1,
		kind="cloth")
	rnd = random.Random(4)
	for k, (z, rx, ry, cy, tx, ty, w) in enumerate(()):  # (the neck and brow wraps showed as white rings: gone)
		ax, ay = math.tan(math.radians(tx)), math.tan(math.radians(ty))
		zf = lambda x, y, ax=ax, ay=ay: y * ax + x * ay
		b = loft("wrap", [sring(0, cy, z + dz, rx, ry, 48 if HI else 22, 2.0, zf=zf, folds=4, fold_amp=0.02, phase=k) for dz in (-w / 2, w / 2)],
			cap0=False, cap1=False)
		solidify(b, 0.003, 0.0)
		add(b, tint(LINEN, 0.07), "head" if z > 0.4 else blend(0.27, 0.33, "neck", "head"), lo=0, hi=3)
	add(tube("throat", [Vector((0, 0.0, 0.25)), Vector((0, 0.004, 0.36))], 0.05, 20 if HI else 12), tint(DARK, 0.07),
		blend(0.27, 0.33, "neck", "head"), lo=0, hi=2)


MASK_W = [(0, 0.008), (0.1, 0.011), (0.22, 0.017), (0.34, 0.03), (0.46, 0.047), (0.56, 0.056), (0.66, 0.057),
	(0.8, 0.055), (0.92, 0.05), (1, 0.04)]
MZ0, MZ1 = 0.292, 0.5
CRACKS = [((-0.036, 0.409), (-0.041, 0.395), (-0.039, 0.382), (-0.045, 0.37), (-0.043, 0.356)),
	((0.012, 0.497), (0.016, 0.485), (0.013, 0.474), (0.019, 0.462)),
	((0.044, 0.402), (0.04, 0.392), (0.043, 0.383)),
	((-0.004, 0.33), (-0.006, 0.318), (-0.003, 0.306))]


def gauss(x, c, w):
	return math.exp(-((x - c) / w) ** 2)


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
	y -= 0.0075 * gauss(v, 0.79, 0.045) * sm(1.0, 0.75, au)   # a brow ridge over the eyes
	y += 0.003 * gauss(v, 0.72, 0.03) * sm(0.15, 0.4, au) * sm(1.0, 0.8, au)  # set back under the brow, where the eyes are
	y -= 0.0065 * gauss(v, 0.6, 0.05) * gauss(au, 0.72, 0.16)  # cheekbones
	y += 0.0075 * gauss(v, 0.43, 0.07) * gauss(au, 0.62, 0.2)  # hollow cheeks below them
	return Vector((x, y, z))


def crack_d(p):
	d = 9.0
	for line in CRACKS:
		for (x0, z0), (x1, z1) in zip(line, line[1:]):
			a, b = Vector((x0, z0)), Vector((x1, z1))
			q = Vector((p.x, p.z))
			t = max(0.0, min(1.0, (q - a).dot(b - a) / (b - a).length_squared))
			d = min(d, (q - a.lerp(b, t)).length)
	return d


def mask_col(p):
	c = tint(BONEC, 0.05, 30.0)(p)
	k = lerp(0.35, 1.0, sm(0.0008, 0.0025, crack_d(head_inv(p))))   # the cracks darker
	return tuple(x * k for x in c)


def mask():
	nu, nv = (81, 121) if HI else (15, 25)
	bm = bmesh.new()
	vs = [[bm.verts.new(mask_point(-1 + 2 * i / (nu - 1), j / (nv - 1))) for i in range(nu)] for j in range(nv)]
	for j in range(nv - 1):
		for i in range(nu - 1):
			bm.faces.new((vs[j][i], vs[j + 1][i], vs[j + 1][i + 1], vs[j][i + 1]))
	# the mouth: a narrow upright slot through the snout (faces taken out before the shell is thickened)
	# the mouth: a thin slit across the snout above the chin (grid faces taken out before the shell is thickened; a cut
	# through the thin snout left edges shared by four faces)
	slit = 0.0022 if HI else 0.0045
	for fc in [fc for fc in bm.faces if abs(fc.calc_center_median().x) < 0.0095 and abs(fc.calc_center_median().z - 0.3365) < slit]:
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
	if HI:  # thin cracks: a long one down the left cheek, from the brow, on the right cheek, at the chin
		for line in CRACKS:
			pts = []
			for x, z in line:
				v = (z - MZ0) / (MZ1 - MZ0)
				u = x / table(MASK_W, v)
				pts.append(mask_point(u, v))
			fine = []
			for a, b in zip(pts, pts[1:]):
				for s in range(4):
					fine.append(a.lerp(b, s / 4))
			fine.append(pts[-1])
			boolean(ob, tube("crack", fine, [0.0007] * len(fine), 8))
	add(ob, mask_col, "head", lo=0, rem=0.0008, kind="bone")


def beads():
	if "beads" not in CACHE:
		tree = CACHE["front"]
		line = []  # the string as it lies on the cloth, sampled finely, then smoothed
		for k in range(200):
			th = math.pi * (0.12 + 0.76 * k / 199)
			x = 0.1 * math.cos(th)
			z = 0.272 - 0.1 * math.sin(th) ** 1.3
			hit = tree.ray_cast(Vector((x, -0.4, z)), Vector((0, 1, 0)))
			if hit[0] is None:
				continue
			line.append(hit[0] + hit[1].normalized() * 0.0098)
		for _ in range(12):
			line = [line[0]] + [(a + b * 2 + c) / 4 for a, b, c in zip(line, line[1:], line[2:])] + [line[-1]]
		L = [0.0]
		for a, b in zip(line, line[1:]):
			L.append(L[-1] + (b - a).length)
		n = int(L[-1] / 0.0188) + 1   # round beads touching, evenly spaced along the string
		pos = []
		for k in range(n):
			want = L[-1] * k / (n - 1)
			i = max(0, min(len(L) - 2, next((q for q in range(len(L) - 1) if L[q + 1] >= want), len(L) - 2)))
			t = (want - L[i]) / max(1e-9, L[i + 1] - L[i])
			pos.append(line[i].lerp(line[i + 1], t))
		CACHE["beads"] = pos
	for p in CACHE["beads"]:
		add(ellipsoid("bead", tuple(p), (0.0092, 0.0092, 0.0092), 16 if HI else 8, 10 if HI else 5), tint(GOLD, 0.05, 80.0),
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


def torn(n, seed, long=0.03):
	"""A torn hem: per point how far the cloth is missing, in ragged runs with now and then a long tatter."""
	rnd = random.Random(seed)
	out = []
	while len(out) < n:
		run = rnd.randint(2, 5)
		base = rnd.uniform(0.0, 0.4) * long
		tatter = rnd.random() < 0.18
		for k in range(run):
			tip = math.sin(math.pi * (k + 0.5) / run)
			out.append(-(long * 0.9 * tip) if tatter else base + rnd.uniform(-0.12, 0.12) * long)
	return out[:n]


def sleeve(name, A, B, r0, r1, phase, hang=0.0, bell=1.0, seed=1):
	"""A wide sleeve from the shoulder to past the elbow; past it the cloth hangs in a deep bell below the arm (hang:
	how far the lowest side falls past the end) in long folds, the hem torn."""
	A, B = Vector(A), Vector(B)
	d = (B - A).normalized()
	u = d.cross(Vector((0, 0, 1))).normalized()
	if u.length < 0.1:
		u = Vector((1, 0, 0))
	v = u.cross(d).normalized()
	if v.z < 0:
		v = -v
	rings = []
	T = 14
	n = 48 if HI else 32
	cut = torn(n, seed, 0.03)
	for j in range(T):
		t = j / (T - 1)
		c = A.lerp(B, t) + Vector((0, 0, -0.022 * t * t))
		r = lerp(r0, r1 * bell, t ** 1.6)
		ring = []
		for i in range(n):
			a = 2 * math.pi * i / n
			low = max(0.0, -math.sin(a))   # the side under the arm
			k = 1 + (0.05 + 0.16 * t * t * low) * math.sin(a * 5 + phase) + 0.03 * math.sin(a * 11 + phase * 2)
			p = c + (u * math.cos(a) + v * math.sin(a)) * r * k
			p.z -= (0.02 * t + hang * t ** 2.2) * low ** 1.3   # the loose cloth hangs below the arm
			if j >= T - 2:
				p.z += cut[i] * (1.0 if j == T - 1 else 0.4)
			ring.append(p)
		rings.append(ring)
	ob = loft(name, rings, cap0=False, cap1=False)
	solidify(ob, 0.005, 0.0)
	add(ob, tint(ROBE, low=(-0.08, 0.14, 0.82)), "chest", lo=0, hi=2)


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
		w = lerp(0.022, 0.03, sm(-0.04, 0.03, s))
		h = lerp(0.011, 0.0085, sm(-0.04, 0.04, s)) * (1 - 0.5 * sm(0.03, 0.042, s))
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
	fingers = (((0.038, 0.024, 0.02), 0.0062, 0.0185, -3), ((0.042, 0.027, 0.021), 0.0064, 0.0058, -0.5),
		((0.039, 0.025, 0.02), 0.006, -0.0072, 2), ((0.03, 0.02, 0.017), 0.0052, -0.0195, 6))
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
				radii.append(r * (1 - 0.3 * (j + q / 3) / 3) * (1.1 if q == 3 and j < 2 else 1.0))
			if HI and j < 2:
				obs.append(ellipsoid("knuckle", tuple(pts[-1]), (r * 1.05, r * 1.05, r * 1.05), 12, 8))
		for q, f in ((0.35, 0.92), (0.65, 0.72), (0.85, 0.45)):  # a rounded tip, not a cut end
			pts.append(pts[-1] + dd * r * 0.3)
			radii.append(r * 0.7 * f)
		obs.append(tube("finger", pts, radii, 14 if HI else 8))
		tip = pts[-3]
		nail = ellipsoid("nail", (0, 0, 0), (1, 1, 1), 10 if HI else 6, 6 if HI else 3)  # on the back of the finger
		m = Matrix((dd.cross(n).normalized() * r * 0.55, dd * r * 0.85, -n * r * 0.18)).transposed().to_4x4()
		m.translation = tip - n * r * 0.52 - dd * r * 0.2
		nail.matrix_world = m
		apply_tf(nail)
		fix_out(nail)
		obs.append(nail)
	tb = pc - d * 0.022 + t * 0.022 - n * 0.002
	td = (d * 0.45 + t * 0.75 + n * 0.45).normalized()
	pts = [tb]
	radii = [0.0082]
	for j, L in enumerate((0.03, 0.025, 0.021)):
		bend = math.radians(18)
		td = (td * math.cos(bend) + d * math.sin(bend)).normalized()
		for q in range(1, 4):
			pts.append(pts[-1] + td * L / 3)
			radii.append(lerp(0.0082, 0.0058, (j + q / 3) / 3))
	for f in (0.9, 0.7, 0.4):
		pts.append(pts[-1] + td * 0.0022)
		radii.append(0.0058 * f)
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
	sleeve("sleeve", (-0.118, 0.0, 0.205), (-0.172, -0.06, 0.062), 0.055, 0.075, 0.4, hang=0.1, bell=1.25, seed=5)
	fore = [ELBOW, ELBOW.lerp(WRIST, 0.5) + Vector((0, 0, 0.012)), WRIST + HAND_D * 0.022]
	bandaged("fore", fore, 0.03, 0.021, arm_weight)
	hand()
	# the other hangs at her side
	add(tube("upper", [Vector((0.125, 0.0, 0.2)), Vector((0.172, 0.006, 0.07))], 0.03, 10), (0.36, 0.3, 0.23), "chest", lo=0, hi=1, kind="none")
	sleeve("sleeve", (0.118, 0.0, 0.205), (0.19, 0.0, -0.09), 0.055, 0.07, 2.1, hang=0.03, bell=1.2, seed=9)


def ossuren():
	robe()
	n0 = len(PARTS)
	head()
	mask()
	move_parts(n0, head_tf)
	n1 = len(PARTS)
	arms()
	garment()
	if "front" not in CACHE:  # what the beads lie on
		obs = [p["ob"] for p in PARTS if p["ob"].name.split(".")[0] in ("hood", "robe")]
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


UVK = {"mask": 2.0, "palm": 1.6, "finger": 1.6, "thumb": 1.6, "thenar": 1.6, "nail": 1.6, "hood": 1.2, "head": 0.6, "upper": 0.4,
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
	for p in PARTS:
		co = [v.co for v in p["ob"].data.vertices]
		if co:
			lo_ = Vector((min(c.x for c in co), min(c.y for c in co), min(c.z for c in co)))
			hi_ = Vector((max(c.x for c in co), max(c.y for c in co), max(c.z for c in co)))
			if (hi_ - lo_).length > 0.75:
				print("HUGE", p["ob"].name, tuple(round(x, 3) for x in lo_), tuple(round(x, 3) for x in hi_))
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
		keep = ("mask", "palm", "thenar", "finger", "thumb", "bead", "star", "rib", "bar", "peg", "post", "knot", "string", "eye", "nail", "hood")
		tri = lambda o: sum(len(q.vertices) - 2 for q in o.data.polygons)
		kept = sum(tri(p["ob"]) for p in PARTS if p["ob"].name.startswith(keep))
		rest = sum(tri(p["ob"]) for p in PARTS if not p["ob"].name.startswith(keep))
		r = (BUDGET - kept) / rest
		print("LIGHT kept %d, the rest %d x %.3f" % (kept, rest, r))
		cnt = {}
		for p in PARTS:
			k = p["ob"].name.split(".")[0]
			cnt[k] = cnt.get(k, 0) + tri(p["ob"])
		print("PARTS", sorted(cnt.items(), key=lambda kv: -kv[1]))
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


def look_paint(ob, out, tag, grey=False):
	"""Workbench, the Paint colours: four sides, three-quarter, and the head close."""
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_WORKBENCH"
	sc.display.shading.light = "STUDIO"
	sc.display.shading.color_type = "SINGLE" if grey else "VERTEX"
	sc.display.shading.single_color = (0.62, 0.6, 0.57)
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
	look_paint(lo, LOOK, "lgrey", True)
	look_paint(hi, LOOK, "grey", True)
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
