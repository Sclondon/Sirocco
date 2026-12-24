"""Generated parts of a speaker's bust made ready for tools/build_busts.py: the head (from its own picture) and the body
(from the full figure's turnaround), each the local Hunyuan3D raw shape, placed in bust units (Z up, front -Y),
reduced to its share of the budget, nothing else changed; and, beside each, how the part's own picture views fall on
it (build_busts projects the cleaned views, tools/clean_views.py, onto the bust as its shading texture).

The coordinator, 2026-12-23: the Vael heads generated from new pictures without the glass, the generator's shape kept
untouched (smoothing noise, mirroring the better half, cleaning holes allowed); then "Drop the hand-made shoulders"
(the trader's whole tall collar standing on the generated figure's robe and mantle, the officer's stand-up collar and
jacket on the generated figure's coat with its shoulder armour) and "Shading for the hologram from the PICTURE".

blender -b --factory-startup -P tools/fit_gen_head.py -- <who>        (who: a row of PARTS)
(run tools/speaker.sh <who>: it cleans the views with each part's `clean` options first, then this, build_busts and the import)
-> art/busts/gen/cast/<who>/gen_head.glb, gen_body.glb, and a .json beside each:
   {"views": [{"img", "cam" (the way the view looks), "axis" (0 x, 1 y), "c0", "c1", "r0", "r1"}], "line": z}
   a bust point (x, y, z) falls on the view's picture at col = c0 + c1 * p[axis], row = r0 + r1 * z.
"""
import bpy, bmesh, json, os, sys
import numpy as np
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
WHO = args[0] if args else "vael"
CAST = os.path.join("art", "busts", "gen", "cast", WHO)
HY = os.path.join("art", "busts", "gen", "hy")

# Each part: src (the raw generated shape), pics (the views it was made from: their figure's box sets the mapping),
# shade (the cleaned views: clean = tools/clean_views.py's options for them), place: two picture rows given bust heights
# ("rows") or one row and metres a pixel ("row", "mpp"); faces: its share of the budget; smooth: passes of light
# smoothing (the generator's fine noise); trims: cuts along a smooth line, each side cleanly split (never whole faces
# dropped: that left a sawtooth edge): ("above" or "below", row) or (.., (front row, side row, back row)), the
# line running round the figure between those heights, and optionally ("in" or "out", centre y, half width, half depth):
# only within, or only outside, that upright oval; pins: front-view rows of the shape and the picture's row for each, where
# the generator set a feature a little higher or lower than drawn (tools/part_overlay.py draws the one over the other). Rows and widths read off the pictures (Claude's).
PARTS = {
	"vael": {
		# the head: hood top (row 24) at 0.505, 840 at 0.215; its own strip of
		# mantle cut to a clean line round the shoulders, lying over the figure's scroll band
		"head": {"src": HY + "/vael_seeds/s7/shape.glb", "pics": HY + "/vael/views", "shade": CAST + "/shade_head",
			"clean": "--glow=165,215,0.08,0.62,1,0.2,0.45 --tone=195,255,0.2,0.42",
			"rows": ((24, 0.505), (840, 0.215)), "faces": 11000, "smooth": 1, "line": 365,
			"trims": [("below", (1092, 890, 1005))]},
		# the robe and mantle: its collar's foot (row 452) at the head's (1023), cut off along that line
		"body": {"src": CAST + "/whole/shape.glb", "pics": CAST + "/whole", "shade": CAST + "/shade_body",
			"clean": "--own-right --tone=195,255,0.2,0.42",
			"row": (452, ("head", 1023)), "mpp": 0.00115, "faces": 4500, "smooth": 1, "below": -0.06,
			"trims": [("above", (448, 380, 405))]},
	},
	"vael_officer": {
		# the helm, neck and stand-up collar: helm top (24) at 0.57, the face plate's chin (830) at 0.3; its jacket only
		# as far as the collar (the picture ends it in a square block)
		"head": {"src": HY + "/vael_officer_seeds/s7/shape.glb", "pics": HY + "/vael_officer/views",
			"clean": "--glow=180,225,0.08,0.82,1 --tone=200,245,0.16,0.5",
			"shade": CAST + "/shade_head", "rows": ((24, 0.57), (830, 0.3)), "faces": 11000, "smooth": 0, "line": 435,
			"trims": [("below", 950, ("out", 0.02, 0.122, 0.1))]},
		# the coat and shoulder armour: the turnaround drawn a little under the helm's scale (170 px for the head's 0.214 m
		# would make shoulders 3.8 helms wide; at 0.00105 m a px they are 3.1, as drawn with the pauldrons); the coat's
		# shoulder line (row 370) a little under the jacket's (head row 1000), so the collar shows under the helm; its helm goes, and its neck inside the head's collar
		"body": {"src": CAST + "/whole/shape.glb", "pics": CAST + "/whole", "shade": CAST + "/shade_body",
			"clean": "--own-right --tone=200,245,0.16,0.5",
			"row": (370, ("head", 1050)), "mpp": 0.00105, "faces": 4500, "smooth": 0, "below": -0.06,
			"trims": [("above", 312), ("above", 366, ("in", 0.02, 0.09, 0.095))]},
	},
	"karst": {
		# the anvil helm in its slanting maroon collar, the two stacks behind: helm top (24) at 0.55, the rim's foot (741) at
		# 0.19
		"head": {"src": HY + "/karst_seeds/s7/shape.glb", "pics": HY + "/karst/views", "shade": CAST + "/shade_head",
			"clean": "--glow=12,56,0.5,0.85,6 --line=1 --tone=335,14,0.3,0.6",
			"pins": ((28, 36), (130, 134), (170, 169), (750, 746)),
			"rows": ((24, 0.55), (741, 0.19)), "faces": 12500, "smooth": 0},
		# the coat, apron and shoulder slabs under the collar's rim (row 318), which is drawn 0.413 as large here
		"body": {"src": CAST + "/whole/shape.glb", "pics": CAST + "/whole", "shade": CAST + "/shade_body",
			"clean": "--own-right --line=1 --tone=335,14,0.3,0.6",
			"pins": ((250, 266), (350, 366), (500, 510)),
			"row": (318, ("head", 741)), "mpp": 0.00121, "faces": 4500, "smooth": 0, "below": -0.06,
			"trims": [("above", (316, 272, 300))]},
	},
	"nacre": {
		# the face in its shells, with neck, pearl and the first tier of the mantle: as large a face as the Vael trader's
		"head": {"src": HY + "/nacre_seeds/s7/shape.glb", "pics": HY + "/nacre/views", "shade": CAST + "/shade_head",
			"clean": "--line=0.8 --tone=230,320,0.12,0.5",
			"pins": ((24, 24), (460, 455), (652, 633), (807, 784), (914, 875), (963, 942), (1116, 1100)), "rows": ((24, 0.59), (1120, 0.2)), "faces": 13000, "smooth": 1},
		# the mantle's lower tiers, from under the first one's edge (row 455 in front)
		"body": {"src": CAST + "/whole/shape.glb", "pics": CAST + "/whole", "shade": CAST + "/shade_body",
			"clean": "--own-right --line=0.7 --tone=230,320,0.2,0.4",
			"row": (455, ("head", 1112)), "mpp": 0.000913, "faces": 4500, "smooth": 1, "below": -0.06,
			"trims": [("above", (432, 368, 420))]},
	},
	"keeper": {
		# hood, face, neck and stand-up collar, his picture's frame, ring and lens painted out (tools/cut_keeper_head.py):
		# hood top (24) at 0.52, as large a face as the Vael trader's; down to a short
		# yoke lying over the robe's shoulders (it hides where the figure's own frame and hood were cut off them)
		"head": {"src": HY + "/keeper_seeds/s7/shape.glb", "pics": HY + "/keeper/views", "shade": CAST + "/shade_head",
			"clean": "--line=1.3", "rows": ((24, 0.52), (600, 0.31)), "faces": 12000, "smooth": 1,
			"trims": [("below", (846, 812, 780)), ("below", 640, ("out", 0.0, 0.138, 0.13))]},
		# the robe with his chain of office, drawn 0.384 as large: the collar's foot (row 397) at the head's (769)
		"body": {"src": CAST + "/whole/shape.glb", "pics": CAST + "/whole", "shade": CAST + "/shade_body",
			"clean": "--own-right --line=1.3 --gain=0.68",
			"row": (397, ("head", 769)), "mpp": 0.00095, "faces": 4500, "smooth": 1, "below": -0.06,
			"trims": [("above", (400, 397, 392))]},
	},
}[WHO]
CAMS = {"front": (0, -1, 0), "left": (1, 0, 0), "back": (0, 1, 0), "right": (-1, 0, 0)}
AXIS = {"front": (0, 1), "back": (0, -1), "left": (1, 1), "right": (1, -1)}  # (axis across the picture, its sign)


def box(path):
	"""The figure's box in a view picture (alpha over half): left, top, right, bottom."""
	img = bpy.data.images.load(os.path.join(ROOT, path))
	w, h = img.size
	a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1, :, 3] > 0.5  # (rows from the top)
	bpy.data.images.remove(img)
	ys, xs = np.where(a.any(axis=1))[0], np.where(a.any(axis=0))[0]
	return xs.min(), ys.min(), xs.max(), ys.max()


def load(path):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, path))
	obs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
	for o in bpy.context.selected_objects:
		o.select_set(False)
	for o in obs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = obs[0]
	if len(obs) > 1:
		bpy.ops.object.join()
	ob = bpy.context.view_layer.objects.active
	bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	for o in list(bpy.context.scene.objects):
		if o != ob:
			bpy.data.objects.remove(o, do_unlink=True)
	return ob


def line_field(side, zs, oval):
	"""Over 0 where a point is cut away: over ("above") or under a line round the figure at heights zs (front, side,
	back), within or outside an upright oval."""
	sg = 1.0 if side == "above" else -1.0

	def f(p):
		d2 = p.x * p.x + p.y * p.y
		c2 = p.y * p.y / d2 if d2 > 1e-9 else 0.0
		s = sg * (p.z - (zs[1] + (zs[0 if p.y < 0 else 2] - zs[1]) * c2))
		if oval is not None:
			way, cy, rx, ry = oval
			h = (1.0 - ((p.x / rx) ** 2 + ((p.y - cy) / ry) ** 2) ** 0.5) * min(rx, ry)
			s = min(s, h if way == "in" else -h)
		return s
	return f


def trim(bm, field):
	"""Cuts away where field > 0, the faces across the line split along it."""
	s = {v: field(v.co) for v in bm.verts}
	for e in list(bm.edges):
		a, b = e.verts
		sa, sb = s[a], s[b]
		if (sa > 0) != (sb > 0) and min(abs(sa), abs(sb)) > 1e-7:
			_, v = bmesh.utils.edge_split(e, a, sa / (sa - sb))
			s[v] = 0.0
	for f in list(bm.faces):
		on = [v for v in f.verts if abs(s[v]) <= 1e-7]
		if len(on) == 2 and len(f.verts) > 3 and any(s[v] > 1e-7 for v in f.verts) and any(s[v] < -1e-7 for v in f.verts):
			try:
				bmesh.utils.face_split(f, on[0], on[1])
			except ValueError:
				pass
	drop = [f for f in bm.faces if max(s[v] for v in f.verts) > 1e-7]
	bmesh.ops.delete(bm, geom=drop, context="FACES")
	return len(drop)


def fit(name, spec, done):
	ob = load(spec["src"])
	me = ob.data
	co = np.array([v.co[:] for v in me.vertices])
	lo, hi = co.min(axis=0), co.max(axis=0)
	mid = (lo + hi) * 0.5
	fb = box(spec["pics"] + "/front.png")
	s_g = (fb[3] - fb[1]) / (hi[2] - lo[2])  # picture px a generator unit (its height spans the figure's)
	zg = lambda row: hi[2] - (row - fb[1]) / s_g  # a front-view row's height in the generator's units
	if "rows" in spec:
		(ra, za), (rb, zb) = spec["rows"]
		k = (za - zb) / (zg(ra) - zg(rb))
		z0, az = zg(ra), za
	else:
		k = spec["mpp"] * s_g
		row, at = spec["row"]
		if at is None:  # (on the head's foot)
			at = done["head"]["foot"]
		elif isinstance(at, tuple):  # (a row of another part's picture)
			at = done[at[0]]["at"](at[1])
		z0, az = zg(row), at
	to_bust = lambda p: Vector(((p[0] - mid[0]) * k, (p[1] - mid[1]) * k, az + (p[2] - z0) * k))
	for v in me.vertices:
		v.co = to_bust(v.co)
	at_row = lambda row: az + (zg(row) - z0) * k
	print("FIT", name, "scale", round(k, 4), "z", round(at_row(fb[1]), 3), round(at_row(fb[3]), 3))
	# how each view falls on it: col = c0 + c1 * p[axis], row = r0 + r1 * z (bust units)
	views = []
	for v, cam in CAMS.items():
		b = box(spec["pics"] + "/" + v + ".png")
		s = (b[3] - b[1]) / (hi[2] - lo[2])
		ax, sg = AXIS[v]
		cm = (b[0] + b[2]) * 0.5
		# gen a = bust a / k + mid[a]; gen z = (bust z - az) / k + z0
		views.append({"img": spec["shade"] + "/" + v + ".png", "cam": cam, "axis": ax,
			"c0": float(cm), "c1": float(sg * (b[2] - b[0]) / (hi[ax] - lo[ax]) / k), "r0": float(b[1] + (hi[2] - z0 + az / k) * s), "r1": float(-s / k)})
		if "pins" in spec:  # (heights, lowest first, and how many of this view's rows further down the picture is read there)
			pins = sorted(((at_row(a), (b_ - a) * s / s_g) for a, b_ in spec["pins"]))
			views[-1]["pin_z"], views[-1]["pin_d"] = [p[0] for p in pins], [p[1] for p in pins]
	# cuts
	bm = bmesh.new()
	bm.from_mesh(me)
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
	dropped = 0
	if "below" in spec:
		dropped += trim(bm, lambda p: spec["below"] - p.z)
	for side, rows, *oval in spec.get("trims", []):
		zs = [at_row(r) for r in (rows if isinstance(rows, tuple) else (rows, rows, rows))]
		dropped += trim(bm, line_field(side, zs, oval[0] if oval else None))
	# loose bits the cuts leave (a hand, a strap's end): all but the big pieces
	bm.faces.index_update()
	seen, islands = set(), []
	for f in bm.faces:
		if f.index in seen:
			continue
		stack, isl = [f], []
		seen.add(f.index)
		while stack:
			g = stack.pop()
			isl.append(g)
			for e in g.edges:
				for n in e.link_faces:
					if n.index not in seen:
						seen.add(n.index)
						stack.append(n)
		islands.append(isl)
	islands.sort(key=len, reverse=True)
	bits = [f for isl in islands[1:] if len(isl) < len(islands[0]) * 0.02 for f in isl]
	bmesh.ops.delete(bm, geom=bits, context="FACES")
	bm.to_mesh(me)
	bm.free()
	dec = ob.modifiers.new("dec", "DECIMATE")
	dec.ratio = min(1.0, spec["faces"] / max(len(me.polygons), 1))
	bpy.ops.object.modifier_apply(modifier="dec")
	if spec.get("smooth"):
		sm = ob.modifiers.new("sm", "SMOOTH")
		sm.factor, sm.iterations = 0.3, spec["smooth"]
		bpy.ops.object.modifier_apply(modifier="sm")
	me.materials.clear()
	for a in list(me.color_attributes):
		me.color_attributes.remove(a)
	for u in list(me.uv_layers):
		me.uv_layers.remove(u)
	ob.name = me.name = "gen_" + name
	zs = [v.co.z for v in me.vertices]
	print("FIT", name, "faces", len(me.polygons), "z", round(min(zs), 3), round(max(zs), 3), "dropped", dropped, "bits", len(bits))
	out = os.path.join(ROOT, CAST, "gen_%s.glb" % name)
	bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=False, export_materials="NONE")
	info = {"views": views, "mirrored": "--own-right" not in spec["clean"]}
	if "line" in spec:
		info["line"] = round(at_row(spec["line"]), 4)
	with open(out.replace(".glb", ".json"), "w") as fh:
		json.dump(info, fh, indent=1)
	return {"foot": min(zs), "at": at_row}


if "--clean" in args:  # (only prints the cleaning commands' arguments, for tools/speaker.sh)
	for spec in PARTS.values():
		print("CLEANARGS", spec["pics"], spec["shade"], spec["clean"])
	sys.exit()
done = {}
for name in ("head", "body"):
	done[name] = fit(name, PARTS[name], done)
print("FIT done")
