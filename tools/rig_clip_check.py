# Clipping check for a speaker's rig (the coordinator, 2026-12-23: "Check clipping from every side in all clips").
# For every action of the rig .blend, every few frames: how many triangles of one part cut through another, for the
# pairs that can meet (hands into the robe, sleeves into the body of the robe, the hood into the frame...), against the
# same count at rest (the generated parts touch a little everywhere at rest; only what an action adds is clipping).
# With --sheet DIR, also a picture per action: its key frames from the front, the right, the back and the left.
# blender -b --factory-startup -P tools/rig_clip_check.py -- <rig.blend> [--sheet DIR] [--every N]
# Pairs: "a:b" of object names, or "object/group" for the faces of an object mostly weighted to groups starting so.
import bpy, bmesh, os, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree

a = sys.argv[sys.argv.index("--") + 1:]
src = a[0]
sheet = a[a.index("--sheet") + 1] if "--sheet" in a else ""
every = int(a[a.index("--every") + 1]) if "--every" in a else 3
PAIRS = [("body/hand", "robe/-arm"), ("body/finger", "robe/-arm"), ("body/hand", "sash"), ("body/finger", "sash"),
	("body/hand", "hood"), ("body/finger", "hood"), ("robe/arm", "robe/-arm"), ("hood", "frame"), ("frame/streamer", "robe"),
	("body/forearm", "frame")]
ARMS = ("upper_arm", "forearm", "hand", "finger", "thumb")
bpy.ops.wm.open_mainfile(filepath=src)
sc = bpy.context.scene
arm = next(o for o in sc.objects if o.type == "ARMATURE")
objs = {o.name: o for o in sc.objects if o.type == "MESH" and o.parent == arm}


def faces_of(name, me, ob):
	"""Face indices of the evaluated mesh me that belong to the spec name ("robe/arm", "body/hand", "robe/-arm")."""
	if "/" not in name:
		return None
	_, g = name.split("/")
	neg = g.startswith("-")
	g = g.lstrip("-")
	pre = ARMS if g == "arm" else (g,)
	gn = {x.index: x.name for x in ob.vertex_groups}
	vin = set()
	for v in me.vertices:
		if v.groups:
			top = gn.get(max(v.groups, key=lambda x: x.weight).group, "")
			if top.startswith(pre):
				vin.add(v.index)
	out = []
	for p in me.polygons:
		hit = sum(1 for i in p.vertices if i in vin) * 2 > len(p.vertices)
		if hit != neg:
			out.append(p.index)
	return out


def tree(name):
	ob = objs[name.split("/")[0]]
	dg = bpy.context.evaluated_depsgraph_get()
	e = ob.evaluated_get(dg)
	me = e.to_mesh()
	keep = faces_of(name, me, ob)
	verts = [e.matrix_world @ v.co for v in me.vertices]
	polys = [list(p.vertices) for p in me.polygons] if keep is None else [list(me.polygons[i].vertices) for i in keep]
	e.to_mesh_clear()
	return BVHTree.FromPolygons(verts, polys, epsilon=0.0) if polys else None


def counts():
	out = []
	for x, y in PAIRS:
		if x.split("/")[0] not in objs or y.split("/")[0] not in objs:
			out.append(0)
			continue
		t1, t2 = tree(x), tree(y)
		out.append(len(t1.overlap(t2)) if t1 and t2 else 0)
	return out


if arm.animation_data is None:
	arm.animation_data_create()
arm.animation_data.action = None
for pb in arm.pose.bones:
	pb.rotation_quaternion = (1, 0, 0, 0)
sc.frame_set(1)
base = counts()
print("REST", dict(zip(["%s:%s" % p for p in PAIRS], base)))
worst = {}
for act in bpy.data.actions:
	arm.animation_data.action = act
	f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
	peak = [0] * len(PAIRS)
	at = [0] * len(PAIRS)
	for f in list(range(f0, f1 + 1, every)) + [f1]:
		sc.frame_set(f)
		c = counts()
		for i, (n, b0) in enumerate(zip(c, base)):
			if n - b0 > peak[i]:
				peak[i], at[i] = n - b0, f
	bad = {"%s:%s" % PAIRS[i]: "+%d@%d" % (peak[i], at[i]) for i in range(len(PAIRS)) if peak[i] > 0}
	print("CLIP", act.name, bad if bad else "none")
	worst[act.name] = bad
if sheet:
	os.makedirs(sheet, exist_ok=True)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	sc.collection.objects.link(cam)
	cam.data.type = "ORTHO"
	cam.data.ortho_scale = 1.25
	sc.camera = cam
	sc.render.engine = "BLENDER_WORKBENCH"
	sc.display.shading.color_type = "TEXTURE"
	sc.display.shading.light = "STUDIO"
	sc.render.resolution_x, sc.render.resolution_y = 300, 340
	c = Vector((0, 0, 0.33))
	for act in bpy.data.actions:
		arm.animation_data.action = act
		f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
		fs = sorted(set([f0 + (f1 - f0) * k // 4 for k in (1, 2, 3)]))
		for f in fs:
			sc.frame_set(f)
			for name, d in (("front", (0, -1, 0)), ("right", (-1, 0, 0)), ("back", (0, 1, 0)), ("left", (1, 0, 0))):
				d = Vector(d)
				cam.location = c + d * 3
				cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
				sc.render.filepath = os.path.join(sheet, "%s_%03d_%s.png" % (act.name, f, name))
				bpy.ops.render.render(write_still=True)
	print("SHEET", sheet)
print("CLIP done")
