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

const SHADER := preload("res://shaders/bust_holo.gdshader")
const DIR := "res://assets/models/busts/%s.glb"
## Which model a speaker wears: the talk box's bust or voice names (houses by name). Officers are "<house> patrol"
## (the box's who); the highliners' keeper comes as "Highliner" (the first word of "Highliner Authority").
const MODELS := {"pirate": "pirate", "Karst": "karst", "karst": "karst", "Ossuren": "ossuren", "Vael": "vael",
	"Nacre": "nacre", "Karst patrol": "karst_officer", "Ossuren patrol": "ossuren_officer", "Vael patrol": "vael_officer",
	"Nacre patrol": "nacre_officer", "keeper": "keeper", "Highliner": "keeper", "Corith": "corith",
	"Imperial": "corith", "Corith patrol": "corith", "Imperial patrol": "corith"}
const FOV := 21.0
const LOOK_AT := Vector3(0.0, 0.325, 0.0) # the figure's middle (model metres: the cut at y 0, the head's top ~0.6)
const FRAME_H := 0.54 # metres of figure the view's height holds: the head and the full shoulders fill the stage
const YAW := -14.0 # degrees: turned a little, so the form reads

var vp: SubViewport
var cam: Camera3D
var _model: Node3D
var _anim: AnimationPlayer
var _mat: ShaderMaterial
var _kind := ""
var _talking := false
var _reacting := false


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


func _idle() -> void:
	_play("idle", 0.3)


func _play(n: String, blend: float) -> void:
	if _anim != null and _anim.has_animation(n):
		_anim.play(n, blend)


func _on_finished(n: StringName) -> void:
	if n == &"react":
		_reacting = false
		_play("talk" if _talking else "idle", 0.3)


## The camera frames FRAME_H metres of figure in the view's height round LOOK_AT, a little above its eyes' level.
func _frame() -> void:
	var d := FRAME_H * 0.5 / tan(deg_to_rad(FOV * 0.5))
	var dir := Vector3(0.0, 0.06, 1.0).normalized()
	# (a transform, not look_at: this runs before the camera is in the tree)
	cam.transform = Transform3D(Basis(), LOOK_AT + dir * d).looking_at(LOOK_AT, Vector3.UP)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and vp != null and not is_visible_in_tree():
		stretch = false
		vp.size = Vector2i(2, 2)
	elif what == NOTIFICATION_VISIBILITY_CHANGED and vp != null and _model != null:
		stretch = true
