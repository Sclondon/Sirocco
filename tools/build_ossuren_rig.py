# The Ossuren trader in pieces on a jointed body, animated (the coordinator, 2026-12-23: "the rib frame with streamers,
# hood and mask, robe and sleeves, sash", weighted, a mannequin with proper separate-finger hands under them, an
# idle, a talking gesture (an open offering hand) and a head turn keyed in Blender).
# Body: GameCommon's reference body (godot/man/files/models/reference/studio_man.glb: Blender Studio's Human Base Mesh
# v1.4.1, CC0), already skinned on 51 bones with three joints a finger. It is scaled into the robe (chin at the hood's
# foot), its arms posed down to the sleeves and that pose made its rest, reduced. The robe and sash take their weights
# from the body (nearest face); the frame rides the chest; the hood the head, eased into the chest at its foot.
# Parts from tools/cut_ossuren.py (art/busts/gen/ossuren/parts/parts.blend).
# blender -b --factory-startup -P tools/build_ossuren_rig.py   -> art/busts/gen/ossuren/parts/ossuren_rig.blend, .glb
import bpy, math, os
from mathutils import Vector, Quaternion, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR = os.path.join(ROOT, "art", "busts", "gen", "ossuren", "parts")
BODY = "C:/Projects/GameCommon/godot/man/files/models/reference/studio_man.glb"
S = 1.4  # body scale: his chin (neck top, 1.05) to the hood's foot (0.47) with his feet on the ground (-1)
WRIST = {"l": Vector((0.40, -0.07, -0.13)), "r": Vector((-0.40, -0.07, -0.13))}  # the sleeve ends
BODY_TRIS = 14000
SLEEVE = 0.13  # how far from the arm bones the robe still follows the arm (the sleeves)
FPS = 30

bpy.ops.wm.open_mainfile(filepath=os.path.join(DIR, "parts.blend"))
parts = {o.name: o for o in bpy.context.scene.objects if o.type == "MESH"}
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=BODY)
new = [o for o in bpy.data.objects if o not in before]
arm = next(o for o in new if o.type == "ARMATURE")
body = next(o for o in new if o.type == "MESH" and o.parent == arm)
for o in new:
	if o not in (arm, body):
		bpy.data.objects.remove(o, do_unlink=True)
arm.name, body.name = "rig", "body"
# scale and place: apply to the armature and mesh so the rest is in figure units
arm.scale = (S, S, S)
arm.location = (0, 0, -1.0)
bpy.context.view_layer.update()
for o in (arm, body):
	o.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def sel(o):
	for x in bpy.context.selected_objects:
		x.select_set(False)
	o.select_set(True)
	bpy.context.view_layer.objects.active = o


# arms down to the sleeves: turn each upper arm so the straight arm points at its wrist place
sel(arm)
bpy.ops.object.mode_set(mode="POSE")
for s in ("l", "r"):
	pb = arm.pose.bones["upper_arm_" + s]
	head = pb.head.copy()
	want = (WRIST[s] - head).normalized()
	now = (arm.pose.bones["hand_" + s].head - head).normalized()
	q = now.rotation_difference(want)
	m = pb.matrix.copy()
	r = q.to_matrix().to_4x4() @ Matrix.Translation(-head) @ m
	pb.matrix = Matrix.Translation(head) @ r
	bpy.context.view_layer.update()
	print("WRIST", s, [round(a, 3) for a in arm.pose.bones["hand_" + s].head], "want", [round(a, 3) for a in WRIST[s]])
bpy.ops.object.mode_set(mode="OBJECT")
# that pose becomes the rest: bake it into the body, then set it as the armature's rest
sel(body)
mod = next(m for m in body.modifiers if m.type == "ARMATURE")
bpy.ops.object.modifier_apply(modifier=mod.name)
sel(arm)
bpy.ops.object.mode_set(mode="POSE")
bpy.ops.pose.armature_apply(selected=False)
bpy.ops.object.mode_set(mode="OBJECT")
mod = body.modifiers.new("rig", "ARMATURE")
mod.object = arm
# reduce the body
tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
if tris > BODY_TRIS:
	d = body.modifiers.new("dec", "DECIMATE")
	d.ratio = BODY_TRIS / tris
	sel(body)
	bpy.ops.object.modifier_move_to_index(modifier="dec", index=0)
	bpy.ops.object.modifier_apply(modifier="dec")
print("BODY tris", sum(len(p.vertices) - 2 for p in body.data.polygons))
# drawn: only the forearms and hands (the rest is under the robe and would poke through it); the body stays whole
shown = body.vertex_groups.new(name="shown")
keep = ("forearm", "hand", "finger", "thumb")
for v in body.data.vertices:
	if v.groups:
		g = max(v.groups, key=lambda g: g.weight)
		if body.vertex_groups[g.group].name.startswith(keep):
			shown.add([v.index], 1.0, "REPLACE")
ca = body.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")  # the hands drawn at a mid value in the hologram
for d in ca.data:
	d.color = (0.5, 0.42, 0.36, 1.0)
mk = body.modifiers.new("shown", "MASK")
mk.vertex_group = "shown"
sel(body)
bpy.ops.object.modifier_move_to_index(modifier="shown", index=0)
names = [b.name for b in arm.data.bones]


def bind(o):
	o.parent = arm
	o.matrix_parent_inverse = arm.matrix_world.inverted()
	for n in names:
		if n not in o.vertex_groups:
			o.vertex_groups.new(name=n)
	m = o.modifiers.new("rig", "ARMATURE")
	m.object = arm


# robe and sash: weights from the body's nearest face
for n in ("robe", "sash"):
	o = parts[n]
	bind(o)
	dt = o.modifiers.new("weights", "DATA_TRANSFER")
	dt.object = body
	dt.use_vert_data = True
	dt.data_types_verts = {"VGROUP_WEIGHTS"}
	dt.vert_mapping = "POLYINTERP_NEAREST"
	dt.layers_vgroup_select_src = "ALL"
	dt.layers_vgroup_select_dst = "NAME"
	sel(o)
	bpy.ops.object.modifier_move_to_index(modifier="weights", index=0)
	bpy.ops.object.modifier_apply(modifier="weights")
	# the hands hang beside the skirt, so the skirt took their weights from the nearest face (raising a hand dragged
	# the whole skirt): arm weights stay only on the sleeves, within SLEEVE of the arm's line, never in the body's column
	ARMS = ("upper_arm", "forearm", "hand", "finger", "thumb")
	segs = []
	for s in ("l", "r"):
		for b in ("upper_arm_", "forearm_", "hand_"):
			bb = arm.data.bones[b + s]
			segs.append((bb.head_local.copy(), bb.tail_local.copy()))

	def seg_d(p, a, b):
		ab = b - a
		t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
		return (p - (a + ab * t)).length

	gname = {g.index: g.name for g in o.vertex_groups}
	moved = 0
	for v in o.data.vertices:
		armw = [(g.group, g.weight) for g in v.groups if gname[g.group].startswith(ARMS)]
		if not armw:
			continue
		p = v.co
		near = min(seg_d(p, a, b) for a, b in segs)
		if near < SLEEVE and not (abs(p.x) < 0.29 and p.z < 0.06):
			continue
		lost = sum(w for _, w in armw)
		for gi, _ in armw:
			o.vertex_groups[gi].remove([v.index])
		to = "hips" if p.z < -0.05 else "spine"
		o.vertex_groups[to].add([v.index], lost, "ADD")
		moved += 1
	print("SLEEVE", n, "arm weights moved to the body:", moved)
# the frame rides the chest; the hood the head, eased into the chest at its foot
fr = parts["frame"]
bind(fr)
fr.vertex_groups["chest"].add([v.index for v in fr.data.vertices], 1.0, "REPLACE")
hd = parts["hood"]
bind(hd)
for v in hd.data.vertices:
	t = min(1.0, max(0.0, (v.co.z - 0.44) / 0.1))
	t = t * t * (3 - 2 * t)
	if t > 0:
		hd.vertex_groups["head"].add([v.index], t, "REPLACE")
	if t < 1:
		hd.vertex_groups["chest"].add([v.index], 1.0 - t, "REPLACE")

# --- the actions, keyed on the rest (A-pose); turns given in the figure's own axes (x right, y back, z up)
sel(arm)
bpy.ops.object.mode_set(mode="POSE")
sc = bpy.context.scene
sc.render.fps = FPS


def rest_rot(n):
	return arm.data.bones[n].matrix_local.to_quaternion()


def turn(n, axis, deg):
	"""A pose bone's local rotation for a turn of deg about a figure axis."""
	q = Quaternion(Vector(axis), math.radians(deg))
	r = rest_rot(n)
	return r.inverted() @ q @ r


def pose(keys):
	for pb in arm.pose.bones:
		pb.rotation_mode = "QUATERNION"
		pb.rotation_quaternion = Quaternion()
	for n, turns in keys.items():
		q = Quaternion()
		for axis, deg in turns:  # axis ("L", a): about the bone's own axis a (a twist along the bone: ("L", Y))
			q = (Quaternion(Vector(axis[1]), math.radians(deg)) if axis[0] == "L" else turn(n, axis, deg)) @ q
		arm.pose.bones[n].rotation_quaternion = q


def key(frame, keys):
	pose(keys)
	for pb in arm.pose.bones:
		pb.keyframe_insert("rotation_quaternion", frame=frame)


def action(name, frames):
	arm.animation_data_create()
	act = bpy.data.actions.new(name)
	arm.animation_data.action = act
	for f, keys in frames:
		key(f, keys)
	for fc in act.fcurves:
		for kp in fc.keyframe_points:
			kp.interpolation = "BEZIER"
			kp.easing = "AUTO"
	act.use_fake_user = True
	trk = arm.animation_data.nla_tracks.new()
	trk.name = name
	trk.strips.new(name, int(frames[0][0]), act)
	arm.animation_data.action = None
	return act


X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
# idle: breathing (chest and spine lift), a slow sway, the head settling; 4 s, loops
breathe = lambda k: {"spine": [(X, -1.5 * k)], "chest": [(X, -2.0 * k)], "neck": [(X, 1.0 * k)],
	"hips": [(Y, 1.2 * (k - 0.5))], "head": [(Z, 2.0 * (k - 0.5)), (X, 1.0 * k)],
	"upper_arm_l": [(Y, -1.5 * k)], "upper_arm_r": [(Y, 1.5 * k)]}
action("idle", [(1, breathe(0.0)), (61, breathe(1.0)), (121, breathe(0.0))])
# talk: the right hand comes up and forward, opens palm up in offering, holds, and settles; 3.3 s
offer = lambda k: {"upper_arm_r": [(X, -30 * k), (Y, 10 * k)], "forearm_r": [(X, -62 * k), (("L", Y), -70 * k)],
	"hand_r": [(("L", Y), -20 * k), (("L", X), 12 * k)],
	"finger_index_1_r": [(Z, -6 * k)], "finger_little_1_r": [(Z, 8 * k)], "finger_ring_1_r": [(Z, 4 * k)],
	"thumb_1_r": [(Z, 12 * k)], "head": [(X, 6 * k), (Z, -6 * k)], "chest": [(Z, -4 * k)]}
action("talk", [(1, offer(0.0)), (24, offer(1.0)), (70, offer(0.95)), (100, offer(0.0))])
# head turn: left, then right, then back to the front; 4 s
look = lambda a: {"head": [(Z, a * 0.65)], "neck": [(Z, a * 0.35)], "chest": [(Z, a * 0.12)]}
action("head_turn", [(1, look(0)), (30, look(32)), (55, look(32)), (85, look(-28)), (105, look(-28)), (121, look(0))])
bpy.ops.object.mode_set(mode="OBJECT")
pose({})
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(DIR, "ossuren_rig.blend"))
for o in bpy.data.objects:
	o.select_set(o == arm or o.parent == arm)
bpy.ops.export_scene.gltf(filepath=os.path.join(DIR, "ossuren_rig.glb"), export_format="GLB", use_selection=True,
	export_apply=True, export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_skins=True)
print("RIG done", [a.name for a in bpy.data.actions])
