# Cuts the generated Ossuren trader (one fused painted mesh, art/busts/gen/ossuren/whole/painted.glb) into its parts
# so it can be dressed on a body and animated (the coordinator, 2026-12-23: "the rib frame with streamers, hood and mask,
# robe and sleeves, sash"; close the cut edges; a mannequin with proper hands underneath). Each part keeps the paint.
# The gloved mitten hands are dropped (the body's own hands, with fingers, take their place).
# blender -b --factory-startup -P tools/cut_ossuren.py -- [--preview]   -> art/busts/gen/ossuren/parts/parts.blend
# The importer gives Z up, front -Y; the figure stands -1..1 (feet to the frame's top).
import bpy, bmesh, os, sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art", "busts", "gen", "ossuren", "whole", "painted.glb")
OUT = os.path.join(ROOT, "art", "busts", "gen", "ossuren", "parts")
HEAD_C, HEAD_R = Vector((0.0, -0.01, 0.6)), Vector((0.17, 0.18, 0.23))
CHIN_Z = (0.40, 0.58)  # the band round the mask's lower edge where shards are smoothed away
FOLD = 1.75  # radians between two faces past which their edge is a folded shard (smoothed)


def in_head(c):
	d = c - HEAD_C
	return (d.x / HEAD_R.x) ** 2 + (d.y / HEAD_R.y) ** 2 + (d.z / HEAD_R.z) ** 2 < 1.0 and c.z > 0.43


def which(c, col):
	"""The part a face belongs to, by its middle c and its painted colour col (r, g, b)."""
	r, g, b = col
	if in_head(c):
		return "hood"
	if (c.z > 0.42 and (c.y > 0.085 or c.z > 0.8)) or (c.z > 0.12 and abs(c.x) > 0.31 and c.y > 0.04):
		return "frame"  # the arches behind the head, the streamers hanging behind the arms
	if abs(c.x) > 0.36 and c.z < -0.12 and r > g * 1.25:
		return "hand"
	if (-0.13 < c.z < 0.065 and abs(c.x) < 0.2) or (-0.36 < c.z <= -0.13 and abs(c.x) < 0.16 and c.y < -0.08 and r + g + b < 0.75):
		return "sash"  # the band round the waist, its tails hanging in front
	return "robe"


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
src = next(o for o in bpy.context.scene.objects if o.type == "MESH")
src.data.transform(src.matrix_world)
src.matrix_world.identity()
me = src.data
_w = bmesh.new()  # weld the uv seams the importer split (uvs are kept per corner), so cut rims close into loops
_w.from_mesh(me)
bmesh.ops.remove_doubles(_w, verts=_w.verts, dist=1e-5)
_w.to_mesh(me)
_w.free()
img = next(n.image for m in me.materials for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image
	and any(l.to_socket.name == "Base Color" for l in n.outputs[0].links))
W, H = img.size
px = img.pixels[:]
uv = me.uv_layers.active.data


def colour(p):
	r = g = b = 0.0
	for li in p.loop_indices:
		u, v = uv[li].uv
		i = (min(H - 1, max(0, int(v * H))) * W + min(W - 1, max(0, int(u * W)))) * 4
		r += px[i]; g += px[i + 1]; b += px[i + 2]
	n = len(p.loop_indices)
	return r / n, g / n, b / n


label = [which(p.center, colour(p)) for p in me.polygons]
# edges already open in the generated mesh (its own small holes): only the rims the cut makes are closed
key = lambda e: tuple(sorted((tuple(round(c, 6) for c in e.verts[0].co), tuple(round(c, 6) for c in e.verts[1].co))))
_b = bmesh.new()
_b.from_mesh(me)
OPEN = set(key(e) for e in _b.edges if e.is_boundary or not e.is_manifold)
_b.free()
counts = {}
for k in label:
	counts[k] = counts.get(k, 0) + 1
print("FACES", counts)
for side in (1, -1):  # where the gloved hands are (the body's hands go there)
	cs = [p.center for p, k in zip(me.polygons, label) if k == "hand" and p.center.x * side > 0]
	if cs:
		print("HAND", side, [round(sum(c[i] for c in cs) / len(cs), 3) for i in range(3)], "z", round(min(c.z for c in cs), 3), round(max(c.z for c in cs), 3))
hs = [p.center for p, k in zip(me.polygons, label) if k == "hood"]
print("HOOD z", round(min(c.z for c in hs), 3), round(max(c.z for c in hs), 3), "front y", round(min(c.y for c in hs), 3))
parts = {}
for name in ("frame", "hood", "robe", "sash"):
	ob = src.copy()
	ob.data = me.copy()
	ob.name = ob.data.name = name
	bpy.context.scene.collection.objects.link(ob)
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	bm.faces.ensure_lookup_table()
	bmesh.ops.delete(bm, geom=[f for f in bm.faces if label[f.index] != name], context="FACES")
	# drop crumbs (pieces of a few faces cut off by the tests), then close the cut: fill each open rim
	bm.faces.ensure_lookup_table()
	seen, islands = set(), []
	for f0 in bm.faces:
		if f0.index in seen:
			continue
		isl, st = [], [f0]
		seen.add(f0.index)
		while st:
			f = st.pop()
			isl.append(f)
			for e in f.edges:
				for g in e.link_faces:
					if g.index not in seen:
						seen.add(g.index)
						st.append(g)
		islands.append(isl)
	crumbs = [f for isl in islands if len(isl) < 40 for f in isl]
	bmesh.ops.delete(bm, geom=crumbs, context="FACES")
	bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
	rims = [e for e in bm.edges if e.is_boundary and key(e) not in OPEN]
	filled = bmesh.ops.holes_fill(bm, edges=rims, sides=0) if "--nofill" not in sys.argv else {"faces": []}
	if filled["faces"]:  # each fill as a fan from its middle (one big face over a ragged rim folds over itself)
		fan = bmesh.ops.poke(bm, faces=filled["faces"])["faces"]
		bmesh.ops.recalc_face_normals(bm, faces=fan)  # (only the fill: the generated mesh is not clean enough for a whole recalc)
	# the mask's lower edge: the generator left a ring of thin shards round its chin and sides (seen as a torn dark
	# line); each point that stands well off its neighbours' middle is moved onto it, over a few rounds
	spikes = 0
	for _ in range(12):
		bad = set()
		for e in bm.edges:
			p = (e.verts[0].co + e.verts[1].co) * 0.5
			if not (CHIN_Z[0] < p.z < CHIN_Z[1] and p.y < -0.04 and abs(p.x) < 0.13) or len(e.link_faces) != 2:
				continue
			if e.calc_face_angle(0.0) > FOLD:  # a sliver folded back on its neighbour
				bad.update(e.verts)
		if not bad:
			break
		for v in bad:
			nb = [e.other_vert(v).co for e in v.link_edges]
			v.co = v.co * 0.2 + (sum(nb, Vector()) / len(nb)) * 0.8
		spikes += len(bad)
	bm.to_mesh(ob.data)
	bm.free()
	print("SPIKES", name, spikes)
	print("PART", name, len(ob.data.polygons), "islands", len(islands) - sum(1 for i in islands if len(i) < 40),
		"filled", len(filled["faces"]))
	parts[name] = ob
bpy.data.objects.remove(src)
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "parts.blend"))
if "--preview" in sys.argv:  # each part flat in its own colour, front, side, back, for the cut check
	tints = {"frame": (0.9, 0.75, 0.3, 1), "hood": (0.3, 0.6, 0.95, 1), "robe": (0.75, 0.72, 0.65, 1), "sash": (0.8, 0.2, 0.2, 1)}
	for name, ob in parts.items():
		m = bpy.data.materials.new(name + "_tint")
		m.diffuse_color = tints[name]
		ob.data.materials.clear()
		ob.data.materials.append(m)
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_WORKBENCH"
	sc.display.shading.color_type = "MATERIAL"
	sc.render.resolution_x, sc.render.resolution_y = 500, 700
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	sc.collection.objects.link(cam)
	cam.data.type = "ORTHO"
	cam.data.ortho_scale = 2.15
	sc.camera = cam
	for view, pos, rot in (("front", (0, -4, 0), (90, 0, 0)), ("side", (4, 0, 0), (90, 0, 90)), ("back", (0, 4, 0), (90, 0, 180))):
		cam.location = pos
		cam.rotation_euler = [__import__("math").radians(a) for a in rot]
		sc.render.filepath = os.path.join(OUT, "cut_" + view + ".png")
		bpy.ops.render.render(write_still=True)
print("CUT done")
