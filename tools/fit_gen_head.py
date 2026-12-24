"""A head generated from its concept picture (the local Hunyuan3D shape and paint, art/busts/gen/hy/<who>_seeds/<seed>/
painted.glb) made ready for tools/build_busts.py: placed in bust units (Z up, front -Y) by heights read off the
picture, what the figure brings itself cut away (the trader's scrollwork band, the officer's jacket below the stand-up
collar), reduced, and its painted lightness kept as vertex colours ("Shade", which build_busts' brought() multiplies
into the part's value), with the picture's drawn outlines and painted highlights taken out of the paint first.

The coordinator, 2026-12-23: the Vael heads from new pictures without the glass, run through the local generator at
full quality, the generator's face kept as it comes (smoothing noise, mirroring the better half, cleaning holes,
outlines and highlights out of the paint are allowed; no re-modelling by hand), then the hand-made glass, ribs and
rings round them (tools/build_busts.py).

blender -b --factory-startup -P tools/fit_gen_head.py -- <who> [seed]      (who: vael, vael_officer)
-> art/busts/gen/cast/<who>/gen_head.glb
"""
import bpy, bmesh, json, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
WHO = args[0] if args else "vael"
SEED = args[1] if len(args) > 1 else "s7"
SRC = os.path.join(ROOT, "art", "busts", "gen", "hy", WHO + "_seeds", SEED, "painted.glb")
OUT = os.path.join(ROOT, "art", "busts", "gen", "cast", WHO, "gen_head.glb")

# Heights read off each head's cropped front view (art/busts/gen/hy/<who>/views/front.png, pixel rows): the generated
# shape spans the crop's figure top to bottom as -1..1 (the generator's bounds), so a row maps to a shape height, and
# two rows given bust heights set scale and place. top, bottom: the figure's first and last rows; a, b: (row, bust z);
# line: the row of the glowing line (eyes, visor), written beside the head for build_busts; cut_px: drop below.
FIT = {
	# trader: hood top -> 0.505 (the hand-made cap's), the collar's foot (band top) -> 0.215 (on the mantle's trim);
	# the blue scrollwork band under the collar goes (it joins the figure's mantle)
	"vael": {"top": 24, "bottom": 1119, "a": (24, 0.505), "b": (840, 0.215), "line": 365, "band": 800, "faces": 14000},
	# officer: helm top -> 0.57, the face plate's chin -> 0.3 (the hand-made helm's); the jacket below the stand-up
	# collar goes
	"vael_officer": {"top": 24, "bottom": 1121, "a": (24, 0.57), "b": (830, 0.3), "line": 435, "cut_px": 1000,
		"faces": 16000, "smooth": 0},
}[WHO]
OUTLINE = 7  # px (of 2048) a grey closing takes out: the picture's drawn outlines and engraved lines


def norm_z(px):
	return 1.0 - 2.0 * (px - FIT["top"]) / (FIT["bottom"] - FIT["top"])


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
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
me = ob.data
zs = np.array([v.co.z for v in me.vertices])
z0, z1 = zs.min(), zs.max()
# the generator's bounds are -1..1 of the figure's height; map sheet heights through them
za, zb = norm_z(FIT["a"][0]), norm_z(FIT["b"][0])
za = z0 + (za + 1.0) * 0.5 * (z1 - z0)
zb = z0 + (zb + 1.0) * 0.5 * (z1 - z0)
k = (FIT["a"][1] - FIT["b"][1]) / (za - zb)
xs = np.array([v.co.x for v in me.vertices])
ys = np.array([v.co.y for v in me.vertices])
cx, cy = (xs.min() + xs.max()) * 0.5, (ys.min() + ys.max()) * 0.5
for v in me.vertices:
	v.co = Vector(((v.co.x - cx) * k, (v.co.y - cy) * k, FIT["a"][1] + (v.co.z - za) * k))
print("FIT scale", round(k, 4))


def at(row):
	"""The bust height of a row of the crop."""
	return FIT["a"][1] + (z0 + (norm_z(row) + 1.0) * 0.5 * (z1 - z0) - za) * k


LINE_Z = at(FIT["line"])
print("FIT line z", round(LINE_Z, 4))

# the paint: outlines and highlights out (a grey closing, then a median), then sampled per corner into "Shade"
mat = me.materials[0]
bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
tex = bsdf.inputs["Base Color"].links[0].from_node.image  # (the painter's colour map)
w, h = tex.size
px = np.array(tex.pixels[:], dtype=np.float32).reshape(h, w, 4)[..., :3]
lum = px @ np.array([0.3, 0.59, 0.11], np.float32)


def grey_close(a, r):
	from numpy.lib.stride_tricks import sliding_window_view as win
	p = np.pad(a, r, mode="edge")
	d = win(p, (2 * r + 1, 2 * r + 1)).max(axis=(2, 3))
	p = np.pad(d, r, mode="edge")
	return win(p, (2 * r + 1, 2 * r + 1)).min(axis=(2, 3))


def median(a, r):
	from numpy.lib.stride_tricks import sliding_window_view as win
	p = np.pad(a, r, mode="edge")
	return np.median(win(p, (2 * r + 1, 2 * r + 1))[::1, ::1].reshape(a.shape[0], a.shape[1], -1), axis=2)


small = lum[::2, ::2]  # (1024: the vertex colours never hold more)
clean = median(grey_close(small, OUTLINE // 2 + 1), 2)
hsv_blue = (px[::2, ::2, 2] - px[::2, ::2, 0]) > 0.08  # the blue cloth (hood, band) against the pale ceramic
sh = me.color_attributes.new("Shade", "FLOAT_COLOR", "CORNER")
uvl = me.uv_layers.active.data  # (after adding the colours: adding one moves the mesh's layers, and an older reference reads garbage)
blue_face = []
for poly in me.polygons:
	b = 0
	for li in poly.loop_indices:
		u, vv = uvl[li].uv
		x = min(max(int(u * clean.shape[1]), 0), clean.shape[1] - 1)
		y = min(max(int(vv * clean.shape[0]), 0), clean.shape[0] - 1)  # (Blender's pixel rows run from the bottom, as v)
		val = float(clean[y, x])
		sh.data[li].color = (val, val, val, 1.0)
		b += int(hsv_blue[y, x])
	blue_face.append(b * 2 > len(poly.loop_indices))

# what the figure brings itself goes
bm = bmesh.new()
bm.from_mesh(me)
bm.faces.ensure_lookup_table()
blue_face = {f: blue_face[f.index] for f in bm.faces}  # (kept by face through the weld)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-4)  # (the painter splits points along its UV seams)
bm.faces.ensure_lookup_table()
drop = []
if FIT.get("band"):
	collar_foot = at(FIT["band"])  # (just over the band's top)
	for f in bm.faces:
		if blue_face[f] and f.calc_center_median().z < collar_foot:
			drop.append(f)
if "cut_px" in FIT:
	cut = at(FIT["cut_px"])
	for f in bm.faces:
		if f.calc_center_median().z < cut:
			drop.append(f)
bmesh.ops.delete(bm, geom=list(set(drop)), context="FACES")
# loose bits left by the cut
islands = []
seen = set()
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
print("FIT islands", [len(i) for i in islands[:12]], len(islands))
small_bits = [f for isl in islands[1:] if len(isl) < len(islands[0]) * 0.05 for f in isl]
bmesh.ops.delete(bm, geom=small_bits, context="FACES")
bm.to_mesh(me)
bm.free()
print("FIT dropped", len(set(drop)), "faces; bits", len(small_bits))
# reduced to the budget (the shade rides on the corners)
dec = ob.modifiers.new("dec", "DECIMATE")
dec.ratio = min(1.0, FIT["faces"] / max(len(me.polygons), 1))
bpy.ops.object.modifier_apply(modifier="dec")
if FIT.get("smooth", 2):  # (the generator's fine noise; not on the officer's crisp panels)
	sm = ob.modifiers.new("sm", "SMOOTH")
	sm.factor, sm.iterations = 0.3, FIT.get("smooth", 2)
	bpy.ops.object.modifier_apply(modifier="sm")
me.materials.clear()
ob.name = me.name = "gen_head"
zs = [v.co.z for v in me.vertices]
print("FIT faces", len(me.polygons), "z", round(min(zs), 3), round(max(zs), 3))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False, export_materials="NONE",
	export_vertex_color="ACTIVE", export_all_vertex_colors=False)
with open(OUT.replace(".glb", ".json"), "w") as fh:
	json.dump({"line": round(LINE_Z, 4), "seed": SEED, "scale": round(k, 5)}, fh)
print("FIT wrote", OUT)
