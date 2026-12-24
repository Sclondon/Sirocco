"""Generated parts of a speaker's bust made ready for tools/build_busts.py: the head (from its own picture) and the body
(from the full figure's turnaround), each the local Hunyuan3D raw shape, placed in bust units (Z up, front -Y),
reduced to its share of the budget, nothing else changed; and, beside each, how the part's own picture views fall on
it (build_busts projects the cleaned views, tools/clean_views.py, onto the bust as its shading texture).

The coordinator, 2026-12-23: the Vael heads generated from new pictures without the glass, the generator's shape kept
untouched (smoothing noise, mirroring the better half, cleaning holes allowed); then "Drop the hand-made shoulders"
(the trader's whole tall collar standing on the generated figure's robe and mantle, the officer's stand-up collar and
jacket on the generated figure's coat with its shoulder armour) and "Shading for the hologram from the PICTURE".

blender -b --factory-startup -P tools/fit_gen_head.py -- <who>        (who: vael, vael_officer)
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
# shade (the cleaned views), place: two picture rows given bust heights ("rows") or one row and metres a pixel
# ("row", "mpp"); faces: its share of the budget; smooth: passes of light smoothing (the generator's fine noise);
# cut: drop faces above "above" (bust z; within "core" of the middle only, if given) and below "below".
# Rows and widths read off the pictures (Claude's): see each line.
PARTS = {
	"vael": {
		# the head: hood top (row 24) at 0.505, the collar's foot (840) at 0.215, as the hand-made head; the
		# scrollwork band kept: it is the mantle's top
		"head": {"src": HY + "/vael_seeds/s7/shape.glb", "pics": HY + "/vael/views", "shade": CAST + "/shade_head",
			"rows": ((24, 0.505), (840, 0.215)), "faces": 11000, "smooth": 1, "line": 365},
		# the robe and mantle: its scroll band (300 px across in the turnaround) as wide as the head's (0.32 m), the
		# band's foot (row 470) at the head band's foot; its own head, collar and glass (over row 430) go
		"body": {"src": CAST + "/whole/shape.glb", "pics": CAST + "/whole", "shade": CAST + "/shade_body",
			"row": (470, None), "mpp": 0.00107, "faces": 3000, "smooth": 1, "above_row": 430, "below": -0.06},
	},
	"vael_officer": {
		# the helm, neck, stand-up collar and the jacket's top: helm top (24) at 0.57, the face plate's chin (830) at 0.3
		"head": {"src": HY + "/vael_officer_seeds/s7/shape.glb", "pics": HY + "/vael_officer/views",
			"shade": CAST + "/shade_head", "rows": ((24, 0.57), (830, 0.3)), "faces": 11000, "smooth": 0, "line": 435},
		# the coat and shoulder armour: the turnaround drawn a little under the helm's scale (170 px for the head's 0.214 m
		# would make shoulders 3.8 helms wide; at 0.00105 m a px they are 3.1, as drawn with the pauldrons); the coat's
		# shoulder line (row 370) at the jacket's (head row 1000); its helm, glass, ring, neck and collar go (over row
		# 300 anywhere, so the pauldrons keep their tops, over row 380 within 0.14 of the middle)
		"body": {"src": CAST + "/whole/shape.glb", "pics": CAST + "/whole", "shade": CAST + "/shade_body",
			"row": (370, ("head", 1000)), "mpp": 0.00105, "faces": 3500, "smooth": 0, "above_row": 300,
			"core_row": (380, 0.14), "below": -0.06},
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
			"c0": float(cm), "c1": float(sg * s / k), "r0": float(b[1] + (hi[2] - z0 + az / k) * s), "r1": float(-s / k)})
	# cuts
	bm = bmesh.new()
	bm.from_mesh(me)
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
	drop = set()
	for f in bm.faces:
		c = f.calc_center_median()
		if "below" in spec and c.z < spec["below"]:
			drop.add(f)
		if "above_row" in spec and c.z > at_row(spec["above_row"]):
			drop.add(f)
		if "core_row" in spec and c.z > at_row(spec["core_row"][0]) and abs(c.x) < spec["core_row"][1]:
			drop.add(f)
	bmesh.ops.delete(bm, geom=list(drop), context="FACES")
	# loose bits the cuts leave (a hand, a strap's end): all but the big pieces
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
	print("FIT", name, "faces", len(me.polygons), "z", round(min(zs), 3), round(max(zs), 3), "dropped", len(drop), "bits", len(bits))
	out = os.path.join(ROOT, CAST, "gen_%s.glb" % name)
	bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=False, export_materials="NONE")
	info = {"views": views}
	if "line" in spec:
		info["line"] = round(at_row(spec["line"]), 4)
	with open(out.replace(".glb", ".json"), "w") as fh:
		json.dump(info, fh, indent=1)
	return {"foot": min(zs), "at": at_row}


done = {}
for name in ("head", "body"):
	done[name] = fit(name, PARTS[name], done)
print("FIT done")
