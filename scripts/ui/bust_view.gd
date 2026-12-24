class_name BustView
extends SubViewportContainer
## The speaker standing over the event box (the user, 2026-12-23: "We need character models in instead of just simple
## sillouhettes", then "The animated models should go here when they talk to you", an arch drawn over the box): a
## head-and-shoulders model (tools/build_busts.py, keyed in Blender: idle, talk, react) drawn as a hologram in the
## speaker's colour (shaders/bust_holo.gdshader) in ONE small transparent view, made only while a box with a speaker is
## open: one model in memory at a time, freed and the view dropped to 2x2 by clear().
##
## The talk box drives it: show_speaker(kind, col) when it opens, talking(true/false) while the text types,
## react() when a choice is taken, open_k(k) with its unfold, clear() when it has folded away.
##
## v2 busts (tools/build_bust_v2.py: modelled properly, maps baked from a dense model) come with <name>_col.png,
## _nrm.png and _ao.png beside the glb; the shader reads those instead of the vertex colours. Every model is framed by
## its own size (_fit): the cut at FOOT on the box's edge, the top of its headdress and its width inside the stage
## (the talk box's stage is about square, 390x400 units at most: a785's numbers).
##
## Rigged speakers (2026-12-23, the coordinator's pattern for the cast: a figure in parts on a jointed body with real
## fingers, every action keyed in Blender; tools/build_ossuren_rig.py) come as <name>_rig.glb beside the old bust and
## are drawn instead of it when there. `-- --old-busts` draws the old busts (they stay in place). Their beats: hail
## once as the box opens; while the text types, short gestures one after another in any order (GESTURES, never the
## same twice running); offer once when the first line is done and the choices come in; react (the reply) when one
## is taken; idle between. Each gesture starts and ends on the rest pose, so any can follow any.

const SHADER := preload("res://shaders/bust_holo.gdshader")
const DIR := "res://assets/models/busts/%s.glb"
const MAPS := "res://assets/models/busts/%s_%s.png"
## Which model a speaker wears: the talk box's bust or voice names (houses by name). Officers are "<house> patrol"
## (the box's who); the highliners' keeper comes as "Highliner" (the first word of "Highliner Authority").
const MODELS := {"pirate": "pirate", "Karst": "karst", "karst": "karst", "Ossuren": "ossuren", "Vael": "vael",
	"Nacre": "nacre", "Karst patrol": "karst_officer", "Ossuren patrol": "ossuren_officer", "Vael patrol": "vael_officer",
	"Nacre patrol": "nacre_officer", "keeper": "keeper", "Highliner": "keeper", "Corith": "corith",
	"Imperial": "corith", "Corith patrol": "corith", "Imperial patrol": "corith"}
const FOV := 21.0
const FOOT := 0.055 # model metres: the height cut by the stage's foot (the box's top edge), about mid chest
const FRAME_H := 0.54 # metres of figure the view's height holds when no model is loaded; a model sets its own (_fit)
const ROOM := 0.015 # metres kept clear over the top and at the sides
const YAW := -14.0 # degrees: turned a little, so the form reads
const YAW_OF := {"karst": -5.0} # (nearly square on: both his stacks stand clear of the helm, as in his picture)
## What glows on a speaker in a colour of its own (the rest of the hologram is one colour), and how far its rims and
## highlights go to white.
const GLOW := {"karst": Color(1.0, 0.4, 0.06), "karst_officer": Color(1.0, 0.4, 0.06), "keeper": Color(0.2, 0.95, 0.8)}
const PALE := {"karst": 0.35, "karst_officer": 0.35}
const GESTURES := ["nod", "wave", "shift", "offer"] # a rigged speaker's talk, chained
## Where a rigged speaker's head ends (model metres; tools/build_ossuren_rig.py: the hood's top, 0.77 in the figure, at
## GAME_ZF and GAME_SC). The view frames FOOT up to the head and SPILL of what stands over it (the frame's arch, its
## finials): the rest runs on up past the stage toward the screen's top (`over`), so the speaker is framed by its head
## and shoulders, not by its tallest ornament (the coordinator, 2026-12-23: 1.5-1.7x bigger).
const HEAD_TOP := {"ossuren_rig": 0.45, "vael": 0.505, "vael_officer": 0.57, "karst": 0.55, "nacre": 0.52, "keeper": 0.52} # (the top of the head or helm: the glass point and ring over it spill past the stage)
const SPILL := 0.45
## Drawn larger than the frame above gives, the top of the view (the screen's top, under the projector) held where it
## is, so the figure starts lower and the box covers more of the chest (the coordinator, 2026-12-23, of the Vael with
## generated heads and bodies: "Bigger in the box: head about 1.3x the present; it may start lower ... the glass point
## must stay on screen, under the projector").
const ZOOM := {"vael": 1.3, "vael_officer": 1.3, "karst": 1.3, "nacre": 1.3, "keeper": 1.2}
## UI units more the talk box lets such a speaker's view run down over its rim (on top of its HANG), so the collar and
## shoulders show over the middle of the box's top row, between the name and the house (the trader's tall collar
## needs the most; the officer's pauldrons are wide, so less).
const SINK := {"vael": 30.0, "vael_officer": 12.0, "karst": 12.0, "nacre": 24.0, "keeper": 8.0}


## The extra drop over the box's rim this speaker takes (TalkBox adds it to its HANG).
func sink() -> float:
	return float(SINK.get(_kind, 0.0)) if _model != null else 0.0
## Rigged models instead of the old busts where there are both (off with `-- --old-busts`).
static var rigged := not ("--old-busts" in OS.get_cmdline_user_args())

var vp: SubViewport
var cam: Camera3D
var _model: Node3D
var _anim: AnimationPlayer
var _mat: ShaderMaterial
var _kind := ""
var _talking := false
var _reacting := false
var _frame_h := FRAME_H
var _half_w := 0.0 # the model's widest reach from the middle, as turned (0: fit the height only)
var _gestures := false # a rigged model: hail, gestures, offer, react
var _busy := "" # the one-shot action playing ("" in idle)
var _last := ""
var _spoke := false # the text has typed once since the box opened
var _offered := false
var _owed := false # a line was spoken while another action played: one gesture still owed for it
var _replied := false # a choice was taken: no more offers
## Share of the view's height the talk box gives under FOOT (its clip reaches that far over the box's rim): the torso
## still ends at FOOT (the shader's fade), arms and hands may come down into it.
var hang := 0.0:
	set(v):
		hang = clampf(v, 0.0, 0.5)
		if cam != null:
			_frame()
## Share of the view's height over the stage (up to the screen's top): only what stands over the head reaches into it.
var over := 0.0:
	set(v):
		over = clampf(v, 0.0, 0.6)
		if cam != null:
			_frame()
## Share of the view's height the box's real top edge stands over FOOT (a box taller than the standard one: the speaker
## keeps its size and place and the box covers its foot): the torso ends there.
var lift := 0.0:
	set(v):
		lift = clampf(v, 0.0, 0.9)
		if cam != null:
			_frame()
var _top := FOOT + FRAME_H # the model's top (model metres)


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	# (2x on dense phone screens, as the trade desk: at 2x the 4x buffers were ~6 MB while the box is open)
	vp.msaa_3d = Viewport.MSAA_2X if DisplayServer.screen_get_scale() >= 1.75 else Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(vp)
	self_modulate = Color(1, 1, 1, 0.9) # (the hologram's see-through, for the whole figure at once)
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 0.1
	cam.far = 10.0
	vp.add_child(cam)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_frame()


func has_model() -> bool:
	return _model != null


## Loads kind's model (freeing any other) in colour col. Unknown kinds show nothing (has_model() false).
func show_speaker(kind: String, col: Color) -> void:
	_mat.set_shader_parameter("col", col)
	var file := String(MODELS.get(kind, ""))
	if rigged and file != "" and ResourceLoader.exists(DIR % (file + "_rig")):
		file += "_rig"
	if file == _kind and _model != null:
		_spoke = false
		_offered = false
		_idle()
		return
	_free_model()
	_kind = file
	_mat.set_shader_parameter("glow_col", GLOW.get(file, Color(0, 0, 0, 0)))
	_mat.set_shader_parameter("pale", PALE.get(file, 0.6))
	if file == "" or not ResourceLoader.exists(DIR % file):
		return
	stretch = true
	_model = (load(DIR % file) as PackedScene).instantiate()
	_model.rotation_degrees.y = float(YAW_OF.get(file, YAW))
	vp.add_child(_model)
	for m in _model.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_override = _mat
	var tex := ResourceLoader.exists(MAPS % [file, "col"])
	_mat.set_shader_parameter("use_tex", tex)
	for k in ["col", "nrm", "ao"]:
		_mat.set_shader_parameter(k + "_tex", load(MAPS % [file, k]) if tex else null)
	var shade := not tex and ResourceLoader.exists(MAPS % [file, "shade"]) # (generated parts: the picture's own shading)
	_mat.set_shader_parameter("use_shade", shade)
	_mat.set_shader_parameter("shade_tex", load(MAPS % [file, "shade"]) if shade else null)
	_fit()
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_gestures = _anim != null and _anim.has_animation("nod")
	if _anim != null:
		for n in _anim.get_animation_list():
			_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR if n in ["idle", "talk"] else Animation.LOOP_NONE
		_anim.animation_finished.connect(_on_finished)
	_talking = false
	_reacting = false
	_busy = ""
	_last = ""
	_spoke = false
	_offered = false
	_owed = false
	_replied = false
	if _gestures and _anim.has_animation("hail"):
		_once("hail", 0.2)
	else:
		_idle()


## While the text types: the talk loop (a rigged model: gestures one after another); done: back to idle (a rigged
## model: the gesture under way finishes, then the offer if the choices are coming in for the first time).
func talking(on: bool) -> void:
	_talking = on
	if on:
		_spoke = true
		_owed = true
	if _gestures:
		if _busy == "" and not _reacting:
			_next()
		return
	if not _reacting:
		_play("talk" if on else "idle", 0.25)


## A choice was taken: the reaction once, then idle.
func react() -> void:
	_reacting = true
	_talking = false
	if _gestures:
		_offered = true # (no offer after a choice)
		_replied = true
		_once("react", 0.15)
		return
	_play("react", 0.12)


## The box's unfold (0 folded .. 1 open): the figure rises out of its top edge with it.
func open_k(k: float) -> void:
	_mat.set_shader_parameter("open", clampf(k, 0.0, 1.0))


## Frees the model and drops the view to 2x2, so nothing is held while no box is open.
func clear() -> void:
	_free_model()
	_kind = ""
	stretch = false
	vp.size = Vector2i(2, 2)


func _free_model() -> void:
	if _model != null:
		_model.queue_free()
	_model = null
	_anim = null
	for k in ["col", "nrm", "ao", "shade"]:
		_mat.set_shader_parameter(k + "_tex", null)


## The model's top and width as turned (its meshes' boxes at rest): the view holds from FOOT to the top, or wider.
func _fit() -> void:
	var top := FOOT + FRAME_H
	var half := 0.0
	var first := true
	for m in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var box: AABB = mi.get_aabb()
		var tf: Transform3D = _model.transform * _rel(mi)
		for i in 8:
			var p: Vector3 = tf * box.get_endpoint(i)
			top = p.y if first else maxf(top, p.y)
			half = maxf(half, absf(p.x))
			first = false
	_top = top
	if HEAD_TOP.has(_kind): # (framed by the head and shoulders: the ornament over it may run on past the stage)
		var ht: float = HEAD_TOP[_kind]
		top = minf(top, ht + SPILL * (top - ht))
	_frame_h = maxf(top + ROOM - FOOT, 0.3)
	_mat.set_shader_parameter("top", _top)
	_half_w = half + ROOM
	_frame()


func _rel(n: Node3D) -> Transform3D:
	var t := Transform3D()
	while n != null and n != _model:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


func _idle() -> void:
	_play("idle", 0.3)


func _play(n: String, blend: float) -> void:
	if _anim != null and _anim.has_animation(n):
		_anim.play(n, blend)


func _on_finished(n: StringName) -> void:
	if _gestures:
		if String(n) != _busy:
			return
		_busy = ""
		if n == &"react":
			_reacting = false
		_next()
		return
	if n == &"react":
		_reacting = false
		_play("talk" if _talking else "idle", 0.3)


## A rigged model's next beat: a gesture while the text types (never the one just played), the offer once after the
## first line, else idle.
func _next() -> void:
	if _talking or _owed:
		_owed = false
		var pick: Array = GESTURES.filter(func(g: String) -> bool:
			return g != _last and _anim.has_animation(g) and (g != "offer" or (_offered and not _replied))) # (the offer has its own beat first; none after a choice)
		if not pick.is_empty():
			_once(String(pick[randi() % pick.size()]), 0.25)
			return
	elif _spoke and not _offered and _anim.has_animation("offer"):
		_offered = true
		_once("offer", 0.25)
		return
	_idle()


func _once(n: String, blend: float) -> void:
	_busy = n
	_last = n
	_play(n, blend)


## The camera frames the figure from FOOT up: _frame_h metres in the view's height, more if its width needs it.
func _frame() -> void:
	var aspect := 1.0
	if size.x > 1.0 and size.y > 1.0:
		aspect = size.x / size.y
	var share := maxf(1.0 - hang - over, 0.2) # (the stage's own share of the view)
	var h := maxf(_frame_h / share, _half_w * 2.0 / aspect) # (the whole view: the hang under FOOT and the room over the stage)
	var base := FOOT - h * hang # (the view's foot)
	var z: float = ZOOM.get(_kind, 1.0)
	if z != 1.0: # (the view's top kept over the model's top by the same share of the screen, the rest shrunk)
		var t := base + h
		h /= z
		base = _top + (t - _top) / z - h
	var under := h * hang
	var look := Vector3(0.0, base + h * 0.5, 0.0)
	# the torso ends at the box's edge, arms and hands fade out over the hang's lower part
	var edge := base + under + lift * h
	var soft := 0.006
	if z != 1.0 and lift == 0.0: # (drawn larger, it starts lower: the body runs on down over the box's rim to the view's
		# foot, over the middle of the box's top row, so the collar and shoulders show)
		edge = base + under * 0.3
		soft = under * 0.24 # (and thins out into the box, no hard edge)
	_mat.set_shader_parameter("fade_lo", edge - soft if hang > 0.0 else -0.2)
	_mat.set_shader_parameter("fade_hi", edge + soft * 0.7 if hang > 0.0 else -0.1)
	_mat.set_shader_parameter("arm_lo", edge - under * 0.95 if hang > 0.0 else -0.2)
	_mat.set_shader_parameter("arm_hi", edge - under * 0.35 if hang > 0.0 else -0.1)
	var d := h * 0.5 / tan(deg_to_rad(FOV * 0.5))
	var dir := Vector3(0.0, 0.06, 1.0).normalized()
	# (a transform, not look_at: this runs before the camera is in the tree)
	cam.transform = Transform3D(Basis(), look + dir * d).looking_at(look, Vector3.UP)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and cam != null:
		_frame()
	if what == NOTIFICATION_VISIBILITY_CHANGED and vp != null and not is_visible_in_tree():
		stretch = false
		vp.size = Vector2i(2, 2)
	elif what == NOTIFICATION_VISIBILITY_CHANGED and vp != null and _model != null:
		stretch = true
