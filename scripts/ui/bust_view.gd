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


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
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
	if file == _kind and _model != null:
		_idle()
		return
	_free_model()
	_kind = file
	if file == "" or not ResourceLoader.exists(DIR % file):
		return
	stretch = true
	_model = (load(DIR % file) as PackedScene).instantiate()
	_model.rotation_degrees.y = YAW
	vp.add_child(_model)
	for m in _model.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_override = _mat
	var tex := ResourceLoader.exists(MAPS % [file, "col"])
	_mat.set_shader_parameter("use_tex", tex)
	for k in ["col", "nrm", "ao"]:
		_mat.set_shader_parameter(k + "_tex", load(MAPS % [file, k]) if tex else null)
	_fit()
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		for n in ["idle", "talk"]:
			if _anim.has_animation(n):
				_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_anim.animation_finished.connect(_on_finished)
	_talking = false
	_reacting = false
	_idle()


## While the text types: the talk loop; done: back to idle (the next breath).
func talking(on: bool) -> void:
	_talking = on
	if not _reacting:
		_play("talk" if on else "idle", 0.25)


## A choice was taken: the reaction once, then idle.
func react() -> void:
	_reacting = true
	_talking = false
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
	for k in ["col", "nrm", "ao"]:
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
	_frame_h = maxf(top + ROOM - FOOT, 0.3)
	_mat.set_shader_parameter("top", top)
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
	if n == &"react":
		_reacting = false
		_play("talk" if _talking else "idle", 0.3)


## The camera frames the figure from FOOT up: _frame_h metres in the view's height, more if its width needs it.
func _frame() -> void:
	var aspect := 1.0
	if size.x > 1.0 and size.y > 1.0:
		aspect = size.x / size.y
	var h := maxf(_frame_h, _half_w * 2.0 / aspect)
	var look := Vector3(0.0, FOOT + h * 0.5, 0.0)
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
