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
BUDGETS = {"vael": 18000, "vael_officer": 11000}  # (the trader: a cage of thin ribs and a modelled face, all kept whole)
GEN_BUDGETS = {"vael": 18000, "vael_officer": 18000, "karst": 18000, "nacre": 18000, "keeper": 18000}  # (with generated parts: head 11k kept whole, the body takes what is left; the coordinator: under 1.2 MB, about 18k)

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = None
LOOK = None
POSE = None  # --pose <dir>: no glb; the half figure with its gesture, in material colours, rendered for concept work
for i, a in enumerate(args):
	if a == "--only":
		ONLY = args[i + 1].split(",")
	if a == "--look":
		LOOK = args[i + 1]
	if a == "--pose":
		POSE = args[i + 1]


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
	"""A closed tube along a polyline (end caps). r: one radius, or one per point (a taper). The ring's frame is
	carried along the line (parallel transport), so curling lines don't twist."""
	rings = []
	a = None
	for i, p in enumerate(pts):
		d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
		if a is None:
			up = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
			a = d.cross(up).normalized()
		else:
			a = (a - d * a.dot(d)).normalized()
		b = d.cross(a).normalized()
		rr = r[i] if isinstance(r, (list, tuple)) else r
		ring = []
		for k in range(seg):
			t = -2 * math.pi * k / seg
			ring.append(p + (a * math.cos(t) + b * math.sin(t)) * rr)
		rings.append(ring)
	ob = loft(name, rings)
	fix_out(ob)
	return ob


def torus(name, c, R, r, rot=(0, 0, 0), n=48, seg=10):
	"""A ring of radius R, tube r, flat in xy, then turned by rot (degrees) and moved to c."""
	rings = []
	for i in range(n):
		a = 2 * math.pi * i / n
		rad = Vector((math.cos(a), math.sin(a), 0))
		ring = []
		for k in range(seg):
			t = 2 * math.pi * k / seg
			ring.append(rad * (R + r * math.cos(t)) + Vector((0, 0, r * math.sin(t))))
		rings.append(ring)
	ob = loft(name, rings, loop=True)
	fix_out(ob)
	return place(ob, c, rot)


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
GLASSES = []  # glass parts (same tuples): joined after the occlusion bake, so the face under a glass helm stays lit; vertex colour blue 0 marks glass for the shader
FINE = {"lens", "ring", "rib", "seam", "lip", "line", "slit"}  # thin details kept whole when a bust is reduced to its budget (join)
FINE_FOR = {"vael": {"face", "mark", "cap", "gen_head"}, "vael_officer": {"helm", "gen_head"},
	"karst": {"gen_head"}, "nacre": {"gen_head"}, "keeper": {"gen_head"}}  # and, for these busts, these
BODY_W = 1.0
PAINT = {}  # object name -> material colour (pose renders only; the game's bust is greyscale)
COLS = {}   # the bust's colour by part-name prefix, longest first; "" is the default


def part(ob, value, bone="chest", glow=0.0, lvl=1, hard=False, col=None, glass=False):
	"""Adds a part: smoothed (subdivided lvl times) or, hard, kept crisp with small bevels on its edges. col: its
	material colour for the pose renders (else by name from COLS)."""
	# glass: see-through in the game (Vael's helms); kept out of the occlusion bake
	if hard:
		bevel(ob)
	elif lvl:
		subdiv(ob, lvl)
	if col is None:
		for k in sorted(COLS, key=len, reverse=True):
			if ob.name.startswith(k):
				col = COLS[k]
				break
	PAINT[ob.name] = col or (value, value, value)
	(GLASSES if glass else PARTS).append((ob, value, glow, bone))
	return ob


def brought(name, path):
	"""A part made elsewhere (a .glb, already placed in bust units, Z up): its painted lightness, kept as its vertex
	colours, comes in as "Shade", which part() multiplies into the part's value (Vael's face, tools/fit_vael_head.py)."""
	bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, path))
	ob = next(o for o in bpy.context.selected_objects if o.type == "MESH")
	ob.data.transform(ob.matrix_world)
	ob.matrix_world.identity()
	ob.name = ob.data.name = name
	for a in list(ob.data.color_attributes):
		a.name = "Shade"
		break
	ob.data.materials.clear()
	return ob



# ---- generated heads (the coordinator, 2026-12-23: the Vael heads made from new pictures with the local generator,
# tools/fit_gen_head.py, the hand-made glass, ribs and rings round them). `-- --hand-heads` builds the hand-made heads,
# kept as the fallback.
HAND_HEADS = "--hand-heads" in args


PROJ = {}  # generated part's object name -> its views (how its picture falls on it: tools/fit_gen_head.py), for shade_bake
SHADE_RES = 1024  # the shading texture's size (512 broke the engraved lines into dots; as one grey channel 1.4 MB on the GPU)
HEAD_SHARE = (1.0, 0.55, 0.3, 0.55)  # texels a metre by view (front, left, back, right), the head's front being 1: the speaker faces you
BODY_SHARE = (0.55, 0.3, 0.2, 0.3)


def gen_part(who, name="head"):
	"""A generated part of `who` (art/busts/gen/cast/<who>/gen_<name>.glb: the head, the body), or None (none made, or
	--hand-heads). Its shading comes from its picture (shade_bake), so its part value is 1."""
	path = os.path.join("art", "busts", "gen", "cast", who, "gen_%s.glb" % name)
	if HAND_HEADS or not os.path.isfile(os.path.join(ROOT, path)):
		return None
	import json
	ob = brought("gen_" + name, path)
	bm = bmesh.new()  # (the glb splits points along sharp edges; welded, so the unwrap sees whole surfaces)
	bm.from_mesh(ob.data)
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
	bm.to_mesh(ob.data)
	bm.free()
	with open(os.path.join(ROOT, path.replace(".glb", ".json"))) as fh:
		info = json.load(fh)
	if "line" in info:
		ob["line"] = info["line"]  # (the height of its glowing line: eyes, visor)
	PROJ[ob.name] = info["views"]
	return ob


def gen_head(who):
	return gen_part(who, "head")


def point_colours(body):
	"""The vertex colour moved to the points (each the mean of its corners): with the shading in a texture the baked
	occlusion's per-corner values only split nearly every point in the file (2 MB a bust; the coordinator's cap 1.2 MB)."""
	me = body.data
	ca = me.color_attributes["Col"]
	n = len(me.loops)
	cols = np.zeros(n * 4, np.float32)
	ca.data.foreach_get("color", cols)
	cols = cols.reshape(n, 4)
	vi = np.zeros(n, np.int64)
	me.loops.foreach_get("vertex_index", vi)
	acc = np.zeros((len(me.vertices), 4), np.float64)
	np.add.at(acc, vi, cols)
	cnt = np.bincount(vi, minlength=len(me.vertices)).astype(np.float64)
	acc /= np.maximum(cnt, 1)[:, None]
	me.color_attributes.remove(ca)
	pa = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
	pa.data.foreach_set("color", acc.astype(np.float32).ravel())
	me.color_attributes.active_color = pa
	me.color_attributes.render_color_index = list(me.color_attributes).index(pa)


def part_views(tris, co, tags, keys, sets):
	"""For every triangle of a generated part: the view it is painted from most (the one it faces, unless something
	stands in front of it there; the front preferred, neighbours agreeing, so the layout has few seams), and which views
	see it at all."""
	n = len(tris)
	tree = BVHTree.FromPolygons([tuple(c) for c in co], [tuple(t) for t in tris])
	a, b, c = co[tris[:, 0]], co[tris[:, 1]], co[tris[:, 2]]
	nr = np.cross(b - a, c - a)
	nr /= np.maximum(np.linalg.norm(nr, axis=1, keepdims=True), 1e-12)
	mid = (a + b + c) / 3.0
	seen = np.zeros((n, 4), bool)
	score = np.full((n, 4), -9.0)
	for i in np.where(tags > 0)[0]:
		for k, v in enumerate(sets[keys[tags[i] - 1]]):
			cam = Vector(v["cam"])
			d = float(nr[i] @ np.array(v["cam"]))
			vis = d > 0.02 and tree.ray_cast(Vector(mid[i]) + cam * 0.004, cam)[0] is None
			seen[i, k] = vis
			score[i, k] = d + (0.8 if k == 0 and d > 0.22 else 0.0) - (0.0 if vis else 0.8)
	link = {}
	for i in range(n):
		if tags[i] > 0:
			t = tris[i]
			for e in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
				link.setdefault((min(e), max(e)), []).append(i)
	near = [[] for _ in range(n)]
	for fs in link.values():
		for i in fs:
			near[i] += [j for j in fs if j != i]
	pick = score.argmax(axis=1)
	for _ in range(6):
		new = pick.copy()
		for i in np.where(tags > 0)[0]:
			s = score[i].copy()
			for j in near[i]:
				s[pick[j]] += 0.3
			new[i] = int(s.argmax())
		pick = new
	return pick, seen


def shade_bake(body, name):
	"""The bust's shading texture, <name>_shade.png (SHADE_RES square, 8-bit grey): the generated parts' cleaned picture
	views (tools/clean_views.py) projected onto them. The layout is the views themselves: each surface lies where the view
	that faces it sees it, at that view's scale (HEAD_SHARE, BODY_SHARE: the head's front largest), so a drawn line runs
	through unbroken; each texel blends the views that see it, weighted by how squarely, sampled smoothly at twice the
	size and averaged down. 0..0.9 is shade, 1 is glow (an eye line, a visor: the picture's own). Everything else (glass,
	rings) maps to a patch of plain shade in the corner, so its vertex colour stands."""
	bm = bmesh.new()
	bm.from_mesh(body.data)
	bmesh.ops.triangulate(bm, faces=bm.faces)
	bm.to_mesh(body.data)
	bm.free()
	me = body.data
	src = me.attributes.get("src")
	if src is None:
		return None
	nt = len(me.polygons)
	tags = np.zeros(nt, np.int32)
	src.data.foreach_get("value", tags)
	tris = np.zeros(nt * 3, np.int32)
	me.loops.foreach_get("vertex_index", tris)
	tris = tris.reshape(-1, 3)
	co = np.zeros(len(me.vertices) * 3, np.float32)
	me.vertices.foreach_get("co", co)
	co = co.reshape(-1, 3).astype(np.float64)
	keys = sorted(PROJ.keys(), key=lambda k: 0 if k.endswith("head") else 1)
	if "UVMap" not in me.uv_layers:
		me.uv_layers.new(name="UVMap")
	pick, seen = part_views(tris, co, tags, keys, PROJ)
	pics = {}
	for key in keys:
		for v in PROJ[key]:
			img = bpy.data.images.load(os.path.join(ROOT, v["img"]))
			img.colorspace_settings.name = "Non-Color"
			w, h = img.size
			pics[v["img"]] = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1, :, 0].copy()
			bpy.data.images.remove(img)
	# the layout: one box a part and view, as large as fits
	SS = 2
	R = SHADE_RES * SS
	boxes = []
	for s, key in enumerate(keys, start=1):
		for k, v in enumerate(PROJ[key]):
			m = (tags == s) & (pick == k)
			if not m.any():
				continue
			p = co[tris[m].ravel()]
			x = p[:, v["axis"]] * (1.0 if v["c1"] > 0 else -1.0)
			boxes.append([s, k, x.min(), p[:, 2].min(), x.max() - x.min(), p[:, 2].max() - p[:, 2].min(), (HEAD_SHARE if s == 1 else BODY_SHARE)[k]])
	boxes.sort(key=lambda b: -b[5] * b[6])
	GAP = 8 * SS

	def pack(sc):
		at, put = {}, []  # (each as low as it goes, against the outside or another's right side)
		for b in boxes:
			w, h = b[4] * b[6] * sc + GAP, b[5] * b[6] * sc + GAP
			best = None
			for x in [GAP] + [q[2] for q in put]:
				y = max([GAP] + [q[3] for q in put if q[0] < x + w and q[2] > x])
				if x + w <= R and y + h <= R - 24 * SS and (best is None or y < best[1]):
					best = (x, y)
			if best is None:
				return None
			put.append((best[0], best[1], best[0] + w, best[1] + h))
			at[(b[0], b[1])] = (best[0], best[1], b)
		return at
	lo, hi = 100.0, 40000.0
	for _ in range(40):
		mid = (lo + hi) / 2
		lo, hi = (mid, hi) if pack(mid) else (lo, mid)
	at = pack(lo)
	print("SHADE", name, "scale %.0f texels a metre on the head's front" % (lo / SS))
	uv = np.full((nt, 3, 2), (R - 8 * SS) / R)
	order = []
	for i in np.where(tags > 0)[0]:
		v = PROJ[keys[tags[i] - 1]][pick[i]]
		x0, y0, b = at[(tags[i], pick[i])]
		p = co[tris[i]]
		x = p[:, v["axis"]] * (1.0 if v["c1"] > 0 else -1.0)
		uv[i, :, 0] = (x0 + (x - b[2]) * b[6] * lo) / R
		uv[i, :, 1] = (y0 + (p[:, 2] - b[3]) * b[6] * lo) / R
		order.append((float(p.mean(axis=0) @ np.array(v["cam"])) + (9.0 if seen[i, pick[i]] else 0.0), i))
	order.sort()  # (nearest to the view last: what it sees is what is painted)
	me.uv_layers["UVMap"].data.foreach_set("uv", uv.reshape(-1).astype(np.float32))
	pos = np.zeros((R, R, 3), np.float32)
	nrm = np.zeros((R, R, 3), np.float32)
	tri = np.full((R, R), -1, np.int32)
	ln = np.zeros(nt * 9, np.float32)
	me.corner_normals.foreach_get("vector", ln)
	ln = ln.reshape(nt, 3, 3)
	for _, i in order:
		a, b, c = uv[i] * R
		x0, y0 = np.maximum(np.floor(uv[i].min(axis=0) * R).astype(int) - 1, 0)
		x1, y1 = np.minimum(np.ceil(uv[i].max(axis=0) * R).astype(int) + 1, R - 1)
		den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
		if abs(den) < 1e-9:
			continue
		gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
		l0 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / den
		l1 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / den
		l2 = 1.0 - l0 - l1
		m = (l0 >= -0.01) & (l1 >= -0.01) & (l2 >= -0.01)
		if not m.any():
			continue
		yy, xx = (gy[m] - 0.5).astype(int), (gx[m] - 0.5).astype(int)
		L = np.stack([l0[m], l1[m], l2[m]], axis=1)
		pos[yy, xx] = L @ co[tris[i]]
		nrm[yy, xx] = L @ ln[i]
		tri[yy, xx] = i
	out = np.full((R, R), 0.9, np.float32)
	filled = tri >= 0
	for s, key in enumerate(keys, start=1):
		m = filled & (np.where(filled, tags[tri], 0) == s)
		if not m.any():
			continue
		p, n, t = pos[m], nrm[m], tri[m]
		n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
		acc = np.zeros(len(p), np.float32)
		wsum = np.zeros(len(p), np.float32)
		for k, v in enumerate(PROJ[key]):
			pic = pics[v["img"]]
			ph, pw = pic.shape
			fx = np.clip(v["c0"] + v["c1"] * p[:, v["axis"]] - 0.5, 0, pw - 1.001)
			fy = v["r0"] + v["r1"] * p[:, 2] - 0.5 + (np.interp(p[:, 2], v["pin_z"], v["pin_d"]) if "pin_z" in v else 0.0)
			fy = np.clip(fy, 0, ph - 1.001)
			ix, iy = fx.astype(int), fy.astype(int)
			tx, ty = fx - ix, fy - iy
			val = (pic[iy, ix] * (1 - tx) + pic[iy, ix + 1] * tx) * (1 - ty) + (pic[iy + 1, ix] * (1 - tx) + pic[iy + 1, ix + 1] * tx) * ty
			d = np.clip(n @ np.array(v["cam"], np.float32), 0.0, 1.0)
			# (sharply the view a texel is laid out from, so two drawings of one line don't double it; the others only near a seam)
			w = d ** 8 * np.where(seen[t, k], 1.0, 0.0) + np.where(pick[t] == k, 0.25, 0.0)
			acc += w * val
			wsum += w
		out[m] = acc / wsum
	small = out.reshape(SHADE_RES, SS, SHADE_RES, SS)
	fl = filled.reshape(SHADE_RES, SS, SHADE_RES, SS).astype(np.float32)
	cnt = fl.sum(axis=(1, 3))
	out = np.where(cnt > 0, (small * fl).sum(axis=(1, 3)) / np.maximum(cnt, 1), 0.9)
	have = cnt > 0
	used = have.mean()
	for _ in range(8):  # (bled out round each island, so mip levels don't pull the ground in)
		pad = np.pad(out * have, 1)
		cn = np.pad(have.astype(np.float32), 1)
		N = SHADE_RES
		sm = sum(pad[1 + dy:N + 1 + dy, 1 + dx:N + 1 + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1))
		ct = sum(cn[1 + dy:N + 1 + dy, 1 + dx:N + 1 + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1))
		new = ~have & (ct > 0)
		out[new] = sm[new] / ct[new]
		have = have | new
	path = os.path.join(OUT, name + "_shade.png")
	write_grey(path, out[::-1])
	print("SHADE", name, "texels used %.0f%%" % (100.0 * used), path)
	return path


def write_grey(path, a):
	"""An 8-bit grey PNG (Blender saves three channels, four times the memory in the game). Rows from the top."""
	import struct
	import zlib
	px = (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
	h, w = px.shape
	raw = np.concatenate([np.zeros((h, 1), np.uint8), px], axis=1).tobytes()
	chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
	with open(path, "wb") as fh:
		fh.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0)) +
			chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def slab(ob, z, dz=0.008):
	"""The generated head's reach at height z: (half width, front y, back y), or None where it has no points."""
	pts = [v.co for v in ob.data.vertices if abs(v.co.z - z) < dz]
	if not pts:
		return None
	return max(abs(p.x) for p in pts), min(p.y for p in pts), max(p.y for p in pts)


def on_face(ob, z, xs, out=0.0015):
	"""Points on the generated head's front at height z, one for each x (rays from the front), out from the surface."""
	bvh = BVHTree.FromObject(ob, bpy.context.evaluated_depsgraph_get())
	pts = []
	for x in xs:
		hit = bvh.ray_cast(Vector((x, -1.0, z)), Vector((0, 1, 0)))
		if hit[0] is not None:
			pts.append(hit[0] + hit[1] * out)
	return pts


def strip(name, ob, z, xs, half, out=0.0012):
	"""A thin glowing band laid on the generated head's front at height z (2 x half high), across the xs that hit it."""
	lo, hi = on_face(ob, z - half, xs, out), on_face(ob, z + half, xs, out)
	n = min(len(lo), len(hi))
	if len(lo) != len(hi):  # (a ray missed: keep the xs both rows hit)
		both = [x for x in xs if on_face(ob, z - half, [x], out) and on_face(ob, z + half, [x], out)]
		lo, hi = on_face(ob, z - half, both, out), on_face(ob, z + half, both, out)
		n = len(lo)
	ob2 = loft(name, [lo[:n], hi[:n]], cap0=False, cap1=False, closed=False)
	solidify(ob2, 0.0012)
	return ob2


def hug_rows(ob, rows, room=0.008, above=0.0, widen=0.0):
	"""Glass rows (z, half width, half depth, centre y, half the front opening, ...) drawn in close round the generated
	head (room over its reach) from `above` up, the front opening `widen` degrees wider each side."""
	out = []
	for r in rows:
		z, rx, ry, cy = r[0], r[1], r[2], r[3]
		s = slab(ob, z) if z >= above else None
		if s is not None:
			rx = s[0] + room
			ry = max(cy - s[1], s[2] - cy) + room
		rest = list(r[4:])
		if rest and z >= above:
			rest[0] = rest[0] + widen
		out.append((z, rx, ry, cy) + tuple(rest))
	return out


def clear_rows(ob, rows, room=0.012, above=0.0):
	"""Glass rows (z, half width, half depth, centre y, ...) grown where the generated head would come through them (only
	rows above `above`: lower, the glass sits inside a collar's rim)."""
	out = []
	for r in rows:
		z, rx, ry, cy = r[0], r[1], r[2], r[3]
		s = slab(ob, z) if z >= above else None
		if s is not None:
			rx = max(rx, s[0] + room)
			ry = max(ry, max(cy - s[1], s[2] - cy) + room)
		out.append((z, rx, ry, cy) + tuple(r[4:]))
	return out



def oriented(ob, c, ax, ay, az):
	"""Moves a part built round the origin to c with its x, y, z axes along ax, ay, az (lengths kept)."""
	m = Matrix((ax, ay, az)).transposed().to_4x4()
	m.translation = c
	ob.matrix_world = m
	bpy.context.view_layer.objects.active = ob
	for o in bpy.context.selected_objects:
		o.select_set(False)
	ob.select_set(True)
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	return ob


def arm(sx, wrist, palm, grip=0.0, point=False, col=None, sleeve=None, r=0.042, hd=None):
	"""Pose renders: a forearm from the hanging upper arm's elbow to the wrist, and a hand. palm: the way the palm
	faces; grip 0 open flat .. 1 a fist; point: the index stays straight. sleeve: the forearm's colour. hd: the way the
	fingers run (the wrist bent), else on along the forearm."""
	elbow = Vector((sx * 0.2 * BODY_W, 0.01, -0.13))
	wrist = Vector(wrist)
	part(ellipsoid("elbow", tuple(elbow), (r * 1.1, r * 1.1, r * 1.1), 12, 8), 0.4, col=sleeve)
	part(tube("forearm", [elbow, elbow.lerp(wrist, 0.5), wrist], r * 0.85, 12), 0.4, lvl=1, col=sleeve)
	part(loft("cuff", [sring(0, 0, z, r, r, 14) for z in (-0.012, 0.012)]), 0.3, col=sleeve)
	cuff = PARTS[-1][0]
	fd = (wrist - elbow).normalized()
	oriented(cuff, wrist - fd * 0.02, fd.orthogonal().normalized(), fd.cross(fd.orthogonal()).normalized(), fd)
	d = Vector(hd).normalized() if hd else fd
	n = Vector(palm).normalized()
	n = (n - d * n.dot(d)).normalized()
	side = d.cross(n).normalized()
	skin = col or (0.62, 0.5, 0.42)
	palm_c = wrist + d * 0.045
	part(oriented(ellipsoid("palm", (0, 0, 0), (1, 1, 1), 12, 8), palm_c, side * 0.04, -n * 0.016, d * 0.05), 0.5, col=skin)
	for i in range(4):
		off = (i - 1.5) * 0.019
		length = (0.045, 0.05, 0.048, 0.038)[i]
		g = 0.0 if (point and i == 0) else grip
		p = palm_c + d * 0.042 + side * off * sx
		pts = [p]
		dd = d.copy()
		for k in range(3):
			ang = math.radians(g * 80.0)
			dd = (dd * math.cos(ang) + n * math.sin(ang)).normalized()
			p = p + dd * length / 3
			pts.append(p)
		part(tube("finger", pts, 0.0085, 8), 0.5, lvl=0, col=skin)
	tb = palm_c - side * sx * 0.03 + d * 0.0
	tip = tb + (d * 0.6 - side * sx * 0.5 + n * (0.2 + grip * 0.5)).normalized() * 0.045
	part(tube("thumb", [tb, tb.lerp(tip, 0.5), tip], 0.01, 8), 0.5, lvl=0, col=skin)


def blend(lo, hi, a="chest", b="head"):
	return lambda p: {a: 1 - smooth01(lo, hi, p.z), b: smooth01(lo, hi, p.z)}


# ---------------------------------------------------------------- the two busts

# A man's chest and shoulders, cut well below the chest (the cut dissolves into light in the game): the chest, the
# deltoids at the shoulder line, the trapezius sloping up to the neck. (z, half width, half depth, squareness, y)
TORSO = [(-0.08, 0.195, 0.112, 2.6, 0.0), (0.02, 0.2, 0.116, 2.6, 0.0), (0.09, 0.212, 0.12, 2.7, 0.0),
	(0.14, 0.222, 0.116, 2.8, 0.005), (0.17, 0.222, 0.106, 2.8, 0.01), (0.19, 0.19, 0.098, 2.6, 0.012),
	(0.205, 0.15, 0.09, 2.4, 0.014), (0.22, 0.112, 0.08, 2.2, 0.015), (0.235, 0.08, 0.068, 2.0, 0.015),
	(0.25, 0.058, 0.058, 2.0, 0.015)]


def body(widen=1.0, value=0.36, deep=1.0, skull=True):
	"""widen: shoulders and chest across (0.85 slight .. 1.15 heavy); deep: front to back. In pose renders the torso
	and arms run on down to the waist and elbows."""
	global BODY_W
	BODY_W = widen
	rows = ([(-0.26, 0.17, 0.105, 2.4, 0.0), (-0.16, 0.18, 0.108, 2.5, 0.0)] if POSE else []) + TORSO
	part(loft("torso", [sring(0, cy, z, rx * widen, ry * deep, 28, p) for z, rx, ry, p, cy in rows]), value)
	for sx in (-1, 1):  # the upper arms hanging from the shoulders
		part(loft("arm", [sring(sx * 0.2 * widen, 0.008, z, r, r * 1.05, 14) for z, r in
			((-0.14 if POSE else -0.09, 0.045 if POSE else 0.05), (0.05, 0.056), (0.13, 0.06), (0.175, 0.05))]), value)
	part(loft("neck", [sring(0, 0.012, z, r, r * 1.02, 14) for z, r in ((0.22, 0.058), (0.28, 0.048), (0.34, 0.046))]), 0.3, "neck")
	if skull:  # (Vael draw their own head under the glass)
		part(ellipsoid("skull", (0, 0.0, 0.405), (0.08, 0.097, 0.117), 20, 14), 0.45, "head")


def pirate():
	"""A raider: a close cloth hood with folds, peaked back; a heavy respirator with a beak-like snout and a jaw
	guard that works when he talks; a slit visor; hoses to the chest; a torn mantle in folds over the shoulders; one
	shoulder in scavenged plates stacked like scales, with a high guard up beside the head (asymmetric)."""
	COLS.update({"": (0.3, 0.21, 0.15), "mantle": (0.52, 0.29, 0.17), "hood": (0.4, 0.29, 0.21), "snout": (0.52, 0.52, 0.49),
		"ridge": (0.6, 0.58, 0.52), "jawguard": (0.44, 0.43, 0.4), "slot": (0.08, 0.08, 0.08), "can": (0.62, 0.46, 0.24),
		"canrim": (0.15, 0.14, 0.13), "hose": (0.12, 0.12, 0.12), "band": (0.14, 0.13, 0.12), "slit": (1.0, 0.5, 0.15),
		"lame": (0.5, 0.44, 0.38), "gorget": (0.48, 0.46, 0.42), "strap": (0.24, 0.15, 0.09), "buckle": (0.66, 0.5, 0.26)})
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
	COLS.update(KARST)
	g = gen_head("karst")
	if g is not None: # the generated helm, collar and stacks on the generated figure's coat, slabs and apron; the slot and the
		# stacks' bands glow as painted. Only the helm turns and nods, inside its collar
		def helm(p):
			front = -0.19 if p.z > 0.33 or (p.z > 0.285 and abs(p.x) < 0.07) else -0.163  # (the grille stands in the collar's notch)
			k = smooth01(0.262, 0.274, p.z) if abs(p.x) < (0.088 if p.z < 0.33 else 0.115) and front < p.y < (0.085 if p.z < 0.46 else 0.1) else 0.0
			return {"head": k, "chest": 1.0 - k}
		part(gen_part("karst", "body"), 1.0, "chest", lvl=0)
		part(g, 1.0, helm, lvl=0)
		return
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


# ---------------------------------------------------------------- the rest of the cast (blockouts, 2026-12-23)
# The coordinator's brief: strong shapes, no polish (they are remade from a concept sheet), unmistakable from each other
# as black shapes, each officer plainly the same people as that faction's trader; ages, builds and genders varied;
# colours from the factions. Karst is maroon, not pink: the hologram's light washes it toward pink (remake note).

KARST = {"": (0.13, 0.12, 0.13), "collar": (0.4, 0.05, 0.08), "collarband": (0.1, 0.1, 0.1), "slab": (0.33, 0.04, 0.07),
	"stack": (0.18, 0.17, 0.17), "stackrim": (0.1, 0.1, 0.1), "stackband": (0.95, 0.42, 0.12), "plate": (0.22, 0.2, 0.2),
	"brow": (0.4, 0.05, 0.08), "slotrim": (0.06, 0.06, 0.06), "sight": (1.0, 0.5, 0.15), "grille": (0.3, 0.29, 0.29),
	"bar": (0.06, 0.06, 0.06), "apron": (0.45, 0.06, 0.09), "rivet": (0.78, 0.52, 0.3), "seam": (0.06, 0.06, 0.06),
	"helm": (0.12, 0.11, 0.11), "anvil": (0.4, 0.05, 0.08), "visorbar": (0.3, 0.29, 0.29), "tall": (0.16, 0.15, 0.15),
	"pauld": (0.36, 0.04, 0.07), "cuir": (0.42, 0.05, 0.08), "ember": (1.0, 0.45, 0.12), "rod": (0.3, 0.29, 0.29)}
BONE = (0.9, 0.85, 0.72)
SAND = (0.78, 0.66, 0.48)
OGOLD = (0.8, 0.6, 0.25)
SAPH = (0.07, 0.15, 0.55)
SILVER = (0.8, 0.82, 0.88)
CERAM = (0.9, 0.91, 0.94)
GLASS = (0.45, 0.66, 0.95)
AMETH = (0.4, 0.15, 0.6)
PEARL = (0.93, 0.89, 0.95)
LILAC = (0.74, 0.6, 0.9)
MARBLE = (0.94, 0.93, 0.89)
GOLD = (0.86, 0.68, 0.3)
BLACK = (0.07, 0.07, 0.08)
GCERAM = (0.86, 0.82, 0.74)
BRONZE = (0.6, 0.42, 0.22)
TEAL = (0.25, 0.85, 0.8)


def hood(name, spec, value, folds=6, amp=0.035, seg=33):
	"""A cloth hood open at the face: spec rows (z, half width, half depth, centre y, half the opening in degrees)."""
	rings = [sring(0, cy, z, rx, ry, seg, 2.0, a0=-90 + half, a1=270 - half, folds=folds,
		fold_amp=amp * (1.0 - i / len(spec)), phase=0.3 + i * 0.25) for i, (z, rx, ry, cy, half) in enumerate(spec)]
	ob = loft(name, rings, closed=False)
	solidify(ob, 0.012)
	return part(ob, value, blend(0.26, 0.34))


def mantle(name, value, widen=1.0, folds=7, amp=0.05, jag=0.03, lift=0.0, phase=0.8):
	"""Cloth over the shoulders in folds, torn at the hem (as the pirate's)."""
	rows = []
	for i, (z, rx, ry, p, cy) in enumerate(TORSO[1:]):
		rows.append(sring(0, cy + 0.003, z - (0.03 if i == 0 else 0.0) + lift, (rx + 0.03 - i * 0.002) * widen, ry + 0.022, 40, p,
			jag=jag if i == 0 else 0.0, folds=folds, fold_amp=amp * (1.0 - i / 8.0), phase=phase))
	ob = loft(name, rows, cap0=False, cap1=False)
	solidify(ob, 0.01)
	return part(ob, value, blend(0.2, 0.3))


def face(skin=0.5, nose=True):
	"""A plain face on the skull for those who show one: brow, nose, two eyes."""
	part(box("brow", (-0.062, -0.1, 0.43), (0.062, -0.075, 0.448), 4, 16), skin, "head")
	if nose:
		part(loft("nose", [sring(0, cy, z, rx, ry, 10, 2.0) for z, rx, ry, cy in
			((0.37, 0.016, 0.014, -0.1), (0.4, 0.012, 0.014, -0.103), (0.43, 0.008, 0.01, -0.095))]), skin, "head")
	for sx in (-1, 1):
		part(ellipsoid("eye", (sx * 0.033, -0.088, 0.415), (0.014, 0.008, 0.008), 10, 6), 0.1, "head", lvl=0)


def ossuren():
	"""An Ossuren trader: an old woman, slight, wrapped in sand cloth; a long bone mask; behind her head an arch of four
	ribs fanned like a sail over a small star, with torn cloth vanes hanging from the rib ends."""
	COLS.update({"": SAND, "torso": SAND, "arm": SAND, "hood": (0.62, 0.5, 0.36), "mantle": (0.7, 0.58, 0.4),
		"mask": BONE, "rib": BONE, "eye": (0.06, 0.05, 0.04), "vane": (0.72, 0.6, 0.42), "star": OGOLD, "bead": OGOLD,
		"mouth": (0.08, 0.07, 0.06)})
	body(0.88, 0.42)
	mantle("mantle", 0.5, 0.92, folds=9, amp=0.06, jag=0.04)
	hood("hood", ((0.25, 0.098, 0.098, 0.02, 34), (0.31, 0.11, 0.12, 0.02, 48), (0.37, 0.115, 0.128, 0.02, 54),
		(0.43, 0.114, 0.128, 0.026, 56), (0.48, 0.106, 0.122, 0.032, 58), (0.52, 0.092, 0.11, 0.04, 62),
		(0.55, 0.07, 0.092, 0.05, 66), (0.565, 0.04, 0.06, 0.06, 70)), 0.52, folds=7, amp=0.04)
	# the mask: long and narrow, chin to brow, two slanted eye slits
	part(loft("mask", [sring(0, cy, z, rx, ry, 20, 2.4) for z, rx, ry, cy in
		((0.3, 0.025, 0.02, -0.075), (0.33, 0.05, 0.04, -0.07), (0.39, 0.064, 0.05, -0.06), (0.45, 0.068, 0.05, -0.052),
		(0.49, 0.058, 0.045, -0.048))]), 0.85, "head", hard=True)
	for sx in (-1, 1):
		e = box("eye", (-0.018, -0.006, -0.004), (0.018, 0.006, 0.004), 6, 10)
		part(place(e, (sx * 0.03, -0.11, 0.43), (0, sx * 14, 0)), 0.05, "head", lvl=0)
	part(box("mouth", (-0.02, -0.112, 0.345), (0.02, -0.1, 0.351), 6, 10), 0.05, "head", lvl=0)
	# the rib arch behind the head, a star at its middle
	c = Vector((0, 0.09, 0.28))
	for i, R in enumerate((0.25, 0.29, 0.33, 0.37)):
		pts = [c + Vector((math.cos(math.radians(a)) * R, 0.012 * i, math.sin(math.radians(a)) * R)) for a in range(8, 173, 8)]
		radii = [0.01 + 0.006 * math.sin(math.pi * k / (len(pts) - 1)) for k in range(len(pts))]
		part(tube("rib%d" % i, pts, radii, 10), 0.85, blend(0.3, 0.4), lvl=0)
		for sx in (-1, 1):  # torn vanes from the outer two ribs' ends
			if i >= 2:
				x = sx * R * math.cos(math.radians(10))
				v = loft("vane", [sring(x, c.y + 0.012 * i, z, 0.035, 0.004, 8, 6.0, jag=0.02 if z < 0.1 else 0.0)
					for z in (0.02 - 0.05 * (i - 2), 0.335)])
				part(v, 0.55, "chest", lvl=0)
	st = loft("star", [sring(0, 0, z, 0.05, 0.05, 16, 0.7) for z in (-0.006, 0.006)])
	part(place(st, (0, 0.1, 0.54), (90, 0, 45)), 0.9, "head", hard=True)
	for k in range(7):  # beads at the throat
		a = math.radians(-150 + k * 20)
		part(ellipsoid("bead", (math.cos(a) * 0.075, 0.012 + math.sin(a) * 0.08, 0.235), (0.012, 0.012, 0.012), 8, 6),
			0.8, "chest", lvl=0)


def ossuren_officer():
	"""An Ossuren patrol officer: a young man, lean and square-shouldered, the same bone and sand people: ribbed bone
	plates across the chest, a close helm under a crescent of two horns sweeping up and forward, a bone mask with a
	gold slit, a torn sand cloak, one tall torn vane on a pole rising behind his left shoulder."""
	COLS.update({"": SAND, "torso": (0.55, 0.42, 0.24), "arm": (0.55, 0.42, 0.24), "rib": BONE, "helm": OGOLD,
		"horn": BONE, "mask": BONE, "slit": (1.0, 0.8, 0.35), "mantle": (0.68, 0.55, 0.36), "pole": (0.35, 0.26, 0.16),
		"vane": (0.74, 0.6, 0.4), "tip": OGOLD, "brace": OGOLD})
	body(1.05, 0.38)
	mantle("mantle", 0.5, 1.05, folds=8, amp=0.04, jag=0.05)
	for i, z in enumerate((-0.04, 0.0, 0.04, 0.08, 0.12, 0.16)):
		w = 0.2 - abs(z - 0.06) * 0.25
		part(loft("rib%d" % i, [sring(0, 0.0, zz, w * 1.06, 0.13 - i * 0.002, 30, 2.6, a0=-160, a1=-20) for zz in (z, z + 0.022)],
			closed=False), 0.8, "chest", lvl=0)
		solidify(PARTS[-1][0], 0.01)
	part(loft("helm", [sring(0, cy, z, rx, ry, 28, 2.2) for z, rx, ry, cy in
		((0.38, 0.095, 0.11, 0.01), (0.44, 0.1, 0.115, 0.008), (0.5, 0.09, 0.105, 0.006), (0.54, 0.06, 0.075, 0.006),
		(0.56, 0.02, 0.03, 0.006))]), 0.7, "head", hard=True)
	part(loft("mask", [sring(0, cy, z, rx, ry, 20, 2.6) for z, rx, ry, cy in
		((0.3, 0.035, 0.03, -0.078), (0.34, 0.062, 0.05, -0.07), (0.4, 0.075, 0.056, -0.062), (0.445, 0.078, 0.056, -0.058))]),
		0.85, "head", hard=True)
	slit = loft("slit", [sring(0, -0.004, z, 0.08, 0.1185, 24, 2.0, a0=-130, a1=-50) for z in (0.418, 0.428)], closed=False)
	solidify(slit, 0.004)
	part(slit, 0.95, "head", glow=1.0, lvl=0)
	for sx in (-1, 1):  # the crescent: two horns from the temples, up, out and curling forward
		pts = [Vector((sx * x, y, z)) for x, y, z in ((0.075, 0.0, 0.48), (0.13, 0.01, 0.53), (0.18, 0.0, 0.6),
			(0.2, -0.03, 0.68), (0.18, -0.07, 0.75), (0.14, -0.1, 0.79))]
		part(tube("horn", pts, [0.03, 0.026, 0.022, 0.017, 0.011, 0.004], 12), 0.85, "head", lvl=1)
	# the vane: a pole from the back of his left shoulder, a tall torn cloth hung from a cross bar
	part(tube("pole", [Vector((0.13, 0.12, 0.05)), Vector((0.15, 0.13, 0.9))], 0.009, 8), 0.3, "chest", lvl=0)
	part(tube("brace", [Vector((0.15, 0.13, 0.86)), Vector((0.3, 0.13, 0.86))], 0.007, 8), 0.7, "chest", lvl=0)
	part(loft("vane", [sring(0.225, 0.132, z, 0.068, 0.004, 10, 6.0, jag=0.03 if z < 0.5 else 0.0) for z in (0.48, 0.855)]),
		0.55, "chest", lvl=0)
	part(loft("tip", [sring(0.15, 0.13, z, r, r, 8, 2.0) for z, r in ((0.9, 0.012), (0.95, 0.008), (0.99, 0.001))]), 0.8, "chest", lvl=0)


def drop_pt(rows, z, a, out=1.0, sweep=None):
	"""A point on a lofted shell of rows (z, rx, ry, cy, [half, share]) at height z and angle a (degrees, -90 = front),
	pushed out by out (ribs sit on the glass); sweep(x, y): the lift of the foot, times the rows' share (6th item)."""
	for i in range(len(rows) - 1):
		if rows[i][0] <= z <= rows[i + 1][0] or i == len(rows) - 2:
			r0, r1 = rows[i], rows[i + 1]
			break
	t = (z - r0[0]) / max(r1[0] - r0[0], 1e-6)
	rx, ry, cy = (r0[k] + (r1[k] - r0[k]) * t for k in (1, 2, 3))
	c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
	x, y = c * rx, cy + s * ry
	if sweep and len(r0) > 5:
		z += (r0[5] + (r1[5] - r0[5]) * t) * sweep(x, y)
	return Vector((c * rx * out, cy + s * ry * out, z))


def rows_half(rows, z):
	"""The front opening's half angle at height z, between the rows."""
	for i in range(len(rows) - 1):
		if rows[i][0] <= z <= rows[i + 1][0]:
			t = (z - rows[i][0]) / (rows[i + 1][0] - rows[i][0])
			return rows[i][4] + (rows[i + 1][4] - rows[i][4]) * t
	return rows[-1][4]


def rib(name, rows, pts, r=0.0035, value=0.92, bone="head", sweep=None):
	"""A thin lead-like rib over the glass through (z, angle) points, a few steps between each."""
	line = []
	for (z0, a0), (z1, a1) in zip(pts, pts[1:]):
		for k in range(6):
			t = k / 6
			line.append(drop_pt(rows, z0 + (z1 - z0) * t, a0 + (a1 - a0) * t, 1.03, sweep))
	line.append(drop_pt(rows, pts[-1][0], pts[-1][1], 1.03, sweep))
	part(tube(name, line, r, 5), value, bone, lvl=0)


VF = ((0.0, -0.02, 0.395), (0.058, 0.068, 0.112))  # the Vael trader's face: the egg's centre and half sizes


def vael_face_pt(a, u, lift=0.0):
	"""A point on the Vael trader's face (a smooth symmetric mask, as drawn): a (degrees, -90 = front) round, u (-1 chin
	to 1 crown) up; lift pushes it out from the egg's middle (lines laid on the skin). Shaped from an egg: a narrow
	jaw, a smooth high forehead, shallow sockets behind the light line, a small straight slim nose, small closed lips,
	a soft chin."""
	(cx, cy, cz), (rx, ry, rz) = VF
	g = lambda t: math.exp(-t * t)
	sm = lambda e0, e1, t: (lambda k: k * k * (3 - 2 * k))(min(1.0, max(0.0, (t - e0) / (e1 - e0))))
	s = math.sqrt(max(0.0, 1.0 - u * u))
	c, sn = math.cos(math.radians(a)), math.sin(math.radians(a))
	f = max(0.0, -sn)  # how much the point faces front
	xn = c * s  # across the face, -1..1 of the half width
	jaw = sm(0.05, -1.0, u)
	x = rx * c * s * (1.0 - 0.17 * jaw)
	y = ry * sn * s * (1.0 - (0.08 if sn < 0 else 0.25) * jaw)
	d = 0.0  # forward (+) or back (-) along y, front only
	d -= 0.0045 * g((u - 0.115) / 0.12) * g((abs(xn) - 0.4) / 0.2)  # the sockets
	nose = min(1.0, max(0.0, (0.06 - u) / 0.4)) * (1.0 - sm(-0.36, -0.43, u)) if u < 0.06 else 0.0
	d += 0.014 * nose * g(xn / 0.13)  # the bridge and the nose, straight and slim
	d += 0.003 * g((u + 0.375) / 0.05) * g((abs(xn) - 0.15) / 0.06)  # the nostril wings
	d += 0.0042 * g((u + 0.53) / 0.045) * g(xn / 0.25)  # the upper lip
	d -= 0.003 * g((u + 0.58) / 0.018) * g(xn / 0.25)  # where the lips meet
	d += 0.0038 * g((u + 0.63) / 0.04) * g(xn / 0.21)  # the lower lip
	d -= 0.0012 * g((u + 0.72) / 0.035) * g(xn / 0.25)  # under the lip
	d += 0.002 * g((u + 0.87) / 0.08) * g(xn / 0.4)  # the chin
	y -= d * f
	p = Vector((cx + x, cy + y, cz + rz * u))
	if lift:
		p += (p - Vector((cx, cy, cz))).normalized() * lift
	return p


def vael_face():
	"""The face as one closed smooth mesh (the back sits in the cap), denser over the front."""
	angs = ([a for a in range(-180, -136, 11)] + [a for a in range(-136, -110, 4)] + [a * 0.5 for a in range(-220, -140, 5)]
		+ [a for a in range(-70, -44, 4)] + [a for a in range(-44, 180, 16)])
	us = [-0.985 + 0.03 * k for k in range(4)] + [-0.865 + 0.0275 * k for k in range(40)] + [0.235 + 0.11 * k for k in range(7)]
	return loft("face", [[vael_face_pt(a, u) for a in angs] for u in us])


def vael_cap():
	"""The close dark hood: the face's own surface grown out (a rim of about a tenth of the face's width at the front,
	rounder over the skull behind), open in front where the face shows: from the collar up both sides and over the
	forehead, so an even dark rim follows the face's edge."""
	rows = []
	for k in range(22):
		u = -1.0 + 1.985 * k / 21
		s = math.sqrt(max(1e-4, 1.0 - u * u))
		w = 0.9 * math.sqrt(max(0.0, 1.0 - (max(0.0, u) / 0.78) ** 2))  # the opening's half width, of the face's
		h = math.degrees(math.asin(min(1.0, w / s))) if w > 0 else 0.5
		ring = []
		for j in range(37):
			a = -90 + h + (360 - 2 * h) * j / 36
			back = max(0.0, math.sin(math.radians(a)))
			p = vael_face_pt(a, u, 0.0105)
			ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
			q = Vector((0.083 * ca * s, 0.04 + 0.098 * sa * s, 0.408 + 0.128 * u))  # the round skull
			t = max(back ** 0.6, min(1.0, max(0.0, (u - 0.84) / 0.15)))
			t = t * t * (3 - 2 * t)
			ring.append(p.lerp(q, t))
		rows.append(ring)
	ob = loft("cap", rows, cap0=False, cap1=True, closed=False)
	solidify(ob, 0.003)
	return ob


def vael_marks():
	"""The engraving as thin dark strips on the skin, a little bolder than drawn: a lozenge in the middle of the
	forehead, two lines from the brow curling up and out, a small spiral on each cheek. (X across, -1..1 of the half
	width; U up, as vael_face_pt.)"""
	def at(X, U, lift=0.0004):
		c = max(-0.99, min(0.99, X / math.sqrt(max(0.05, 1 - U * U))))
		return vael_face_pt(-math.degrees(math.acos(c)), U, lift)
	lines = [[(0.0, 0.5), (0.09, 0.6), (0.0, 0.72), (-0.09, 0.6), (0.0, 0.5)]]  # the lozenge
	for s in (1, -1):
		lines.append([(s * 0.04, 0.3), (s * 0.12, 0.38), (s * 0.18, 0.5), (s * 0.3, 0.6), (s * 0.42, 0.6), (s * 0.45, 0.52),
			(s * 0.38, 0.48), (s * 0.34, 0.53)])  # from the brow, up and out to a curl
		sp = []
		for k in range(16):  # a cheek spiral
			t = k / 15 * 2.2 * math.pi
			r = 0.02 + 0.075 * k / 15
			sp.append((s * (0.48 + r * math.cos(t) * 0.8), -0.4 + r * math.sin(t)))
		lines.append(sp)
	return [tube("mark", [at(X, U) for X, U in pts], 0.0008, 4) for pts in lines]


def vael():
	"""A Vael trader, as her turnaround draws her (vael_turn.jpg; rebuilt 2026-12-23 crop by crop after the user's "the
	vael heads don't look like the concept at all"): a tall faceted glass teardrop with a point, about twice her head's
	height, open at the front like a cowl, its front edges running from the point down past her cheeks; thin lead-like
	ribs dividing it (the edges, a rib down the back that forks, ribs at the sides with diagonals); in the opening a
	pale smooth mask-like face, nose and lips modelled, one narrow glowing line across the eyes; a close dark cap over
	the skull seen through the glass; a tall pale collar, higher at the back, flaring to the shoulders, the glass
	seated in its rim; a thin upright silver ring behind the head, its top just under the point; a sapphire mantle.
	Sizes measured off the sheet at 0.00124 units a pixel (chin 0.325, cap top 0.505)."""
	COLS.update({"": SAPH, "torso": SAPH, "arm": SAPH, "mantle": SAPH, "collar": CERAM, "glass": GLASS, "face": CERAM,
		"nose": CERAM, "lips": CERAM, "cap": (0.12, 0.16, 0.26), "line": (0.7, 0.9, 1.0), "ring": SILVER, "trim": SILVER,
		"rib": (0.75, 0.85, 0.95)})
	g = gen_head("vael")
	if g is None:
		body(0.86, 0.36, skull=False)
		mantle("mantle", 0.4, 0.9, folds=4, amp=0.03, jag=0.0)
		part(loft("trim", [sring(0, 0.01, z, 0.1, 0.098, 32, 2.2) for z in (0.205, 0.218)]), 0.8, "chest", lvl=0)
	else: # the generated head, whole tall collar and scrollwork band, standing on the generated figure's robe and mantle
		# (the coordinator: "Drop the hand-made shoulders"); shading and the glowing eye line from the pictures (shade_bake)
		part(gen_part("vael", "body"), 1.0, "chest", lvl=0)
		part(g, 1.0, blend(0.28, 0.36), lvl=0)
	# the collar: tall and pale, deeper than wide at the top, its rim higher at the back, flaring to the shoulders
	back_up = lambda x, y: 0.035 * (y - 0.019) / 0.093
	ob = loft("collar", [sring(0, cy, z, rx, ry, 32, 2.0, zf=zf) for z, rx, ry, cy, zf in
		((0.2, 0.15, 0.12, 0.01, None), (0.235, 0.088, 0.096, 0.012, None), (0.27, 0.07, 0.09, 0.015, None),
		(0.3, 0.062, 0.09, 0.018, lambda x, y: 0.5 * back_up(x, y)), (0.33, 0.062, 0.093, 0.019, back_up))], cap1=False)
	if g is None: # (the hand-made head: --hand-heads)
		solidify(ob, 0.008)
		part(ob, 0.88, blend(0.24, 0.34), lvl=1)
		# the head: a close dark hood round the skull, framing the face with an even rim; the face a smooth mask
		part(vael_cap(), 0.2, "head", lvl=0)
		part(vael_face(), 0.92, "head", lvl=0)
		for m in vael_marks():
			part(m, 0.22, "head", lvl=0)
		# the light line across the eyes, thin, following the face's curve
		part(tube("line", [vael_face_pt(a, 0.11, 0.0012) for a in range(-142, -37, 5)], 0.0016, 6), 0.95, "head", glow=1.0,
			lvl=0)
	else:
		bpy.data.objects.remove(ob, do_unlink=True)
	# the glass: rows (z, half width, half depth, centre y, half the front opening in degrees, share of the foot's
	# sweep); the foot hugs the collar's rim, rising toward the back; the opening's edges run nearly straight from the point
	sweep = lambda x, y: 0.035 * max(0.0, min(1.0, (y + 0.06) / 0.18)) ** 1.5
	rows = ((0.302, 0.114, 0.093, 0.022, 64, 1.0), (0.356, 0.118, 0.094, 0.022, 52, 0.55),
		(0.418, 0.113, 0.093, 0.022, 41, 0.15), (0.48, 0.102, 0.088, 0.021, 34, 0.0), (0.542, 0.077, 0.066, 0.023, 31, 0.0),
		(0.604, 0.043, 0.037, 0.025, 31, 0.0), (0.65, 0.018, 0.017, 0.028, 33, 0.0), (0.675, 0.008, 0.008, 0.029, 33, 0.0),
		(0.69, 0.0045, 0.0045, 0.03, 33, 0.0))
	if g is not None: # (close round the generated head, the face's opening wider)
		rows = hug_rows(g, rows, 0.008, above=0.4, widen=12)
	ob = loft("glass", [sring(0, cy, z, rx, ry, 48, 2.0, a0=-90 + half, a1=270 - half,
		zf=(lambda x, y, k=k: k * sweep(x, y)) if k else None) for z, rx, ry, cy, half, k in rows], closed=False)
	solidify(ob, 0.0025)
	part(ob, 0.5 if g is not None else 0.75, blend(0.33, 0.38), lvl=0, glass=True)  # (over a generated head half clear, so the dark hood reads through it)
	# the lead: a net, every rib running from the point, the foot or another rib to the point, the foot or another rib
	R = lambda pts, r=0.0035: rib("rib", rows, pts, r, sweep=sweep)
	edge = lambda z, s: -90 + rows_half(rows, z) if s > 0 else 270 - rows_half(rows, z)
	for s in (1, -1):
		R([(z, -90 + h if s > 0 else 270 - h) for z, _, _, _, h, _ in rows], 0.0045)  # the opening's edge
		side = 0 if s > 0 else 180
		R([(0.302, side), (0.69, side)])  # up the side to the point
		R([(0.42, side), (0.48, 90)])  # from the side rib up and back to the fork of the back rib
		R([(0.52, side), (0.585, edge(0.585, s))])  # from the side rib up and forward to the opening's edge
	R([(0.302, a) for a in range(-26, 207, 12)] + [(0.302, 206)], 0.005)  # the foot, seated in the collar's rim
	R([(0.69, 90), (0.48, 90)])  # down the back from the point, forking to the foot
	R([(0.48, 90), (0.302, 62)])
	R([(0.48, 90), (0.302, 118)])
	part(torus("ring", (0, 0.13, 0.458), 0.198, 0.005, (90, 0, 0)), 0.85, "head", lvl=0)


# the officer's glass shell: rows (z, half width, half depth, centre y, share of the foot's sweep)
VAELO_GLASS = ((0.303, 0.086, 0.106, -0.005, 1.0), (0.36, 0.106, 0.12, -0.003, 0.6), (0.417, 0.11, 0.124, 0.0, 0.2),
	(0.482, 0.106, 0.12, 0.006, 0.0), (0.547, 0.086, 0.096, 0.02, 0.0), (0.6, 0.056, 0.06, 0.034, 0.0),
	(0.632, 0.032, 0.034, 0.042, 0.0), (0.652, 0.014, 0.014, 0.048, 0.0), (0.667, 0.002, 0.002, 0.053, 0.0))


def vael_officer():
	"""A Vael patrol officer, as his turnaround draws him (vael_officer_turn.jpg; rebuilt 2026-12-23, read large): two
	layers. Inside, a round-crowned helm of dark steel (the dome well below the point), a curved seam over each side
	from the crown, the face plate's edge sweeping from the back round in front of the ear to the chin, a short bright
	visor slit; its foot sweeps up toward the back in a curve, with a smooth lip. Over it a clear glass shell hugging
	the steel below and rising past the dome to a point leaning back: the point is only glass, empty above the dome. A
	dark ribbed neck above the stand-up collar; a thin silver ring round the crown, tilted higher at the back and to his
	right; smooth drop-shaped ceramic shoulders over sapphire. Measured off the sheet at 0.0013 units a pixel."""
	COLS.update({"": SAPH, "torso": SAPH, "arm": SAPH, "collar": SAPH, "helm": (0.36, 0.4, 0.45), "seam": (0.22, 0.25, 0.3),
		"slit": (0.7, 0.92, 1.0), "lower": (0.5, 0.55, 0.6), "lip": SILVER, "glass": GLASS, "neck": (0.1, 0.1, 0.12),
		"ring": SILVER,
		"pauld": CERAM, "trim": SILVER})
	g = gen_head("vael_officer")
	if g is None:
		body(1.1, 0.36, skull=False)  # (the helm hides the head)
	else: # the generated helm, neck, stand-up collar and jacket on the generated figure's coat with its shoulder armour
		# (the coordinator: "Drop the hand-made shoulders"); shading and the lit visor slit from the pictures; the hand-made glass shell clear over the dome and the tilted ring
		part(gen_part("vael_officer", "body"), 1.0, "chest", lvl=0)
		part(g, 1.0, blend(0.27, 0.33), lvl=0)
		sweep = lambda x, y: 0.025 * max(0.0, min(1.0, (y + 0.1) / 0.214)) ** 1.6  # (its lip barely rises at the back)
		rows = clear_rows(g, VAELO_GLASS, 0.01)
		ob = loft("glass", [sring(0, cy, z, rx, ry, 64, 2.0, zf=(lambda x, y, k=k: k * sweep(x, y)) if k else None)
			for z, rx, ry, cy, k in rows], cap0=False)
		solidify(ob, 0.003)
		part(ob, 0.4, "head", lvl=0, glass=True)  # (value under 0.5: clear glass in the shader, rim and one streak)
		part(torus("ring", (0, 0.0, 0.528), 0.176, 0.005, (19, 14, 0), 72, 8), 0.85, "head", lvl=0)
		return
	part(loft("collar", [sring(0, 0.012, z, rx, ry, 32, 2.0) for z, rx, ry in
		((0.2, 0.12, 0.1), (0.25, 0.1, 0.09), (0.29, 0.085, 0.08))]), 0.5, blend(0.22, 0.32), lvl=1)
	for k in range(4):  # the dark ribbed neck between collar and helm
		part(torus("neck", (0, 0.01, 0.27 + k * 0.016), 0.05, 0.008, (0, 0, 0), 24, 8), 0.16, "neck", lvl=0)
	sweep = lambda x, y: 0.072 * max(0.0, min(1.0, (y + 0.1) / 0.214)) ** 1.6  # the foot, higher toward the back
	# the steel helm: rows (z, half width, half depth, centre y, share of the sweep)
	steel = ((0.3, 0.08, 0.1, -0.005, 1.0), (0.36, 0.1, 0.114, -0.003, 0.6), (0.417, 0.104, 0.118, 0.0, 0.2),
		(0.47, 0.1, 0.113, 0.002, 0.0), (0.51, 0.088, 0.1, 0.004, 0.0), (0.54, 0.068, 0.078, 0.006, 0.0),
		(0.56, 0.042, 0.048, 0.008, 0.0), (0.57, 0.006, 0.006, 0.009, 0.0))
	rings = []
	for z, rx, ry, cy, k in steel:
		ring = sring(0, cy, z, rx, ry, 40, 2.0, zf=(lambda x, y, k=k: k * sweep(x, y)) if k else None)
		for p in ring:  # the face plate drawn to a slight keel down the middle
			if p.y < cy and z < 0.5:
				p.y -= 0.008 * max(0.0, 1.0 - abs(p.x) / max(rx, 1e-6) * 3.0) * (ry / 0.118)
		rings.append(ring)
	part(loft("helm", rings, cap0=False), 0.42, "head", lvl=1)
	foot = [p * 1.0 for p in rings[0]]
	# the lower band: a lighter strip round the foot, sweeping up at the back with it (value contrast, so the
	# hologram shows it), with a bright lip at its edge
	band = loft("lower", [sring(0, -0.004, z, rx, ry, 40, 2.0, zf=lambda x, y, k=k: k * sweep(x, y))
		for z, rx, ry, k in ((0.301, 0.0815, 0.1012, 1.0), (0.32, 0.0905, 0.1078, 0.86), (0.338, 0.0975, 0.1125, 0.72))],
		cap0=False, cap1=False)
	solidify(band, 0.003)
	part(band, 0.66, "head", lvl=0)
	part(tube("lip", [Vector((p.x * 1.05, (p.y + 0.005) * 1.05 - 0.005, p.z + 0.003)) for p in foot], 0.0055, 8),
		0.97, "head", lvl=0)
	srows = [(z, rx, ry, cy) for z, rx, ry, cy, _ in steel]
	for s in (1, -1):  # the seams: over the side from the crown, and the face plate's edge from the back to the chin
		for pts in (((0.566, 60), (0.54, 20), (0.5, 0), (0.45, -15), (0.408, -25)),
				((0.43, 90), (0.428, 60), (0.425, 30), (0.41, -15), (0.37, -28), (0.34, -33))):
			dense = [(z0 + (z1 - z0) * t / 8, a0 + (a1 - a0) * t / 8) for (z0, a0), (z1, a1) in zip(pts, pts[1:]) for t in range(8)]
			line = [drop_pt(srows, z, a if s > 0 else 180 - a, 1.012) for z, a in dense + [pts[-1]]]  # (on the surface)
			part(tube("seam", line, 0.0036, 6), 0.08, "head", lvl=0)
	# the visor slit: nearly the full width of the face plate, wrapping a little round the sides
	slit = loft("slit", [sring(0, -0.002, z, 0.1065, 0.123, 30, 2.0, a0=-158, a1=-22) for z in (0.425, 0.435)], closed=False)
	solidify(slit, 0.004)
	part(slit, 1.0, "head", glow=1.0, lvl=0)
	# the glass shell: hugging the steel below, rising past the dome to the leaning point
	glass = VAELO_GLASS
	ob = loft("glass", [sring(0, cy, z, rx, ry, 64, 2.0, zf=(lambda x, y, k=k: k * sweep(x, y)) if k else None)
		for z, rx, ry, cy, k in glass], cap0=False)
	solidify(ob, 0.003)
	part(ob, 0.8, "head", lvl=0, glass=True)
	part(torus("ring", (0, 0.0, 0.528), 0.176, 0.005, (19, 14, 0), 72, 8), 0.85, "head", lvl=0)
	for sx in (-1, 1):  # drop-shaped shoulders, their points running down the arm
		d = ellipsoid("pauld", (0, 0, 0), (0.075, 0.1, 0.12), 28, 16)
		part(place(d, (sx * 0.215, 0.005, 0.12), (0, sx * 30, 0)), 0.85, "chest", lvl=0)
		part(torus("trim", (sx * 0.2, 0.005, 0.17), 0.072, 0.006, (0, sx * 30, 0), 40, 6), 0.8, "chest", lvl=0)


def shell_plate(name, c, right, up, w, h, depth, ribs=9, value=0.85, bone="head", col=None):
	"""A shallow oyster-like plate: an oval dish w x h bulging depth outward, ridged from its hinge (the lower edge) out
	to a scalloped rim; c its middle, right and up its axes (out is their cross)."""
	right, up = Vector(right).normalized(), Vector(up).normalized()
	out = right.cross(up).normalized()
	rings = []
	for k in range(1, 7):
		r = k / 6
		ring = []
		for i in range(24):
			a = 2 * math.pi * i / 24
			rr = r * (1 + 0.06 * r * max(0.0, math.sin(a)) * math.cos(a * ribs) ** 2)
			x, y = math.cos(a) * w / 2 * rr, math.sin(a) * h / 2 * rr
			z = depth * (1 - rr * rr) + 0.003 * r * math.cos(a * ribs * 2)
			ring.append(c + right * x + up * y + out * z)
		rings.append(ring)
	ob = loft(name, rings, cap0=True, cap1=False)
	solidify(ob, 0.006)
	fix_out(ob)
	return part(ob, value, bone, lvl=0, col=col)


def nacre():
	"""A Nacre trader (redesigned 2026-12-23, the user: no curl): a calm pale face with the third eye, inside a hood of
	overlapping oyster-like plates (ridged, like the officer's fan) opening round it; a mantle of layered nacre in
	three scalloped tiers; a pearl at the throat."""
	COLS.update({"": AMETH, "torso": AMETH, "arm": AMETH, "tier": PEARL, "skull": (0.8, 0.74, 0.82),
		"neck": (0.76, 0.7, 0.8), "brow": (0.78, 0.72, 0.8), "nose": (0.78, 0.72, 0.8), "eye": (0.95, 0.95, 1.0),
		"plate": PEARL, "back": LILAC, "pearl": PEARL, "clasp": LILAC})
	g = gen_head("nacre")
	if g is not None: # the generated face, shells, neck and first tier (the pearl lying on the throat) over the generated
		# figure's lower tiers
		part(gen_part("nacre", "body"), 1.0, "chest", lvl=0)
		part(g, 1.0, blend(0.285, 0.325), lvl=0)
		return
	body(1.08, 0.36, 1.05)
	part(ellipsoid("skull", (0, 0.0, 0.405), (0.074, 0.09, 0.1), 20, 12), 0.75, "head")
	face(0.7)
	part(ellipsoid("eye", (0, -0.094, 0.462), (0.01, 0.006, 0.01), 10, 6), 0.95, "head", glow=0.6, lvl=0)
	part(ellipsoid("back", (0, 0.03, 0.43), (0.095, 0.09, 0.115), 20, 12), 0.6, "head", col=LILAC)  # the hood's lining
	# the hood: an inner ring of plates round the face, an outer ring behind and over them
	F = Vector((0, 0.0, 0.41))
	for layer, (R, back, w, h, n, a0, a1) in enumerate(((0.098, 0.0, 0.1, 0.08, 7, 210, -30), (0.12, 0.05, 0.13, 0.1, 6, 200, -20))):
		for k in range(n):
			th = math.radians(a0 + (a1 - a0) * k / (n - 1))
			rad = Vector((math.cos(th), 0, math.sin(th) * 1.12))
			c = F + rad * R + Vector((0, back + 0.02 * (1 - abs(math.sin(th))), 0))
			tang = Vector((-math.sin(th), 0, math.cos(th)))
			up = (rad + Vector((0, 0.5 + layer * 0.3, 0))).normalized()
			shell_plate("plate" if layer == 0 else "back", c, tang, up, w, h, 0.018, col=PEARL if layer == 0 else LILAC)
	# the mantle: three tiers of nacre, each a scalloped cape over the one below
	for k, (z, r0, r1, drop) in enumerate(((0.24, 0.1, 0.2, 0.07), (0.205, 0.14, 0.235, 0.08), (0.165, 0.18, 0.26, 0.09))):
		inner = sring(0, 0.01, z, r0 * BODY_W, r0 * 0.85, 36, 2.4)
		outer = sring(0, 0.01, z - drop, r1 * BODY_W, r1 * 0.62, 36, 2.4, folds=12, fold_amp=0.05)
		mid = [a.lerp(b, 0.5) + Vector((0, 0, 0.012)) for a, b in zip(inner, outer)]
		ob = loft("tier", [outer, mid, inner], cap0=False, cap1=False)
		solidify(ob, 0.008)
		fix_out(ob)
		part(ob, 0.85 - 0.1 * k, "chest", lvl=1, col=PEARL if k != 1 else LILAC)
	part(torus("clasp", (0, -0.085, 0.265), 0.02, 0.005, (90, 0, 0), 24, 8), 0.6, "chest", lvl=0)
	part(ellipsoid("pearl", (0, -0.1, 0.262), (0.022, 0.022, 0.022), 16, 10), 0.95, "chest", glow=0.25, lvl=0)


def nacre_officer():
	"""A Nacre patrol officer: a woman, slight; a pearl face plate with one amethyst slit; a fan of ridged shell rising
	behind her head like a scallop; ridged shell shoulders; the same ridged amethyst mantle as the trader."""
	COLS.update({"": AMETH, "torso": AMETH, "arm": AMETH, "mantle": AMETH, "fan": PEARL, "fanrib": LILAC, "helm": PEARL,
		"slit": (0.85, 0.5, 1.0), "pauld": PEARL})
	body(0.9, 0.36)
	mantle("mantle", 0.45, 0.94, folds=13, amp=0.045, jag=0.0, phase=0.0)
	part(loft("helm", [sring(0, cy, z, rx, ry, 28, 2.2) for z, rx, ry, cy in
		((0.31, 0.07, 0.075, -0.012), (0.36, 0.085, 0.1, -0.006), (0.43, 0.09, 0.108, 0.0), (0.49, 0.082, 0.1, 0.004),
		(0.53, 0.06, 0.078, 0.006), (0.55, 0.02, 0.03, 0.006))]), 0.8, "head", lvl=1)
	slit = loft("slit", [sring(0, 0.0, z, 0.0905, 0.109, 24, 2.2, a0=-135, a1=-45) for z in (0.418, 0.428)], closed=False)
	solidify(slit, 0.004)
	part(slit, 0.95, "head", glow=1.0, lvl=0)
	fan = loft("fan", [sring(0, 0, 0, r, r, 33, 2.0, a0=6, a1=174, folds=11, fold_amp=0.05 if r > 0.1 else 0.0) for r in (0.07, 0.31)],
		closed=False)
	solidify(fan, 0.012)
	fix_out(fan)
	part(place(fan, (0, 0.085, 0.37), (90, 0, 0)), 0.85, "head", lvl=0)
	for k in range(11):  # ridges down the fan
		a = math.radians(6 + 168 * (k + 0.5) / 11)
		pts = [Vector((math.cos(a) * r, 0.073, 0.37 + math.sin(a) * r)) for r in (0.08, 0.2, 0.3)]
		part(tube("fanrib", pts, [0.008, 0.01, 0.006], 8), 0.6, "head", lvl=0)
	for sx in (-1, 1):
		for k in range(3):
			d = ellipsoid("pauld", (0, 0, 0), (0.07 - k * 0.012, 0.09 - k * 0.01, 0.035), 18, 8)
			part(place(d, (sx * (0.19 + k * 0.022), 0.006, 0.17 - k * 0.05), (0, sx * (22 + k * 14), 0)), 0.8, "chest")


def keeper():
	"""The highliners' keeper: a very old, very thin official, upright; a tall narrow plain hood, its top blunt and
	rounded (2026-12-23: no point); a stiff ceramic collar standing up behind the head; a bronze ring round the head at eye level, a teal lens
	before one eye; the face bare."""
	COLS.update({"": (0.22, 0.24, 0.26), "torso": (0.22, 0.24, 0.26), "arm": (0.22, 0.24, 0.26), "hood": (0.2, 0.22, 0.24),
		"collar": GCERAM, "edge": BRONZE, "ring": BRONZE, "lens": TEAL, "skull": (0.72, 0.62, 0.55), "neck": (0.68, 0.58, 0.5),
		"brow": (0.68, 0.58, 0.5), "nose": (0.68, 0.58, 0.5), "eye": (0.08, 0.07, 0.06), "stud": BRONZE, "chain": BRONZE})
	g = gen_head("keeper")
	if g is not None: # the generated hood, face and collar on the generated figure's robe and chain; by hand (measured off his
		# head picture, metres a pixel 0.000365) the frame standing behind him, the copper ring and the one lens
		part(gen_part("keeper", "body"), 1.0, "chest", lvl=0)
		part(g, 1.0, blend(0.27, 0.31), lvl=0)
		bow = lambda x, z: 0.142 - 0.045 * (x / 0.144) ** 2 - 0.045 * (0.57 - z) / 0.36  # (bowed back, leaning in to its foot)
		half = (((0.093, 0.562), (0.139, 0.556)), ((0.097, 0.52), (0.136, 0.52)), ((0.092, 0.45), (0.128, 0.45)),
			((0.088, 0.4), (0.121, 0.4)), ((0.082, 0.351), (0.115, 0.349)), ((0.07, 0.291), (0.106, 0.281)),
			((0.047, 0.256), (0.085, 0.236)), ((0.022, 0.244), (0.043, 0.207)), ((0.0, 0.241), (0.0, 0.197)))
		rings = []
		for sx, row in [(-1, r) for r in half] + [(1, r) for r in half[-2::-1]]:
			(xi, zi), (xo, zo) = row
			rings.append([Vector((sx * x, bow(x, z) + d, z)) for x, z, d in ((xi, zi, -0.007), (xo, zo, -0.012), (xo, zo, 0.012), (xi, zi, 0.007))])
		part(loft("collar", rings), 0.82, "chest", hard=True)
		rings = []
		for k in range(-10, 11):
			x = 0.146 * k / 10
			y, z = bow(x, 0.57), 0.584 - 0.02 * (x / 0.146) ** 2
			rings.append([Vector((x, y + dy, z + dz)) for dy, dz in ((-0.013, -0.018), (0.013, -0.018), (0.013, 0.0), (-0.013, 0.0))])
		part(loft("edge", rings), 0.55, "chest", hard=True)
		ring = torus("ring", (0, 0, 0), 0.11, 0.0036, (0, 0, 0), 64, 8)
		for v in ring.data.vertices:
			x, y, z = v.co
			v.co = (x, y * 0.82 + 0.001, z + 0.424 + y * 0.82 * 0.16)
		part(ring, 0.75, "head", lvl=0)
		lens = Vector((0.0285, -0.094, 0.411))  # (over his left eye; the right one bare)
		rim = loft("lip", [[lens + Vector((math.cos(a) * r, y, math.sin(a) * r)) for a in (2 * math.pi * i / 32 for i in range(32))]
			for r, y in ((0.0225, 0.007), (0.0225, -0.007), (0.0205, -0.0085), (0.0185, -0.006), (0.0185, 0.007))], cap0=False, cap1=False, loop=True)
		part(rim, 0.7, "head", lvl=0)
		part(ellipsoid("lens", lens + Vector((0, -0.002, 0)), (0.019, 0.0055, 0.019), 24, 12), 0.65, "head", glow=0.8, lvl=0)  # (glows teal: BustView.GLOW)
		return
	body(0.82, 0.3)
	face(0.5)
	hood("hood", ((0.25, 0.09, 0.09, 0.02, 40), (0.31, 0.1, 0.112, 0.024, 54), (0.37, 0.106, 0.122, 0.026, 58),
		(0.43, 0.106, 0.124, 0.03, 60), (0.49, 0.1, 0.12, 0.036, 62), (0.55, 0.088, 0.108, 0.044, 64),
		(0.61, 0.074, 0.093, 0.052, 66), (0.65, 0.062, 0.08, 0.058, 70), (0.676, 0.04, 0.054, 0.062, 74), (0.689, 0.012, 0.016, 0.064, 78)), 0.35, folds=3, amp=0.015)
	# the collar: a tall stiff half-shell behind the head, open to the front, its top edge bronze
	ob = loft("collar", [sring(0, cy, z, rx, ry, 30, 2.0, a0=10, a1=170) for z, rx, ry, cy in
		((0.2, 0.15, 0.12, 0.0), (0.35, 0.17, 0.14, 0.02), (0.5, 0.19, 0.15, 0.03), (0.6, 0.2, 0.15, 0.035))], closed=False)
	solidify(ob, 0.012)
	part(ob, 0.85, blend(0.25, 0.35), hard=True)
	edge = loft("edge", [sring(0, 0.035, z, 0.2, 0.15, 30, 2.0, a0=10, a1=170) for z in (0.6, 0.615)], closed=False)
	solidify(edge, 0.016)
	part(edge, 0.6, "head", lvl=0)
	part(torus("ring", (0, -0.005, 0.418), 0.125, 0.008, (0, 0, 0), 56), 0.7, "head", lvl=0)
	for sx in (-1, 1):
		part(box("stud", (sx * 0.12 - 0.01, -0.012, 0.408), (sx * 0.12 + 0.01, 0.008, 0.428), 6, 10), 0.7, "head", lvl=0)
	lens = loft("lens", [sring(0, 0, z, 0.026, 0.026, 20) for z in (-0.003, 0.003)])
	part(place(lens, (-0.033, -0.128, 0.418), (90, 0, 0)), 0.9, "head", glow=1.0, lvl=0)
	part(torus("ring", (-0.033, -0.128, 0.418), 0.027, 0.004, (90, 0, 0), 24, 8), 0.7, "head", lvl=0)
	for k in range(9):  # a chain of office across the chest
		a = math.radians(-160 + k * 17.5)
		part(ellipsoid("chain", (math.cos(a) * 0.12, math.sin(a) * 0.115, 0.13 - math.sin(math.radians(k * 22.5)) * 0.06),
			(0.012, 0.012, 0.012), 8, 6), 0.7, "chest", lvl=0)


def corith():
	"""The Emperor's officer (Corith; redesigned 2026-12-23, the user: no stepped tower): the Emperor's emblem as a sun
	crown, a low broad disc of heavy gold rays behind the head; a smooth severe gold mask with a black eye line; a high
	dark collar up to the jaw, rimmed in gold; marble plates on the chest and shoulders. Compact: the crown spreads, it
	doesn't climb."""
	COLS.update({"": BLACK, "torso": BLACK, "arm": BLACK, "collar": BLACK, "rim": GOLD, "mask": GOLD, "eyes": BLACK,
		"disc": GOLD, "ray": GOLD, "boss": GOLD, "band": GOLD, "ep": MARBLE, "epline": GOLD, "breast": MARBLE, "sun": GOLD})
	body(1.08, 0.2)
	part(box("breast", (-0.13, -0.13, -0.08), (0.13, -0.06, 0.2), 3.0, 24), 0.8, "chest", lvl=1)
	part(loft("collar", [sring(0, 0.012, z, rx, ry, 32, 3.0) for z, rx, ry in
		((0.19, 0.13, 0.12), (0.27, 0.112, 0.104), (0.32, 0.108, 0.1), (0.35, 0.12, 0.112))]), 0.2, blend(0.24, 0.34), hard=True)
	part(loft("rim", [sring(0, 0.012, z, 0.123, 0.115, 32, 3.0) for z in (0.345, 0.358)]), 0.85, "head", lvl=0)
	part(ellipsoid("mask", (0, -0.008, 0.425), (0.078, 0.094, 0.1), 20, 12), 0.85, "head")
	part(loft("mask", [sring(0, cy, z, rx, 0.012, 12, 2.0) for z, rx, cy in ((0.37, 0.004, -0.1), (0.41, 0.008, -0.106),
		(0.445, 0.006, -0.103))]), 0.85, "head", lvl=1)
	eyes = loft("eyes", [sring(0, -0.008, z, 0.0795, 0.0955, 24, 2.0, a0=-145, a1=-35) for z in (0.43, 0.437)], closed=False)
	solidify(eyes, 0.004)
	part(eyes, 0.05, "head", lvl=0)
	part(loft("band", [sring(0, -0.008, z, rx, ry, 28, 2.0) for z, rx, ry in ((0.465, 0.07, 0.086), (0.482, 0.064, 0.08))]), 0.85, "head", lvl=0)
	# the sun crown: a broad gold disc standing behind the head, a boss at its heart, heavy rays round its upper rim
	C = Vector((0, 0.085, 0.45))
	disc = loft("disc", [sring(0, 0, zz, 0.19, 0.13, 40, 2.0) for zz in (-0.008, 0.008)])
	part(place(disc, tuple(C), (90, 0, 0)), 0.85, "head", hard=True)
	part(ellipsoid("boss", (0, 0.07, 0.45), (0.05, 0.02, 0.05), 20, 10), 0.9, "head", lvl=0)
	for k in range(15):
		a = math.radians(-12 + 204 * k / 14)
		long_ = k % 2 == 0
		base = C + Vector((math.cos(a) * 0.17, 0, math.sin(a) * 0.115))
		d = Vector((math.cos(a), 0, math.sin(a) * 0.75)).normalized()
		L = 0.125 if long_ else 0.08   # long and heavy (the coordinator: "Sun rays longer and heavier")
		w = 0.032 if long_ else 0.024
		side = Vector((-d.z, 0, d.x))
		rings = []
		for t, s in ((0.0, 1.0), (0.6, 0.6), (1.0, 0.08)):
			p = base + d * L * t
			rings.append([p + side * w * s * math.cos(q) + Vector((0, 0.016 * s * math.sin(q), 0)) for q in
				[2 * math.pi * i / 6 for i in range(6)]])
		ob = loft("ray", rings)
		fix_out(ob)
		part(ob, 0.85, "head", hard=True)
	part(torus("sun", (0, -0.13, 0.08), 0.03, 0.006, (90, 0, 0), 24, 8), 0.85, "chest", lvl=0)
	for sx in (-1, 1):
		for k in range(3):
			e = box("ep", (-0.07 + k * 0.01, -0.085, -0.012), (0.07 - k * 0.01, 0.085, 0.012), 10, 20)
			part(place(e, (sx * (0.2 + k * 0.034), 0.008, 0.2 - k * 0.05), (0, sx * (8 + k * 10), 0)), 0.9, "chest", hard=True)
			l = box("epline", (-0.072 + k * 0.01, -0.087, -0.003), (0.072 - k * 0.01, 0.087, 0.003), 10, 20)
			part(place(l, (sx * (0.2 + k * 0.034), 0.008, 0.188 - k * 0.05), (0, sx * (8 + k * 10), 0)), 0.8, "chest", lvl=0)


def karst_officer():
	"""A Karst patrol officer: the same black foundry people, heavier still: a tall square furnace-door helm with the
	Karst vertical sight slot and a heavy brow, a square collar; maroon square pauldrons stacked three high either side;
	a plate cuirass with ember seams; one tall stack rising behind the head."""
	COLS.update(KARST)
	body(1.14, 0.4)
	part(loft("collar", [sring(0, 0.015, z, rx, ry, 40, 7.0) for z, rx, ry in
		((0.19, 0.17, 0.14), (0.27, 0.15, 0.13), (0.31, 0.14, 0.124))]), 0.75, "chest", hard=True)
	part(box("tall", (-0.098, -0.118, 0.3), (0.098, 0.11, 0.62), 9, 28), 0.66, "head", hard=True)
	part(box("brow", (-0.104, -0.128, 0.43), (0.104, -0.09, 0.462), 8, 20), 0.82, "head", hard=True)
	part(box("slotrim", (-0.016, -0.126, 0.33), (0.016, -0.112, 0.425), 8, 16), 0.08, "head", hard=True)
	part(box("sight", (-0.007, -0.129, 0.338), (0.007, -0.121, 0.418), 8, 16), 0.7, "head", glow=0.8, lvl=0)
	for i, z in enumerate((0.32, 0.345, 0.37, 0.395)):
		for sx in (-1, 1):
			part(box("bar%d" % i, (sx * 0.03 - 0.03, -0.126, z - 0.004), (sx * 0.03 + 0.03, -0.114, z + 0.004), 8, 12), 0.12,
				"head", lvl=0)
	part(box("anvil", (-0.112, -0.128, 0.6), (0.112, 0.12, 0.64), 10, 28), 0.8, "head", hard=True)
	for sx in (-1, 1):
		for k in range(3):
			sl = box("pauld", (-0.08, -0.1, -0.022), (0.08, 0.1, 0.022), 10, 20)
			place(sl, (sx * (0.22 + k * 0.032), 0.008, 0.2 - k * 0.055), (0, sx * (6 + k * 10), 0))
			part(sl, 0.7 - k * 0.06, "chest", hard=True)
	part(box("cuir", (-0.15, -0.135, -0.08), (0.15, -0.09, 0.18), 6, 24), 0.62, "chest", hard=True)
	for z in (0.03, 0.11):
		part(box("ember", (-0.13, -0.141, z - 0.004), (0.13, -0.13, z + 0.004), 8, 16), 0.9, "chest", glow=0.5, lvl=0)
	part(box("stack", (-0.03, 0.12, 0.1), (0.03, 0.18, 0.82), 6, 16), 0.58, "chest", hard=True)
	part(box("stackband", (-0.036, 0.114, 0.76), (0.036, 0.186, 0.78), 6, 16), 0.9, "chest", glow=0.6, lvl=0)


BUSTS = {"pirate": pirate, "karst": karst, "karst_officer": karst_officer, "ossuren": ossuren,
	"ossuren_officer": ossuren_officer, "vael": vael, "vael_officer": vael_officer, "nacre": nacre,
	"nacre_officer": nacre_officer, "keeper": keeper, "corith": corith}

# Pose renders: each figure's gesture (arm(...) for the raised hand, props) and the idle arm hanging.
GLOVE = {"pirate": (0.22, 0.15, 0.1), "karst": (0.15, 0.14, 0.14), "karst_officer": (0.3, 0.04, 0.07),
	"ossuren": (0.62, 0.5, 0.42), "ossuren_officer": BONE, "vael": CERAM, "vael_officer": CERAM, "nacre": (0.66, 0.56, 0.7),
	"nacre_officer": PEARL, "keeper": (0.72, 0.62, 0.55), "corith": GOLD}


def rest(sx, col=None):
	elbow = Vector((sx * 0.2 * BODY_W, 0.01, -0.13))
	part(tube("forearm", [elbow, elbow + Vector((sx * 0.01, -0.03, -0.25))], 0.036, 12), 0.4, lvl=1, col=col)


def pose(name):
	g = GLOVE.get(name)
	if name == "pirate":  # points at you
		arm(-1, (-0.08, -0.27, 0.1), (0, 0, -1), 1.0, True, g, hd=(0.15, -1, 0.1))
		rest(1)
	elif name == "karst":  # a heavy fist raised: a deal struck
		arm(-1, (-0.12, -0.22, 0.08), (1, 0, 0), 1.0, False, g)
		rest(1)
	elif name == "karst_officer":  # a short rod held across, ready
		arm(-1, (-0.08, -0.24, -0.02), (1, 0, 0), 0.85, False, g)
		part(tube("rod", [Vector((-0.2, -0.3, -0.02)), Vector((0.12, -0.3, 0.02))], 0.012, 8), 0.4, lvl=0)
		rest(1)
	elif name == "ossuren":  # an open hand held up, palm up, offering
		arm(-1, (-0.1, -0.24, 0.02), (0, 0, 1), 0.25, False, g, hd=(0.2, -1, 0.15))
		rest(1)
	elif name == "ossuren_officer":  # a spear held upright
		arm(-1, (-0.2, -0.17, 0.03), (1, 0, 0), 0.85, False, g)
		part(tube("pole", [Vector((-0.17, -0.21, -0.35)), Vector((-0.17, -0.21, 0.85))], 0.011, 8), 0.4, lvl=0)
		part(loft("tip", [sring(-0.17, -0.21, z, r, r * 0.4, 8, 2.0) for z, r in ((0.84, 0.012), (0.9, 0.026), (1.0, 0.002))]),
			0.8, lvl=0)
		rest(1)
	elif name == "vael":  # a glass drop held up on the palm
		arm(1, (0.07, -0.23, 0.04), (0, 0, 1), 0.35, False, g, hd=(-0.2, -1, 0.15))
		part(loft("drop", [sring(0.075, -0.275, z, r, r, 16) for z, r in ((0.065, 0.002), (0.075, 0.02), (0.1, 0.024),
			(0.13, 0.012), (0.155, 0.001))]), 0.8, lvl=1)
		rest(-1)
	elif name == "vael_officer":  # palm out: halt
		arm(-1, (-0.15, -0.23, 0.12), (0, -1, 0), 0.0, False, g, hd=(0, -0.1, 1))
		rest(1)
	elif name == "nacre":  # a pearl on an open palm
		arm(1, (0.11, -0.24, 0.03), (0, 0, 1), 0.25, False, g, hd=(-0.2, -1, 0.15))
		part(ellipsoid("pearl", (0.115, -0.295, 0.075), (0.026, 0.026, 0.026), 14, 10), 0.9, lvl=0, col=PEARL)
		rest(-1)
	elif name == "nacre_officer":  # points
		arm(-1, (-0.15, -0.28, 0.12), (0, 0, -1), 1.0, True, g, hd=(-0.1, -1, 0.1))
		rest(1)
	elif name == "keeper":  # holds up a toll seal
		arm(-1, (-0.09, -0.2, 0.15), (0, -1, 0.4), 0.55, False, g, hd=(0, -0.3, 1))
		s = loft("seal", [sring(0, 0, z, 0.04, 0.04, 8) for z in (-0.005, 0.005)])
		part(place(s, (-0.09, -0.245, 0.235), (80, 0, 22.5)), 0.8, hard=True, col=BRONZE)
		rest(1)
	elif name == "corith":  # a hand held out flat, palm down: a command
		arm(-1, (-0.16, -0.27, 0.02), (0, 0, -1), 0.1, False, g, hd=(0.1, -1, 0))
		rest(1)


def pose_render(name, out):
	"""The posed half figure in its material colours, even studio light, plain ground: a three-quarter and a front."""
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_WORKBENCH"
	sc.display.shading.light = "STUDIO"
	sc.display.shading.color_type = "VERTEX"
	sc.display.shading.show_cavity = True
	sc.display.shading.cavity_type = "WORLD"
	sc.render.resolution_x = 720
	sc.render.resolution_y = 900
	sc.render.film_transparent = False
	world = sc.world or bpy.data.worlds.new("w")
	sc.world = world
	world.color = (0.42, 0.42, 0.42)
	sc.view_settings.view_transform = "Standard"
	cam_d = bpy.data.cameras.new("c")
	cam_d.type = "ORTHO"
	cam_d.ortho_scale = 1.34
	cam = bpy.data.objects.new("c", cam_d)
	sc.collection.objects.link(cam)
	sc.camera = cam
	mid = Vector((0, 0, 0.44))
	for tag, yaw, pitch in (("three", -30, 6), ("front", 0, 4)):
		d = Vector((math.sin(math.radians(yaw)) * math.cos(math.radians(pitch)), -math.cos(math.radians(yaw)) * math.cos(math.radians(pitch)),
			math.sin(math.radians(pitch))))
		cam.location = mid + d * 3.0
		cam.rotation_euler = (d * -1).to_track_quat("-Z", "Y").to_euler()
		sc.render.filepath = os.path.join(out, "%s_pose_%s.png" % (name, tag))
		bpy.ops.render.render(write_still=True)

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


def join(name, budget=BUDGET):
	"""Joins the parts into one mesh: the vertex colour from each part's value and glow, the bone weights."""
	col_name = "Col"
	for ob, value, glow, bone in PARTS:
		me = ob.data
		ca = me.color_attributes.new(col_name, "FLOAT_COLOR", "CORNER")
		shade = me.color_attributes.get("Shade")  # (a part brought in with its own shading: its values times value)
		if PROJ: # (which generated part each face is, for shade_bake: 1 the head, 2 the body, 0 the rest)
			tag = (1 if ob.name.startswith("gen_head") else 2) if ob.name in PROJ else 0
			sa = me.attributes.new("src", "INT", "FACE")
			sa.data.foreach_set("value", [tag] * len(me.polygons))
		for i, d in enumerate(ca.data):
			v = value * shade.data[i].color[0] if shade else value
			d.color = (v, v, v, glow)
		if POSE:
			pc = me.color_attributes.new("Paint", "FLOAT_COLOR", "CORNER")
			c = PAINT.get(ob.name, (value, value, value))
			for d in pc.data:
				d.color = (c[0], c[1], c[2], 1.0)
		for b, _, _, _ in BONES:
			ob.vertex_groups.new(name=b)
		for v in me.vertices:
			w = bone(ob.matrix_world @ v.co) if callable(bone) else {bone: 1.0}
			for b, x in w.items():
				if x > 0:
					ob.vertex_groups[b].add([v.index], x, "REPLACE")
	bad_all = 0
	if "--tris" in sys.argv:
		for ob, *_ in PARTS:
			print("PART %s %d" % (ob.name, sum(len(p.vertices) - 2 for p in ob.data.polygons)))
	for ob, *_ in PARTS:
		bad, total = inside_out(ob)
		bad_all += bad
		if bad:
			print("INSIDE-OUT %s %d of %d" % (ob.name, bad, total))
	for o in bpy.context.selected_objects:
		o.select_set(False)
	for ob, *_ in PARTS:
		ob.select_set(True)
	# fine details (rings, ribs, seams, lips, slits, eye lines) are kept out of the budget's decimation, which takes
	# the smallest edges first and gave the rings corners: the rest is joined and reduced, then they are added
	fine = [ob for ob, *_ in PARTS if ob.name.split(".")[0] in FINE | FINE_FOR.get(name, set())]
	rest = [ob for ob, *_ in PARTS if ob not in fine]
	tri = lambda obs: sum(len(p.vertices) - 2 for o in obs for p in o.data.polygons)
	keep = tri(fine)
	for o in fine:
		o.select_set(False)
	bpy.context.view_layer.objects.active = rest[0]
	bpy.ops.object.join()
	body = bpy.context.view_layer.objects.active
	tris = tri([body])
	print("TRIS before budget %d + fine %d (budget %d)" % (tris, keep, budget))
	if tris + keep > budget and not POSE:
		m = body.modifiers.new("d", "DECIMATE")
		m.ratio = max(0.2, (budget - keep) / tris)
		bpy.ops.object.modifier_apply(modifier="d")
	if fine:
		for o in fine:
			o.select_set(True)
		body.select_set(True)
		bpy.context.view_layer.objects.active = body
		bpy.ops.object.join()
	body.name = name + "_bust"
	body.data.name = name + "_bust"
	bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
	print("INSIDE-OUT faces in all parts: %d" % bad_all)
	return body


def join_glass(body):
	"""Joins the glass parts onto the baked bust: value in red and green, blue 0 (the shader's glass mark), weights."""
	for ob, value, glow, bone in GLASSES:
		me = ob.data
		ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
		for d in ca.data:
			d.color = (value, value, 0.0, glow)
		for b, _, _, _ in BONES:
			ob.vertex_groups.new(name=b)
		for v in me.vertices:
			w = bone(ob.matrix_world @ v.co) if callable(bone) else {bone: 1.0}
			for b, x in w.items():
				if x > 0:
					ob.vertex_groups[b].add([v.index], x, "REPLACE")
		bad, total = inside_out(ob)
		if bad:
			print("INSIDE-OUT %s %d of %d" % (ob.name, bad, total))
		bpy.ops.object.select_all(action="DESELECT")
		bpy.context.view_layer.objects.active = ob
		ob.select_set(True)
		bpy.ops.object.shade_smooth()
	bpy.ops.object.select_all(action="DESELECT")
	for ob, *_ in GLASSES:
		ob.select_set(True)
	body.select_set(True)
	bpy.context.view_layer.objects.active = body
	bpy.ops.object.join()
	me = body.data
	me.color_attributes.active_color = me.color_attributes["Col"]
	me.color_attributes.render_color_index = list(me.color_attributes).index(me.color_attributes["Col"])
	print("GLASS joined, triangles now %d" % sum(len(p.vertices) - 2 for p in me.polygons))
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
	low = 0.72 if PROJ else 0.35  # (the pictures carry most of their own shadows)
	c[:, :3] *= (low + (1.0 - low) * occ)[:, None]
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
	GLASSES.clear()
	PROJ.clear()
	PAINT.clear()
	COLS.clear()
	bpy.context.scene.render.fps = FPS
	BUSTS[name]()
	if POSE:
		PARTS.extend(GLASSES)
		pose(name)
		body = join(name)
		me = body.data
		me.color_attributes.active_color = me.color_attributes["Paint"]
		me.color_attributes.render_color_index = list(me.color_attributes).index(me.color_attributes["Paint"])
		os.makedirs(POSE, exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "pose", name + "_pose.blend"))
		pose_render(name, POSE)
		print("POSED", name)
		return
	body = join(name, (GEN_BUDGETS if not HAND_HEADS and name in GEN_BUDGETS and os.path.isfile(os.path.join(ART, "gen", "cast", name, "gen_head.glb")) else BUDGETS).get(name, BUDGET) - sum(sum(len(p.vertices) - 2 for p in g[0].data.polygons) for g in GLASSES))
	tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
	print("BUST %s triangles %d" % (name, tris))
	for g in GLASSES:  # (glass stays out of the bake: it would shade everything under it)
		g[0].hide_render = True
	bake_ao(body)
	for g in GLASSES:
		g[0].hide_render = False
	if GLASSES:
		body = join_glass(body)
	if PROJ:
		shade_bake(body, name)
		point_colours(body)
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
