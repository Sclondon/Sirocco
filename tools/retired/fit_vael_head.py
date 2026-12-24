# Fits the Vael trader's face and cap for the bust (2026-12-23). The coordinator: the hand-made face was crude; "use
# the local picture-to-3D tool on a crop of the existing sheet's face and cap (no new pictures), and fit that". The
# crop (front, side, its mirror) of art/concept/characters/turn/vael_turn.jpg went through ai3d parts.py into
# art/busts/gen/cast/vael_face/whole/painted.glb. This keeps the face (the oval up to the brow) (the
# generator fused the glass and collar behind into a block, so the rest is cut away), sets it where the bust's head is (chin 0.283, the model's cap top on 0.529, nose tip at y -0.09; it prints where the eye groove lands, for the glowing line),
# reduces it, and stores the painted lightness per corner as "Shade", so the engraving and the shading of the face
# come with it into the bust's vertex colours. Writes art/busts/vael_head.glb, read by build_busts.py's vael().
# blender -b --factory-startup -P tools/fit_vael_head.py
import bpy, bmesh, os
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art", "busts", "gen", "cast", "vael_face", "whole", "painted.glb")
OUT = os.path.join(ROOT, "art", "busts", "vael_head.glb")
CHIN, K, FRONT = 0.283, 0.2039, -0.09
FACES = 2400

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
ob.data.transform(ob.matrix_world)
ob.matrix_world.identity()
me = ob.data
img = None
for m in me.materials:
	for n in m.node_tree.nodes if m and m.use_nodes else []:
		if n.type == "TEX_IMAGE" and n.image:
			img = img or n.image
assert img, "no painted texture"
W, H = img.size
px = list(img.pixels[:])


def lum(u, v):
	x = min(W - 1, max(0, int(u * W)))
	y = min(H - 1, max(0, int(v * H)))
	i = (y * W + x) * 4
	return 0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2]


# lightness per corner from the paint, before any cutting (corners keep their order through the bmesh delete)
sh = me.color_attributes.new("Shade", "FLOAT_COLOR", "CORNER")
uv = me.uv_layers.active.data
for i, l in enumerate(me.loops):
	u, v = uv[i].uv
	s = lum(u, v)
	sh.data[i].color = (s, s, s, 1.0)
uv = me.uv_layers.active.data  # (adding the layer moved the mesh data: read the uvs again)
# keep the head: inside an ellipsoid round the face and cap (in the generator's units: Y up, face to +Z)
vs = [v.co for v in me.vertices]
lo = Vector((min(c.x for c in vs), min(c.y for c in vs), min(c.z for c in vs)))
hi = Vector((max(c.x for c in vs), max(c.y for c in vs), max(c.z for c in vs)))
print("RAW", tuple(round(a, 3) for a in lo), tuple(round(a, 3) for a in hi))
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
# keep the face: the front shell (the importer gives Z up, front -Y) within an oval round
# the face, above the chin (measured off a depth map of the model: face centre x 0.15, nose tip z -0.4, chin z -0.62).
# The bust's own round cap closes it behind.
CX, CZ, RX, RZ, CHIN_G, SHELL = 0.15, -0.12, 0.31, 0.52, -0.62, -0.42
def inside(c):
	return c.y < SHELL and c.z > CHIN_G and ((c.x - CX) / RX) ** 2 + ((c.z - CZ) / RZ) ** 2 < 1.0
bm = bmesh.new()
bm.from_mesh(me)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(inside(v.co) for v in f.verts)], context="FACES")
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)  # one winding, outward (toward the front)
if sum(f.normal.y for f in bm.faces) > 0:
	bmesh.ops.reverse_faces(bm, faces=bm.faces)
for _ in range(3):  # the ragged cut edge folds back on itself here and there: drop faces turned away from the front
	bm.normal_update()
	bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.y > 0.1], context="FACES")
	bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
bm.to_mesh(me)
bm.free()
vs = [v.co for v in me.vertices]
lo = Vector((min(c.x for c in vs), min(c.y for c in vs), min(c.z for c in vs)))
hi = Vector((max(c.x for c in vs), max(c.y for c in vs), max(c.z for c in vs)))
print("FACE", len(me.polygons), tuple(round(a, 3) for a in lo), tuple(round(a, 3) for a in hi))
# place: chin at CHIN, scale K, the nose tip at FRONT
# the eye line: the deepest groove down the middle between z -0.25 and 0.1 (above, the brow runs back to the cap)
bins = {}
for c in vs:
	if abs(c.x - CX) < 0.12 and -0.25 < c.z < 0.1:
		b = round(c.z / 0.02)
		bins[b] = min(bins.get(b, 9.0), c.y)
eye_g = max(bins, key=lambda b: bins[b]) * 0.02
k = K  # chin to the cap's top (z 0.587 on the model) fitted to 0.283-0.529 as measured off the sheet
print("EYE at", round((eye_g - CHIN_G) * k + CHIN, 4))
for v in me.vertices:
	v.co = Vector(((v.co.x - CX) * k, (v.co.y - lo.y) * k + FRONT, (v.co.z - CHIN_G) * k + CHIN))
# lightness relative to the face's bright ceramic, so the bust's value sets the tone and the paint adds the modelling
sh = me.color_attributes["Shade"]
ls = sorted(d.color[0] for d in sh.data)
top = ls[int(len(ls) * 0.9)] if ls else 1.0
for d in sh.data:
	s = min(1.0, d.color[0] / top)
	d.color = (s, s, s, 1.0)
for a in [a.name for a in me.color_attributes if a.name != "Shade"]:
	me.color_attributes.remove(me.color_attributes[a])
me.color_attributes.active_color = me.color_attributes["Shade"]  # (the exporter writes only the active one)
me.color_attributes.render_color_index = me.color_attributes.active_color_index
dec = ob.modifiers.new("dec", "DECIMATE")
dec.ratio = min(1.0, FACES / max(1, len(me.polygons)))
bpy.ops.object.modifier_apply(modifier="dec")
me.materials.clear()
ob.name = me.name = "face"
for o in list(bpy.context.scene.objects):
	if o != ob:
		bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False, export_vertex_color="ACTIVE",
	export_all_vertex_colors=True, export_materials="NONE")
print("WROTE", OUT, len(me.polygons), "faces, scale", round(k, 4))
