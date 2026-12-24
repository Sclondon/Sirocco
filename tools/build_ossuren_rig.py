# The Ossuren trader in pieces on a jointed body, animated: the pattern for the speakers' models (the coordinator,
# 2026-12-23: "the rib frame with streamers, hood and mask, robe and sleeves, sash", weighted, a mannequin with proper
# separate-finger hands under them, actions keyed in Blender; then the polish: wrapped hands, an offer toward the
# viewer, short gestures that chain in any order, the streamers lagging, a light game version).
# Body: GameCommon's reference body (godot/man/files/models/reference/studio_man.glb: Blender Studio's Human Base Mesh
# v1.4.1, CC0), already skinned on 51 bones with three joints a finger. It is scaled into the robe (chin at the hood's
# foot), its arms posed down to the sleeves and that pose made its rest, reduced; only its forearms and hands are drawn,
# painted as the turnaround's linen wraps with bare fingers. The robe and sash take their weights from the body
# (nearest face), arm weights kept to the sleeves; the frame rides the chest, its two streamers on two bones each; the
# hood follows the head, eased into the chest at its foot.
# Actions (30 fps; all but idle start and end on the rest pose, so they follow each other in any order):
#   idle (loop), hail, offer, wave ("no thanks", aside), nod, shift (weight from foot to foot), react (the reply, a
#   small bow), head_turn (a check). Poses are given as aims (a bone's line toward a direction in the figure: x the
#   figure's left, -y its front, z up), turns about figure axes and palm and finger rules, solved here and keyed. The
#   streamers are springs run through each action and baked to keys (secondary motion keyed in Blender, not live).
# Parts from tools/cut_ossuren.py (art/busts/gen/ossuren/parts/parts.blend).
# blender -b --factory-startup -P tools/build_ossuren_rig.py [-- --nogame]
#   -> art/busts/gen/ossuren/parts/ossuren_rig.blend, ossuren_rig.glb (the whole figure, for films)
#   -> assets/models/busts/ossuren_rig.glb and ossuren_rig_col/_nrm/_ao.png (the game's: chest up, BustView's units)
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, Quaternion, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR = os.path.join(ROOT, "art", "busts", "gen", "ossuren", "parts")
GAME_DIR = os.path.join(ROOT, "assets", "models", "busts")
GAME_NAME = "ossuren_rig"
BODY = "C:/Projects/GameCommon/godot/man/files/models/reference/studio_man.glb"
S = 1.4  # body scale: his chin (neck top, 1.05) to the hood's foot (0.47) with his feet on the ground (-1)
WRIST = {"l": Vector((0.40, -0.07, -0.13)), "r": Vector((-0.40, -0.07, -0.13))}  # the sleeve ends
BODY_TRIS = 14000
TORSO_R = 0.2  # the robe's body as a column this wide (y squeezed): what lies nearer the arm than its side is sleeve
FPS = 30
# the game version: seen from the chest up in the event box (BustView: its view's foot at FOOT, about mid chest)
GAME_CUT = 0.0     # figure z: everything below is dropped (legs, feet, the skirt, the waist under the box's edge) but the arms
GAME_TRIS = 15500  # the whole game model
UV_SMOOTH = 40  # smoothing rounds of the copy the atlas is unwrapped on
GAME_ZF = 0.1      # figure z put on BustView.FOOT (the box's top edge): the lower chest, so the speaker is framed from the chest up and the gestures (chest to chin) play over the box; arms and hands may still come down past it (the arm flag below)
GAME_FOOT = 0.055  # BustView.FOOT (model metres)
GAME_SC = 0.59     # figure to bust units: the old bust's height over its foot (0.6) over ours (1.02)
BAKE_RES, GAME_RES = 1024, 512
LEGS = ("thigh", "shin", "foot", "toe")
SX = {"l": 1.0, "r": -1.0}
# linen wraps on the forearms and palms, bare fingers (the turnaround); linear colours
LINEN, LINE, SKIN = (0.60, 0.48, 0.30), (0.25, 0.18, 0.10), (0.42, 0.23, 0.15)
# the recess under the mask's lower edge: one even shadow (the generator painted it in torn streaks)
SHADOW = (0.045, 0.03, 0.018)

GAME = "--nogame" not in sys.argv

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
arm.scale = (S, S, S)
arm.location = (0, 0, -1.0)
bpy.context.view_layer.update()
for o in (arm, body):
	o.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
sc = bpy.context.scene
sc.render.fps = FPS


def sel(o):
	if bpy.context.object and bpy.context.object.mode != "OBJECT":
		bpy.ops.object.mode_set(mode="OBJECT")
	for x in bpy.context.selected_objects:
		x.select_set(False)
	o.select_set(True)
	bpy.context.view_layer.objects.active = o


def upd():
	bpy.context.view_layer.update()


# arms down to the sleeves: turn each upper arm so the straight arm points at its wrist place
sel(arm)
bpy.ops.object.mode_set(mode="POSE")
for s in ("l", "r"):
	pb = arm.pose.bones["upper_arm_" + s]
	head = pb.head.copy()
	q = (arm.pose.bones["hand_" + s].head - head).normalized().rotation_difference((WRIST[s] - head).normalized())
	pb.matrix = Matrix.Translation(head) @ q.to_matrix().to_4x4() @ Matrix.Translation(-head) @ pb.matrix
	upd()
bpy.ops.object.mode_set(mode="OBJECT")
sel(body)
mod = next(m for m in body.modifiers if m.type == "ARMATURE")
bpy.ops.object.modifier_apply(modifier=mod.name)
sel(arm)
bpy.ops.object.mode_set(mode="POSE")
bpy.ops.pose.armature_apply(selected=False)
bpy.ops.object.mode_set(mode="OBJECT")
mod = body.modifiers.new("rig", "ARMATURE")
mod.object = arm
tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
if tris > BODY_TRIS:
	d = body.modifiers.new("dec", "DECIMATE")
	d.ratio = BODY_TRIS / tris
	sel(body)
	bpy.ops.object.modifier_move_to_index(modifier="dec", index=0)
	bpy.ops.object.modifier_apply(modifier="dec")

# --- the streamers: two bones each, hanging from the frame's bar ends behind the shoulders
STREAM = {}
sel(arm)
bpy.ops.object.mode_set(mode="EDIT")
eb = arm.data.edit_bones
for s in ("l", "r"):
	x = 0.365 * SX[s]
	b1 = eb.new("streamer_1_" + s)
	b1.head, b1.tail = Vector((x, 0.137, 0.49)), Vector((x, 0.137, 0.31))
	b1.parent = eb["chest"]
	b2 = eb.new("streamer_2_" + s)
	b2.head, b2.tail = Vector((x, 0.137, 0.31)), Vector((x, 0.137, 0.11))
	b2.parent = b1
	b2.use_connect = True
	STREAM[s] = ("streamer_1_" + s, "streamer_2_" + s)
bpy.ops.object.mode_set(mode="OBJECT")
names = [b.name for b in arm.data.bones]

# --- the hands: only the forearms and hands drawn; linen wraps (a spiral of bands) to the knuckles, bare fingers
shown = body.vertex_groups.new(name="shown")
gname = {g.index: g.name for g in body.vertex_groups}
skin = body.data.attributes.new("skin", "FLOAT", "POINT")
wrap_uv = body.data.uv_layers.new(name="WrapUV")
col = body.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")  # (the same, per point, for the plain hologram)
rest = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones}
vinfo = {}
for v in body.data.vertices:
	if not v.groups:
		continue
	g = gname[max(v.groups, key=lambda g: g.weight).group]
	if not g.startswith(("forearm", "hand", "finger", "thumb")):
		continue
	shown.add([v.index], 1.0, "REPLACE")
	s = g[-1]
	e, w = rest["forearm_" + s][0], rest["hand_" + s][0]
	ax = (w - e).normalized()
	rel = v.co - e
	along = rel.dot(ax)
	side = (rel - ax * along)
	ref = Vector((0, 0, 1)).cross(ax).normalized()
	ang = math.atan2(side.dot(ax.cross(ref)), side.dot(ref)) / (2 * math.pi) % 1.0
	bare = 1.0 if g.startswith(("finger", "thumb")) else 0.0
	skin.data[v.index].value = bare
	vinfo[v.index] = (ang, along, bare)
for li, lp in enumerate(body.data.loops):
	ang, along, bare = vinfo.get(lp.vertex_index, (0.0, 0.0, 0.0))
	wrap_uv.data[li].uv = (ang, along)
	c = SKIN if bare else LINEN
	col.data[li].color = (*c, 1.0)
body.data.color_attributes.active_color = col
mt = bpy.data.materials.new("wraps")
mt.use_nodes = True
nt = mt.node_tree
bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
uvn = nt.nodes.new("ShaderNodeUVMap")
uvn.uv_map = "WrapUV"
sep = nt.nodes.new("ShaderNodeSeparateXYZ")
nt.links.new(uvn.outputs[0], sep.inputs[0])


def mnode(op, a, b=None, c=None):
	n = nt.nodes.new("ShaderNodeMath")
	n.operation = op
	for i, x in enumerate((a, b, c)):
		if x is None:
			continue
		if isinstance(x, (int, float)):
			n.inputs[i].default_value = x
		else:
			nt.links.new(x, n.inputs[i])
	return n.outputs[0]


phase = mnode("MULTIPLY_ADD", sep.outputs[1], 62.0, sep.outputs[0])  # ~1.6 cm bands, one step round each turn
wave = mnode("SINE", mnode("MULTIPLY", phase, 2 * math.pi))
line = mnode("SMOOTH_MIN", mnode("MULTIPLY", mnode("SUBTRACT", wave, 0.55), 2.2), 1.0, 0.1)
line = mnode("MAXIMUM", line, 0.0)
mix1 = nt.nodes.new("ShaderNodeMix")
mix1.data_type = "RGBA"
mix1.inputs["A"].default_value = (*LINEN, 1)
mix1.inputs["B"].default_value = (*LINE, 1)
nt.links.new(line, mix1.inputs["Factor"])
att = nt.nodes.new("ShaderNodeAttribute")
att.attribute_name = "skin"
mix2 = nt.nodes.new("ShaderNodeMix")
mix2.data_type = "RGBA"
nt.links.new(mix1.outputs["Result"], mix2.inputs["A"])
mix2.inputs["B"].default_value = (*SKIN, 1)
nt.links.new(att.outputs["Fac"], mix2.inputs["Factor"])
nt.links.new(mix2.outputs["Result"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.85
body.data.materials.clear()
body.data.materials.append(mt)
mk = body.modifiers.new("shown", "MASK")
mk.vertex_group = "shown"
sel(body)
bpy.ops.object.modifier_move_to_index(modifier="shown", index=0)


def bind(o):
	o.parent = arm
	o.matrix_parent_inverse = arm.matrix_world.inverted()
	for n in names:
		if n not in o.vertex_groups:
			o.vertex_groups.new(name=n)
	m = o.modifiers.new("rig", "ARMATURE")
	m.object = arm


def sstep(a, b, x):
	t = max(0.0, min(1.0, (x - a) / (b - a)))
	return t * t * (3 - 2 * t)


def seg_d(p, a, b):
	ab = b - a
	t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
	return (p - (a + ab * t)).length


# robe and sash: weights from the body's nearest face; the hands hang beside the skirt, so the skirt took their
# weights too (raising a hand dragged the whole skirt): arm weights stay only on the sleeves, within SLEEVE of the
# arm's line and never in the body's column
ARMS = ("upper_arm", "forearm", "hand", "finger", "thumb")
segs = []
for s in ("l", "r"):
	for a0, a1 in (("upper_arm_", "forearm_"), ("forearm_", "hand_"), ("hand_", "finger_middle_1_")):
		segs.append((rest[a0 + s][0], rest[a1 + s][0]))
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
	gn = {g.index: g.name for g in o.vertex_groups}
	gi_of = {g.name: g.index for g in o.vertex_groups}
	sleeves = 0
	for v in o.data.vertices:
		p = v.co
		# the body's weights with every arm weight taken off (onto the spine or hips)
		wt = {}
		for g in v.groups:
			nm = gn[g.group]
			if nm.startswith(ARMS):
				nm = "hips" if p.z < -0.05 else "spine"
			wt[nm] = wt.get(nm, 0.0) + g.weight
		# the sleeves (robe only): whatever lies nearer the arm's line than the torso's side follows the arm, the
		# upper arm and forearm blended over the elbow, the shoulder's top into the chest
		s, warm = 0.0, {}
		side = "l" if p.x > 0 else "r"
		if n == "robe":
			sh, el, wr = rest["upper_arm_" + side][0], rest["forearm_" + side][0], rest["hand_" + side][0]
			L1 = (el - sh).length
			best, u = 9.0, 0.0
			for a0, a1, u0 in ((sh, el, 0.0), (el, wr + (wr - el).normalized() * 0.04, L1)):
				ab = a1 - a0
				t = max(0.0, min(1.0, (p - a0).dot(ab) / ab.length_squared))
				dd = (p - (a0 + ab * t)).length
				if dd < best:
					best, u = dd, u0 + t * ab.length
			d_t = math.sqrt(p.x * p.x + (0.65 * p.y) ** 2) - TORSO_R
			s = sstep(-0.025, 0.025, d_t - best)
			if s > 0:
				e = sstep(L1 - 0.1, L1 + 0.1, u)
				c = sstep(0.06, 0.0, u)
				warm = {"upper_arm_" + side: (1 - e) * (1 - c), "forearm_" + side: e, "chest": (1 - e) * c}
				sleeves += 1
		tot = sum(wt.values()) or 1.0
		final = {k: (1 - s) * w / tot for k, w in wt.items()}
		for k, w in warm.items():
			final[k] = final.get(k, 0.0) + s * w
		for g in list(v.groups):
			o.vertex_groups[g.group].remove([v.index])
		for k, w in final.items():
			if w > 1e-4:
				o.vertex_groups[gi_of[k]].add([v.index], w, "REPLACE")
	print("SLEEVE", n, "points on the arms:", sleeves)
# the frame rides the chest; its streamers (outside the shoulders, behind, under the bar) hang on their bones
fr = parts["frame"]
bind(fr)


for v in fr.data.vertices:
	p = v.co
	w = sstep(0.49, 0.43, p.z) if (abs(p.x) > 0.29 and p.y > 0.105) else 0.0
	s = "l" if p.x > 0 else "r"
	low = sstep(0.34, 0.26, p.z)
	if w < 1:
		fr.vertex_groups["chest"].add([v.index], 1.0 - w, "REPLACE")
	if w > 0:
		fr.vertex_groups[STREAM[s][0]].add([v.index], w * (1 - low), "REPLACE")
		if low > 0:
			fr.vertex_groups[STREAM[s][1]].add([v.index], w * low, "REPLACE")
hd = parts["hood"]
bind(hd)
for v in hd.data.vertices:
	t = sstep(0.44, 0.54, v.co.z) * (1.0 - 0.6 * sstep(0.02, 0.14, v.co.y))  # (its back half on the chest: the frame's struts pass there)
	if t > 0:
		hd.vertex_groups["head"].add([v.index], t, "REPLACE")
	if t < 1:
		hd.vertex_groups["chest"].add([v.index], 1.0 - t, "REPLACE")

# ---------------------------------------------------------------- posing
sel(arm)
bpy.ops.object.mode_set(mode="POSE")
P = arm.pose.bones
NEXT = {"spine": "chest", "chest": "neck", "neck": "head"}
for s in ("l", "r"):
	NEXT.update({"upper_arm_" + s: "forearm_" + s, "forearm_" + s: "hand_" + s, "hand_" + s: "finger_middle_1_" + s,
		"streamer_1_" + s: "streamer_2_" + s})
	for f in ("index", "middle", "ring", "little"):
		NEXT.update({"finger_%s_1_%s" % (f, s): "finger_%s_2_%s" % (f, s), "finger_%s_2_%s" % (f, s): "finger_%s_3_%s" % (f, s)})
	NEXT.update({"thumb_1_" + s: "thumb_2_" + s, "thumb_2_" + s: "thumb_3_" + s})


def line_of(n):
	"""A bone's line in the figure as posed now: its head to the next bone's head (the importer's tails point anywhere)."""
	if n in NEXT:
		return (P[NEXT[n]].head - P[n].head).normalized()
	prev = next((k for k, v in NEXT.items() if v == n), None)
	if prev is not None:
		return (P[n].head - P[prev].head).normalized()
	return (P[n].tail - P[n].head).normalized()


def rot(n, axis, deg):
	"""Turns bone n (and what hangs from it) about a figure axis through its head."""
	if abs(deg) < 1e-6:
		return
	pb = P[n]
	h = pb.head.copy()
	pb.matrix = Matrix.Translation(h) @ Matrix.Rotation(math.radians(deg), 4, Vector(axis).normalized()) @ Matrix.Translation(-h) @ pb.matrix
	pb.location = (0, 0, 0)
	upd()


def aim(n, d, k=1.0):
	"""Turns bone n so its line points along d (k: that share of the way from where it points now)."""
	cur = line_of(n)
	want = cur.lerp(Vector(d).normalized(), k).normalized() if k < 1 else Vector(d).normalized()
	q = cur.rotation_difference(want)
	ax, ang = q.to_axis_angle()
	rot(n, ax, math.degrees(ang))


PALM_SIGN = {}


def palm_n(s):
	"""The way the palm of hand s faces (out of the palm)."""
	d = (P["finger_middle_1_" + s].head - P["hand_" + s].head).normalized()
	across = (P["finger_index_1_" + s].head - P["finger_little_1_" + s].head).normalized()
	return d.cross(across).normalized() * PALM_SIGN.get(s, 1.0)


def palm(s, want, k=1.0, share=0.7):
	"""Twists forearm and hand of side s about the forearm's line so the palm faces want (projected); k of the way."""
	a = (P["hand_" + s].head - P["forearm_" + s].head).normalized()
	n0 = palm_n(s)
	w = Vector(want).normalized()
	n0p = (n0 - a * n0.dot(a)).normalized()
	wp = (w - a * w.dot(a)).normalized()
	ang = math.degrees(math.atan2(n0p.cross(wp).dot(a), n0p.dot(wp))) * k
	rot("forearm_" + s, a, ang * share)
	rot("hand_" + s, a, ang * (1 - share))


def bend_hand(s, deg):
	"""The wrist bent back (positive: the back of the hand toward the forearm, the palm opening up)."""
	d = (P["finger_middle_1_" + s].head - P["hand_" + s].head).normalized()
	rot("hand_" + s, d.cross(palm_n(s)), -deg)


def curl(s, deg, thumb=None):
	"""Every finger of hand s curled deg a joint toward the palm (negative opens past straight); thumb its own."""
	n = palm_n(s)
	for f in ("index", "middle", "ring", "little"):
		for j in (1, 2, 3):
			b = "finger_%s_%d_%s" % (f, j, s)
			fd = line_of(b)
			rot(b, fd.cross(n), deg * (0.7 if j == 1 else 1.0))
	t = deg * 0.5 if thumb is None else thumb
	for j in (1, 2, 3):
		b = "thumb_%d_%s" % (j, s)
		rot(b, line_of(b).cross(n), t)


def reset():
	for pb in P:
		pb.rotation_mode = "QUATERNION"
		pb.rotation_quaternion = Quaternion()
		pb.location = (0, 0, 0)
	upd()


reset()
for s in ("l", "r"):  # the palms face in at rest (the arms hang at the sides): the sign that makes palm_n do so
	PALM_SIGN[s] = 1.0
	PALM_SIGN[s] = -1.0 if palm_n(s).x * SX[s] > 0 else 1.0
	print("PALM", s, [round(c, 2) for c in palm_n(s)])
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
REST_LINE = {n: line_of(n) for n in ("upper_arm_l", "upper_arm_r", "forearm_l", "forearm_r")}


def arm_to(s, upper, fore, k):
	"""Upper arm and forearm of side s toward their lines (x given for the left side, mirrored for the right), k of the way."""
	m = SX[s]
	aim("upper_arm_" + s, REST_LINE["upper_arm_" + s].lerp(Vector((upper[0] * m, upper[1], upper[2])).normalized(), k))
	aim("forearm_" + s, line_of("forearm_" + s).lerp(Vector((fore[0] * m, fore[1], fore[2])).normalized(), k))


def body_turns(spec):
	for n, turns in spec:
		for axis, deg in turns:
			rot(n, axis, deg)


# where the gestures carry the hands (arm lines, x for the left side): chest to chin height, near the body's middle,
# where the box shows them (the coordinator, 2026-12-23)
import os as _os
_T = [float(v) for v in _os.environ.get("OSS_TUNE", "").split(",")] if _os.environ.get("OSS_TUNE") else None
OFFER_UP, OFFER_FORE = (0.15, -0.9, -0.4), (-0.45, -0.45, 0.77)  # (wrist ~0.35, the chest 0.18-0.36, the chin ~0.45)
WAVE_UP, WAVE_IN, WAVE_OUT = (0.3, -0.65, -0.7), (-0.3, -0.35, 0.89), (0.45, -0.35, 0.82)
REACT_UP, REACT_FORE = (0.3, -0.6, -0.74), (-0.45, -0.6, 0.66)
if _T:
	OFFER_UP, OFFER_FORE = tuple(_T[0:3]), tuple(_T[3:6])


# ---- the poses. Each is a function of a few amounts, applied from the rest in order (parents first).
def p_idle(b):  # b 0..1: breath in; a slow sway
	body_turns([("hips", [(Y, 0.9 * (b - 0.5))]), ("spine", [(X, -1.2 * b)]), ("chest", [(X, -1.6 * b)]),
		("neck", [(X, 0.8 * b)]), ("head", [(Z, 1.5 * (b - 0.5)), (X, 0.8 * b)])])
	rot("upper_arm_l", Y, -1.2 * b)
	rot("upper_arm_r", Y, 1.2 * b)
	curl("l", 6 + 2 * b)
	curl("r", 6 + 2 * b)


def p_offer(k, flick=0.0, other=0.0, head=1.0):
	"""The right hand offered toward the viewer: elbow by the body, forearm forward and up, palm up, fingers a little
	open; flick: the wrist and fingers' follow-through; other: the left hand's answer; head: the dip toward the hand."""
	body_turns([("spine", [(X, 2.0 * k)]), ("chest", [(Z, -4.0 * k), (X, 2.0 * k)]),
		("neck", [(X, 4.0 * k * head)]), ("head", [(X, 7.0 * k * head), (Z, -9.0 * k * head)])])
	arm_to("r", OFFER_UP, OFFER_FORE, k)  # (up at the chest, near the middle: seen over the box)
	palm("r", (0.1, -0.65, 0.75), k)  # (up and tipped toward the viewer, so the open palm is seen)
	bend_hand("r", 42.0 * k + 10.0 * flick)
	curl("r", 6.0 * k - 9.0 * flick, thumb=-6.0 * k - 6.0 * flick)
	if other:
		arm_to("l", (0.3, -0.45, -0.84), (-0.1, -0.8, 0.55), 0.4 * other)
		palm("l", (0.3, -0.2, 1.0), 0.45 * other)
	curl("l", 8.0 - 4.0 * other)


def p_wave(k, out):
	"""A small wave aside ("no thanks"): the left hand up before the body, palm out, swept out to the side by `out`."""
	body_turns([("chest", [(Z, 3.0 * k * out)]), ("neck", [(Z, -3.0 * k * (out - 0.5))]),
		("head", [(Z, -6.0 * k * (out - 0.5)), (Y, 3.0 * k)])])
	fore = Vector(WAVE_IN).lerp(Vector(WAVE_OUT), out)
	arm_to("l", WAVE_UP, tuple(fore), k)
	palm("l", Vector((0.15, -1.0, 0.2)).lerp(Vector((0.9, -0.6, 0.1)), out), k)
	curl("l", 4.0 * (1 - k), thumb=-4.0 * k)
	curl("r", 8.0)


def p_nod(a):
	body_turns([("chest", [(X, 1.5 * a / 10)]), ("neck", [(X, a * 0.4)]), ("head", [(X, a * 0.6)])])
	curl("l", 8.0)
	curl("r", 8.0)


def p_shift(k):
	"""The weight onto the left foot: hips tilt, the spine and chest take it back so the head stays level."""
	body_turns([("hips", [(Y, 3.5 * k), (Z, 2.0 * k)]), ("spine", [(Y, -1.6 * k)]), ("chest", [(Y, -1.4 * k), (Z, -1.0 * k)]),
		("neck", [(Y, -0.6 * k)]), ("head", [(Z, 4.0 * k), (Y, 2.0 * k)])])
	rot("upper_arm_l", Y, -3.0 * k)
	rot("upper_arm_r", Y, -2.0 * k)
	curl("l", 8.0)
	curl("r", 8.0)


def p_hail(k, flick=0.0):
	"""A greeting: the right hand up beside the head, palm toward the viewer; a small nod at the top."""
	body_turns([("chest", [(X, -2.0 * k), (Z, -3.0 * k)]), ("head", [(X, (5.0 * flick)), (Z, -4.0 * k)])])
	arm_to("r", (0.62, -0.42, -0.66), (0.12, -0.3, 0.95), k)
	palm("r", (0.0, -1.0, 0.15), k)
	curl("r", 3.0 * (1 - k) - 4.0 * flick, thumb=-5.0 * k)
	curl("l", 8.0)


def p_react(k):
	"""The reply: a small bow, both hands a little forward."""
	body_turns([("spine", [(X, 3.0 * k)]), ("chest", [(X, 6.0 * k)]), ("neck", [(X, 4.0 * k)]), ("head", [(X, 8.0 * k)])])
	for s in ("l", "r"):
		arm_to(s, REACT_UP, REACT_FORE, 0.75 * k)  # (the hands come together before the chest)
		curl(s, 8.0 + 4.0 * k)


def p_look(a):
	body_turns([("chest", [(Z, a * 0.12)]), ("neck", [(Z, a * 0.35)]), ("head", [(Z, a * 0.55)])])
	curl("l", 8.0)
	curl("r", 8.0)


ACTIONS = {}


def action(name, frames, loop=False):
	"""frames: (frame, pose function, args). Each key is solved from the rest, then every bone keyed."""
	if arm.animation_data is None:
		arm.animation_data_create()
	act = bpy.data.actions.new(name)
	arm.animation_data.action = act
	for f, fn, args in frames:
		reset()
		fn(*args)
		for pb in P:
			if not pb.name.startswith("streamer"):
				pb.keyframe_insert("rotation_quaternion", frame=f)
	# channels that never leave the rest are dropped (Godot blends a track an animation lacks to the rest)
	by_bone = {}
	for fc in act.fcurves:
		by_bone.setdefault(fc.data_path, []).append(fc)
	for dp, fcs in by_bone.items():
		if all(abs(kp.co[1] - (1.0 if fc.array_index == 0 else 0.0)) < 1e-4 for fc in fcs for kp in fc.keyframe_points):
			for fc in fcs:
				act.fcurves.remove(fc)
	for fc in act.fcurves:
		for kp in fc.keyframe_points:
			kp.interpolation = "BEZIER"
			kp.handle_left_type = kp.handle_right_type = "AUTO_CLAMPED"
	act.use_fake_user = True
	act.frame_range = (frames[0][0], frames[-1][0])
	ACTIONS[name] = (act, loop)
	return act


action("idle", [(1, p_idle, (0.0,)), (61, p_idle, (1.0,)), (121, p_idle, (0.0,))], loop=True)
action("hail", [(1, p_hail, (0.0,)), (11, p_hail, (0.85,)), (16, p_hail, (1.0, 1.0)), (21, p_hail, (1.0, 0.0)),
	(27, p_hail, (1.0, 0.3)), (40, p_hail, (0.0,))])
action("offer", [(1, p_offer, (0.0,)), (14, p_offer, (0.75, 0.0, 0.3)), (21, p_offer, (1.0, 1.0, 0.7)),
	(29, p_offer, (1.0, 0.0, 1.0)), (56, p_offer, (0.97, 0.2, 1.0, 0.8)), (78, p_offer, (0.0,))])
action("wave", [(1, p_wave, (0.0, 0.0)), (12, p_wave, (1.0, 0.0)), (21, p_wave, (1.0, 1.0)), (28, p_wave, (1.0, 0.45)),
	(36, p_wave, (1.0, 1.0)), (56, p_wave, (0.0, 1.0))])
action("nod", [(1, p_nod, (0.0,)), (8, p_nod, (11.0,)), (15, p_nod, (-2.0,)), (22, p_nod, (8.0,)), (32, p_nod, (0.0,))])
action("shift", [(1, p_shift, (0.0,)), (30, p_shift, (1.0,)), (50, p_shift, (0.9,)), (80, p_shift, (0.0,))])
action("react", [(1, p_react, (0.0,)), (14, p_react, (1.0,)), (28, p_react, (0.9,)), (46, p_react, (0.0,))])
action("head_turn", [(1, p_look, (0,)), (30, p_look, (32,)), (55, p_look, (32,)), (85, p_look, (-28,)), (105, p_look, (-28,)),
	(121, p_look, (0,))])
for s in ("l", "r"):
	reset()
	p_offer(1.0)
	h = P["hand_" + s].head
	print("OFFER hand", s, [round(c, 3) for c in h], "palm", [round(c, 2) for c in palm_n(s)])
	reset()
	p_wave(1.0, 0.0 if s == "l" else 1.0)
	print("WAVE hand l out", 0 if s == "l" else 1, [round(c, 3) for c in P["hand_l"].head])
	reset()
	p_react(1.0)
	print("REACT hand", s, [round(c, 3) for c in P["hand_" + s].head])
if "--measure" in sys.argv:
	sys.exit(0)

# ---- the streamers: springs hung from their anchors, run through each action and baked to keys
K_SPRING, DAMP, GRAV = 40.0, 4.0, 0.55  # stiffness, damping (1/s), how much they hang to the world's down over the chest's


def run_streamers(name):
	act, loop = ACTIONS[name]
	arm.animation_data.action = act
	f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
	frames = list(range(f0, f1 + 1))
	seq = frames * 3 if loop else [f0] * 20 + frames
	keep = len(seq) - len(frames)
	st = {}
	out = {}
	dt = 1.0 / FPS
	for i, f in enumerate(seq):
		sc.frame_set(f)
		for s in ("l", "r"):
			b1, b2 = STREAM[s]
			chest = P["chest"].matrix.to_3x3()
			down = (chest @ (arm.data.bones["chest"].matrix_local.to_3x3().inverted() @ Vector((0, 0, -1)))).normalized()
			hang = down.lerp(Vector((0, 0, -1)), GRAV).normalized()
			a1 = P[b1].head.copy()
			L1 = (rest[b1][1] - rest[b1][0]).length
			L2 = (rest[b2][1] - rest[b2][0]).length
			if s not in st:
				x1 = a1 + hang * L1
				st[s] = [x1, Vector(), x1 + hang * L2, Vector()]
			x1, v1, x2, v2 = st[s]
			for _ in range(4):
				h = dt / 4
				t1 = a1 + hang * L1
				v1 = v1 + (K_SPRING * (t1 - x1) - DAMP * v1) * h
				x1 = x1 + v1 * h
				x1 = a1 + (x1 - a1).normalized() * L1
				t2 = x1 + hang * L2
				v2 = v2 + (K_SPRING * 1.3 * (t2 - x2) - DAMP * v2) * h
				x2 = x2 + v2 * h
				x2 = x1 + (x2 - x1).normalized() * L2
			st[s] = [x1, v1, x2, v2]
			if i >= keep:
				out.setdefault(f, {})[s] = (x1 - a1, x2 - x1)
	# not looping: the last frames eased back to hanging still, so the next action starts where this one ends
	for f in frames:
		sc.frame_set(f)
		for s in ("l", "r"):
			b1, b2 = STREAM[s]
			P[b1].rotation_quaternion = Quaternion()
			P[b2].rotation_quaternion = Quaternion()
			upd()
			d1, d2 = out[f][s]
			ease = 1.0 if loop else sstep(f1, f1 - 12, f)
			aim(b1, d1, ease)
			aim(b2, d2, ease)
			if f % 2 == 1 or f == f1:
				P[b1].keyframe_insert("rotation_quaternion", frame=f)
				P[b2].keyframe_insert("rotation_quaternion", frame=f)
	for fc in act.fcurves:
		if "streamer" in fc.data_path:
			for kp in fc.keyframe_points:
				kp.interpolation = "LINEAR"


for name in ACTIONS:
	run_streamers(name)
	print("STREAMERS", name)
arm.animation_data.action = None
reset()
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(DIR, "ossuren_rig.blend"))
for o in bpy.data.objects:
	o.select_set(o == arm or o.parent == arm)
bpy.ops.export_scene.gltf(filepath=os.path.join(DIR, "ossuren_rig.glb"), export_format="GLB", use_selection=True,
	export_apply=True, export_animations=True, export_animation_mode="ACTIONS", export_skins=True)
print("RIG done", list(ACTIONS))
if not GAME:
	sys.exit(0)

# ---------------------------------------------------------------- the game version
# chest up, one mesh of about GAME_TRIS, one 512 set of colour, normal and occlusion maps baked from the full parts,
# no leg bones, in BustView's units (figure z GAME_ZF on its FOOT), no materials (the hologram reads the maps).
for o in list(sc.objects):
	o.select_set(False)
hi_parts, lo_parts = [], []
for n in ("frame", "hood", "robe", "sash", "body"):
	src = parts[n] if n != "body" else body
	for which in ("hi", "lo"):
		o = src.copy()
		o.data = src.data.copy()
		o.name = "%s_%s" % (n, which)
		sc.collection.objects.link(o)
		o.parent = None
		o.matrix_world = src.matrix_world.copy()
		sel(o)
		for m in list(o.modifiers):
			if m.type == "MASK":
				bpy.ops.object.modifier_apply(modifier=m.name)
			else:
				o.modifiers.remove(m)
		(hi_parts if which == "hi" else lo_parts).append(o)
# the lo copies: cut at GAME_CUT, reduced together to the budget (the hands kept whole: their fingers). The hands and
# what follows the arms (sleeves, bracers) are kept below the cut too: they hang there at rest and rise in a gesture.
for o in lo_parts:
	if o.name.startswith("body"):
		continue
	gn = {g.index: g.name for g in o.vertex_groups}
	onarm = set(v.index for v in o.data.vertices if sum(g.weight for g in v.groups if gn[g.group].startswith(ARMS)) > 0.3)
	bm = bmesh.new()
	bm.from_mesh(o.data)
	bmesh.ops.delete(bm, geom=[f for f in bm.faces if max(v.co.z for v in f.verts) < GAME_CUT
		and not any(v.index in onarm for v in f.verts)], context="FACES")
	bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
	bm.to_mesh(o.data)
	bm.free()
hands = next(o for o in lo_parts if o.name.startswith("body"))
fixed = sum(len(p.vertices) - 2 for p in hands.data.polygons)
rest_tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in lo_parts if o is not hands)
ratio = min(1.0, (GAME_TRIS - fixed) / rest_tris)
for o in lo_parts:
	if o is hands:
		continue
	d = o.modifiers.new("dec", "DECIMATE")
	d.ratio = ratio
	d.use_collapse_triangulate = True
	sel(o)
	bpy.ops.object.modifier_apply(modifier="dec")
for o in lo_parts:  # each part's share of the atlas: the mask and hood and the hands a little larger
	a = o.data.attributes.new("part", "INT", "FACE")
	pid = {"hood": 2, "body": 2, "frame": 1}.get(o.name.split("_")[0], 1)
	for i in range(len(o.data.polygons)):
		a.data[i].value = pid
	o.data.materials.clear()
sel(lo_parts[0])
for o in lo_parts[1:]:
	o.select_set(True)
bpy.ops.object.join()
lo = bpy.context.object
lo.name = lo.data.name = GAME_NAME
for p in lo.data.polygons:  # smooth: a flat face splits every point it uses in the export
	p.use_smooth = True
for nm in ("sharp_edge", "sharp_face"):
	if nm in lo.data.attributes:
		lo.data.attributes.remove(lo.data.attributes[nm])
if lo.data.has_custom_normals:
	bpy.ops.mesh.customdata_custom_splitnormals_clear()
print("GAME tris", sum(len(p.vertices) - 2 for p in lo.data.polygons), "hands", fixed)
for u in list(lo.data.uv_layers):
	lo.data.uv_layers.remove(u)
atlas = lo.data.uv_layers.new(name="UVMap")
lo.data.uv_layers.active = atlas
# unwrapped on a smoothed copy (same points and corners): islands follow the big form, not the generated surface's
# noise, so far fewer seams (every seam splits points in the export)
sm = lo.copy()
sm.data = lo.data.copy()
sc.collection.objects.link(sm)
for mm in list(sm.modifiers):
	sm.modifiers.remove(mm)
smo = sm.modifiers.new("smooth", "SMOOTH")
smo.factor, smo.iterations = 1.0, UV_SMOOTH
sel(sm)
bpy.ops.object.modifier_apply(modifier="smooth")
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004, area_weight=0.0)
bpy.ops.object.mode_set(mode="OBJECT")
src_uv = sm.data.uv_layers.active.data
for i, d in enumerate(atlas.data):
	d.uv = src_uv[i].uv
bpy.data.objects.remove(sm, do_unlink=True)
sel(lo)
bm = bmesh.new()
bm.from_mesh(lo.data)
uvl = bm.loops.layers.uv.active
pl = bm.faces.layers.int.get("part")
for f in bm.faces:  # bigger islands for what the box shows closest
	k = 1.5 if f[pl] == 2 else 1.0
	for lp in f.loops:
		lp[uvl].uv = lp[uvl].uv * k
bm.to_mesh(lo.data)
bm.free()
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.pack_islands(margin=0.004, rotate=True, shape_method="CONCAVE")
bpy.ops.object.mode_set(mode="OBJECT")

# the full parts as emitters of their own colour, with the recess under the mask's lower edge one even shadow
def emitter(mat):
	m = mat.copy()
	t = m.node_tree
	bs = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
	src = bs.inputs["Base Color"].links[0].from_socket if bs.inputs["Base Color"].links else None
	em = t.nodes.new("ShaderNodeEmission")
	out = next(n for n in t.nodes if n.type == "OUTPUT_MATERIAL")
	geo = t.nodes.new("ShaderNodeNewGeometry")
	sxyz = t.nodes.new("ShaderNodeSeparateXYZ")
	t.links.new(geo.outputs["Position"], sxyz.inputs[0])

	def mn(op, a, b=None):
		n = t.nodes.new("ShaderNodeMath")
		n.operation = op
		for i, x in enumerate((a, b)):
			if x is None:
				continue
			if isinstance(x, (int, float)):
				n.inputs[i].default_value = x
			else:
				t.links.new(x, n.inputs[i])
		return n.outputs[0]

	ax = mn("ABSOLUTE", sxyz.outputs[0])
	z, y = sxyz.outputs[2], sxyz.outputs[1]
	# inside: below the mask's lower edge (z 0.45 at the chin, rising 1.3 per unit out), above the collar, within
	# the hood's opening, in front of the neck
	d = mn("MINIMUM", mn("SUBTRACT", mn("MULTIPLY_ADD", ax, 1.3, 0.452) if False else mn("ADD", mn("MULTIPLY", ax, 1.3), 0.452), z),
		mn("MINIMUM", mn("SUBTRACT", z, 0.425), mn("MINIMUM", mn("SUBTRACT", 0.105, ax), mn("SUBTRACT", -0.05, y))))
	fac = mn("MINIMUM", mn("MAXIMUM", mn("DIVIDE", d, 0.01), 0.0), 1.0)
	mix = t.nodes.new("ShaderNodeMix")
	mix.data_type = "RGBA"
	if src is not None:
		t.links.new(src, mix.inputs["A"])
	else:
		mix.inputs["A"].default_value = bs.inputs["Base Color"].default_value
	mix.inputs["B"].default_value = (*SHADOW, 1)
	t.links.new(fac, mix.inputs["Factor"])
	t.links.new(mix.outputs["Result"], em.inputs["Color"])
	for l in list(out.inputs["Surface"].links):
		t.links.remove(l)
	t.links.new(em.outputs[0], out.inputs["Surface"])
	return m


done = {}
for o in hi_parts:
	for i, m in enumerate(o.data.materials):
		if m.name not in done:
			done[m.name] = emitter(m)
		o.data.materials[i] = done[m.name]
sel(hi_parts[0])
for o in hi_parts[1:]:
	o.select_set(True)
bpy.ops.object.join()
hi = bpy.context.object
hi.name = "dense"
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
ml = bpy.data.materials.new("bake")
ml.use_nodes = True
tex = ml.node_tree.nodes.new("ShaderNodeTexImage")
ml.node_tree.nodes.active = tex
lo.data.materials.append(ml)
b = sc.render.bake
b.use_selected_to_active = True
b.cage_extrusion = 0.012
b.max_ray_distance = 0.04
b.margin = 8
sel(lo)
hi.select_set(True)
sel_lo = lo
for o in bpy.context.selected_objects:
	o.select_set(False)
hi.select_set(True)
lo.select_set(True)
bpy.context.view_layer.objects.active = lo
sc.world = sc.world or bpy.data.worlds.new("w")
sc.world.light_settings.distance = 0.08
for kind, typ, cs, samples in (("col", "EMIT", "sRGB", 4), ("nrm", "NORMAL", "Non-Color", 4), ("ao", "AO", "Non-Color", 64)):
	img = bpy.data.images.new("%s_%s" % (GAME_NAME, kind), BAKE_RES, BAKE_RES, alpha=False)
	img.colorspace_settings.name = cs
	img.generated_color = (0.5, 0.5, 1.0, 1.0) if kind == "nrm" else (0.0, 0.0, 0.0, 1.0)
	tex.image = img
	sc.cycles.samples = samples
	if typ == "NORMAL":
		b.normal_space = "TANGENT"
	bpy.ops.object.bake(type=typ)
	px = np.array(img.pixels[:], np.float32).reshape(BAKE_RES, BAKE_RES, 4)
	miss = px[..., 2] < 0.55 if kind == "nrm" else px[..., :3].max(-1) < 0.002
	print("BAKE MISSES", kind, int(miss.sum()))
	for _ in range(64):  # misses filled from the good pixels round them
		if not miss.any():
			break
		ok = ~miss
		acc = np.zeros_like(px[..., :3])
		cnt = np.zeros(miss.shape, np.float32)
		for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
			o2 = np.roll(ok, (dy, dx), (0, 1))
			acc += np.roll(px[..., :3], (dy, dx), (0, 1)) * o2[..., None]
			cnt += o2
		fill = miss & (cnt > 0)
		px[fill, :3] = acc[fill] / cnt[fill][:, None]
		miss &= ~fill
	if kind == "ao":
		px[..., :3] = 0.3 + 0.7 * px[..., :3]
	img.pixels = px.ravel()
	f = BAKE_RES // GAME_RES  # (a box filter down; a copy of a generated image would come out blank)
	low = px.reshape(GAME_RES, f, GAME_RES, f, 4).mean(axis=(1, 3))
	small = bpy.data.images.new("%s_%s_small" % (GAME_NAME, kind), GAME_RES, GAME_RES, alpha=False)
	small.colorspace_settings.name = cs
	small.pixels = low.ravel()
	small.filepath_raw = os.path.join(GAME_DIR, "%s_%s.png" % (GAME_NAME, kind))
	small.file_format = "PNG"
	small.save()
	print("BAKED", kind)
lo.data.materials.clear()
bpy.data.objects.remove(hi, do_unlink=True)
# no leg bones: their weights to the hips, then the bones gone
for g in list(lo.vertex_groups):
	if g.name.startswith(LEGS):
		idx = g.index
		for v in lo.data.vertices:
			for vg in v.groups:
				if vg.group == idx and vg.weight > 0:
					lo.vertex_groups["hips"].add([v.index], vg.weight, "ADD")
		lo.vertex_groups.remove(g)
for g in list(lo.vertex_groups):  # groups of no bone (the body's "shown")
	if g.name not in names:
		lo.vertex_groups.remove(g)
sel(arm)
bpy.ops.object.mode_set(mode="EDIT")
for e in list(arm.data.edit_bones):
	if e.name.startswith(LEGS):
		arm.data.edit_bones.remove(e)
bpy.ops.object.mode_set(mode="OBJECT")
for o in list(bpy.data.objects):
	if o not in (arm, lo):
		bpy.data.objects.remove(o, do_unlink=True)
lo.parent = arm
lo.matrix_parent_inverse = Matrix()
m = lo.modifiers.new("rig", "ARMATURE")
m.object = arm
# into BustView's units: figure z GAME_ZF on FOOT, scaled GAME_SC
arm.scale = (GAME_SC,) * 3
arm.location = (0, 0, GAME_FOOT - GAME_ZF * GAME_SC)
upd()
sel(arm)
lo.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for act, loop in ACTIONS.values():  # (the check action stays out of the game)
	pass
bpy.data.actions.remove(ACTIONS["head_turn"][0])
for o in bpy.context.selected_objects:
	o.select_set(False)
lo.select_set(True)
arm.select_set(True)
me = lo.data
uvd = me.uv_layers.active.data
# arms and hands flagged for BustView (its torso fades out at the box's edge, the arms lower, so a hand can come down
# over the box's rim): the UV's u carries 2 x q on top, q 8 on points mostly on an arm, else 0 (the shader takes it off again)
ARM_PARTS = ("upper_arm", "forearm", "hand", "finger", "thumb")
arm_gi = {g.index for g in lo.vertex_groups if g.name.startswith(ARM_PARTS)}
armq = []
for v in me.vertices:
	tot = sum(g.weight for g in v.groups)
	a = sum(g.weight for g in v.groups if g.group in arm_gi) / tot if tot > 0 else 0.0
	armq.append(8 if a >= 0.5 else 0)  # (on or off: a ramp would skew the tangents Godot makes from the UVs over a whole band; this way only one ring of triangles)
for l in me.loops:
	uvd[l.index].uv[0] += 2.0 * armq[l.vertex_index]
print("GAME arm points", sum(1 for q in armq if q >= 4))
print("GAME points", len(me.vertices), "with uv splits", len(set((l.vertex_index, round(uvd[l.index].uv[0], 5), round(uvd[l.index].uv[1], 5)) for l in me.loops)),
	"smooth", sum(p.use_smooth for p in me.polygons), "of", len(me.polygons), "custom normals", me.has_custom_normals,
	"attrs", [a.name for a in me.attributes], "uvs", [u.name for u in me.uv_layers])
path = os.path.join(GAME_DIR, GAME_NAME + ".glb")
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=True,
	export_animation_mode="ACTIONS", export_skins=True, export_texcoords=True, export_normals=True, export_tangents=False,  # (Godot makes the tangents on import)
	export_vertex_color="NONE", export_materials="NONE", export_apply=False, export_optimize_animation_size=True,
	export_force_sampling=False)
print("GAME wrote", path, os.path.getsize(path), "bytes;", len(arm.data.bones), "bones")
