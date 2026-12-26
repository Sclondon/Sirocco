class_name HoloStage
extends SubViewportContainer
## One small 3D view laid over a part of the trade screen: all of the market's goods holograms in ONE viewport
## (each floats and turns over its bay's spot), or one ship model turning in the shipyard. One viewport per screen,
## not one per good, so a phone draws a single extra view. Transparent, so the skin's art shows behind.

const HOLO := preload("res://shaders/hologram.gdshader")
const DEPTH := 20.0
const PALETTE := "res://assets/models/goods/goods_palette.png" # every good's colours (tools/build_goods.py)

var vp: SubViewport
var cam: Camera3D
var _items: Array[Node3D] = []   # goods pivots, or [ship pivot]
var _mats: Array = []            # per good: [model materials..., base, beam]
var _spots: Array = []           # per good: [centre in this control, size]
var _picked := -1
var _glow := Color(0.5, 0.9, 1.0)
var _ship_mode := false
var _ship_model: Node3D
var _ship_box := AABB()
var _t := 0.0


var _dims := {} # slot -> brightness from place()


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(vp)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 10.0
	cam.rotation_degrees = Vector3(-14, 0, 0)
	cam.position = cam.basis.z * DEPTH
	vp.add_child(cam)
	resized.connect(_layout)


## Hidden, the view holds no picture (memory on phones): a SubViewport keeps its colour and depth allocated until its
## size changes, so it drops to 2x2 and stretches back to full size when shown again, before it draws.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and vp != null:
		if is_visible_in_tree():
			_fit_shrink()
			stretch = true
		else:
			stretch = false
			vp.size = Vector2i(2, 2)


## The goods holograms: one per entry of `names` (Data.GOODS names); a missing model shows as a crate.
## Goods that swing to and fro about their best side instead of turning round (radians either way; 0 faces the
## camera with the model's front), and goods with a rim light ([strength, model-space side it favours]): Labor's
## worker reads in profile and as a silhouette (the coordinator, 2026-12-23).
const SWING := {"labor": 0.61}
const RIM := {"labor": [4.0, Vector3(1, 0, 0)]}


func set_goods(names: Array, glow: Color) -> void:
	begin_goods(names, glow)
	goods_step(-1)


## The same as set_goods, built a few at a time (the port is built over frames on the approach, PortUI.build_step):
## begin_goods notes the list and builds nothing; each goods_step(usec) builds goods until that much time has gone
## (at least one; -1 all) and says whether all are in. Until then place() skips the ones not yet made.
## The palette and the models are read on a loader thread from begin_goods (the palette is a Basis map: read on the
## main thread it took ~15 ms after the port had been freed, and each model's first read 3-8 ms); a step whose next
## file is still loading returns at once (-1 waits for it).
var _pending: Array = []
var _palette: Texture2D


func begin_goods(names: Array, glow: Color) -> void:
	_clear()
	_ship_mode = false
	_glow = glow
	_pending = names.duplicate()
	_palette = null
	for p in [PALETTE] + _pending.map(_model_path):
		if not ResourceLoader.has_cached(p):
			ResourceLoader.load_threaded_request(p)


static func _model_path(nm: String) -> String:
	var path := "res://assets/models/goods/%s.glb" % nm.to_lower()
	return path if ResourceLoader.exists(path) else "res://assets/models/goods/crate.glb"


## The file, or null while it is still loading (usec >= 0); -1 waits for it.
static func _got(path: String, usec: int) -> Resource:
	var st := ResourceLoader.load_threaded_get_status(path)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if usec >= 0:
			return null
		return ResourceLoader.load_threaded_get(path)
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		return ResourceLoader.load_threaded_get(path)
	return load(path) # (cached, never requested, or failed: the plain way)


func goods_step(usec: int) -> bool:
	var until := Time.get_ticks_usec() + usec
	if _palette == null:
		_palette = _got(PALETTE, usec)
		if _palette == null:
			return false
	while _items.size() < _pending.size():
		var scene := _got(_model_path(String(_pending[_items.size()])), usec) as PackedScene
		if scene == null:
			return false
		_add_good(_items.size(), String(_pending[_items.size()]), scene)
		if usec >= 0 and Time.get_ticks_usec() >= until:
			break
	return goods_done()


func goods_done() -> bool:
	return _ship_mode or _items.size() >= _pending.size()


func _add_good(i: int, nm: String, scene: PackedScene) -> void:
	var model: Node3D = scene.instantiate()
	var pivot := Node3D.new()
	var spin := Node3D.new()
	spin.name = "Spin"
	pivot.add_child(spin)
	spin.add_child(model)
	var mats: Array = []
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("Marble"): # a spice marble keeps its own glass and swirl (marble.gdshader): no scanlines
			continue
		var m := ShaderMaterial.new()
		m.shader = HOLO
		m.set_shader_parameter("seed", i * 0.37)
		var key := nm.to_lower()
		if RIM.has(key):
			m.set_shader_parameter("rim_k", RIM[key][0])
			m.set_shader_parameter("rim_dir", RIM[key][1])
		mi.material_override = m
		mats.append(m)
	# projector: a glowing disc under it and a faint beam
	var disc := MeshInstance3D.new()
	disc.mesh = _disc_mesh()
	disc.position.y = -0.04
	var dm := ShaderMaterial.new()
	dm.shader = HOLO
	dm.set_shader_parameter("mode", 1.0)
	dm.set_shader_parameter("seed", i * 0.37)
	disc.material_override = dm
	pivot.add_child(disc)
	var beam := MeshInstance3D.new()
	beam.mesh = _beam_mesh()
	beam.position.y = 0.55
	var bm := ShaderMaterial.new()
	bm.shader = HOLO
	bm.set_shader_parameter("mode", 2.0)
	bm.set_shader_parameter("seed", i * 0.37)
	# drawn after the good: the shader writes depth, so a beam drawn first hid whatever stood inside it
	# (a heap in a bowl, a bolt of silk) whenever the sort put it ahead
	bm.render_priority = 1
	beam.material_override = bm
	pivot.add_child(beam)
	mats.append(dm)
	mats.append(bm)
	spin.rotation.y = i * 0.9
	pivot.set_meta("swing", float(SWING.get(nm.to_lower(), 0.0)))
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("albedo", _palette)
		m.set_shader_parameter("glow_col", _glow)
	vp.add_child(pivot)
	_items.append(pivot)
	_mats.append(mats)
	_spots.append([Vector2.ZERO, 0.0])


## One more hologram of good nm (a slot index), made on the spot when every copy of it is in use (TradeExchange: many
## cards of one good at once). The model file is already loaded, so this is an instance of it: its meshes are shared,
## only its few materials are new (the same shader: no new program); ~1 ms. -1 before the goods are in.
func add_copy(nm: String) -> int:
	if _ship_mode or _palette == null or not goods_done():
		return -1
	var scene := load(_model_path(nm)) as PackedScene
	if scene == null:
		return -1
	_add_good(_items.size(), nm, scene)
	return _items.size() - 1


## Lets go of every hologram from slot n on (the copies add_copy made), back to the first n.
func trim(n: int) -> void:
	while _items.size() > n and not _ship_mode:
		var it: Node3D = _items.pop_back()
		it.queue_free()
		_mats.pop_back()
		_spots.pop_back()
		_dims.erase(_items.size())


## The projector's disc and beam: one mesh each for every good on every stage (they were made per good).
static var _disc: PlaneMesh
static var _beam: CylinderMesh


static func _disc_mesh() -> PlaneMesh:
	if _disc == null:
		_disc = PlaneMesh.new()
		_disc.size = Vector2(1.5, 1.5)
	return _disc


static func _beam_mesh() -> CylinderMesh:
	if _beam == null:
		_beam = CylinderMesh.new()
		_beam.top_radius = 0.62
		_beam.bottom_radius = 0.5
		_beam.height = 1.1
		_beam.cap_top = false
		_beam.cap_bottom = false
		_beam.radial_segments = 20
	return _beam


func set_glow(c: Color) -> void:
	_glow = c
	for mats in _mats:
		for m: ShaderMaterial in mats:
			m.set_shader_parameter("glow_col", c)


## Where good i's hologram stands: a spot centred at `centre` (this control's coordinates), `size` tall.
## dim: the model's brightness (1 as it is; the trade screen dims the planet's cards behind a row being sold).
func place(i: int, centre: Vector2, size_ui: float, dim := 1.0) -> void:
	if i < 0 or i >= _spots.size():
		return
	_dims[i] = dim
	_spots[i] = [centre, size_ui]
	if not _lay_due: # (the exchange places ~20 a frame: laid out once, after the last)
		_lay_due = true
		_lay_later.call_deferred()


var _lay_due := false


func _lay_later() -> void:
	_lay_due = false
	_layout()


func pick(i: int) -> void:
	_picked = i


## One ship, solid and lit, turning in the middle of the view; `from` slides it in from that side (-1, 0, 1).
func set_ship(model: Node3D, from := 0) -> void:
	if not _ship_mode:
		_clear()
		_ship_mode = true
		var we := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_CLEAR_COLOR
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.75, 0.7, 0.65)
		e.ambient_light_energy = 0.7
		we.environment = e
		vp.add_child(we)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-45, 35, 0)
		sun.light_energy = 1.5
		sun.light_color = Color(1.0, 0.92, 0.82)
		vp.add_child(sun)
		var rim := DirectionalLight3D.new()
		rim.rotation_degrees = Vector3(-20, 200, 0)
		rim.light_energy = 0.7
		rim.light_color = Color(0.7, 0.8, 1.0)
		vp.add_child(rim)
	var old_spin := 0.8
	for it in _items:
		old_spin = (it.get_node("Spin") as Node3D).rotation.y
		it.queue_free()
	_items.clear()
	var pivot := Node3D.new()
	var spin := Node3D.new()
	spin.name = "Spin"
	pivot.add_child(spin)
	# frame every hull to the same size: its longest side fills ~65% of the view's height, more on a wide view
	spin.add_child(model)
	_ship_model = model
	_ship_box = _aabb(model)
	_fit_ship()
	spin.rotation.y = old_spin
	vp.add_child(pivot)
	_items.append(pivot)
	pivot.position = Vector3(float(from) * cam.size * 1.2, 0, 0)
	if from != 0:
		create_tween().tween_property(pivot, "position:x", 0.0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var p: Node = mi
		while p != null and p != n:
			if p is Node3D:
				t = (p as Node3D).transform * t
			p = p.get_parent()
		var b := t * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


func _clear() -> void:
	for c in vp.get_children():
		if c != cam:
			c.queue_free()
	_items.clear()
	_mats.clear()
	_spots.clear()


func _fit_ship() -> void:
	if _ship_model == null or not is_instance_valid(_ship_model):
		return
	var longest := maxf(_ship_box.size.x, maxf(_ship_box.size.y, _ship_box.size.z))
	var raw := size.x / size.y if size.y > 1.0 else 1.5
	var want := minf(cam.size * 0.65 * clampf(raw, 1.0, 1.8), cam.size * raw * 0.8)
	_ship_model.scale = Vector3.ONE * (want / maxf(0.01, longest))
	_ship_model.position = -_ship_box.get_center() * _ship_model.scale.x


## A stretched view is sized in UI units (720 across), not pixels: on a 390-wide 1x screen (0.54 px a unit) the
## exchange's view was 752x1024, colour and depth 5.9 MB, for ~406x553 pixels shown. So it renders at a whole
## fraction of the units nearest the pixels (2 there: 376x512, 1.5 MB); at 1 px a unit or more (phones at 2-3x) as before.
##
## Over a plain Control (the exchange's holder) the fraction need not be whole: held sideways the UI is 2770 units
## across 1688 pixels (0.61 px a unit at 844x390, 2x), where the whole fraction is 1 and the view was 1718x1252 for
## 1046x762 pixels shown, colour and depth 16 MB, half the gap between sideways and upright while docked. There the
## stage is sized to its holder times f and scaled back up by 1/f, f the pixels a unit times SUPER (the exchange
## places the models through the stage's own transform every frame, so they stand where they did); never more
## than the whole fraction, so upright (f 1, or 1/2 at 1x) nothing changes.
const SUPER := 1.3 # view pixels per pixel shown (the models' edges are not multisampled: at 1 they came out visibly
# more jagged than at the 1.64 they had sideways)
var _par: Control


func _fit_shrink() -> void:
	if not is_inside_tree():
		return
	var ppu := maxf(get_viewport().get_final_transform().get_scale().x, 0.01)
	var k := clampi(floori(1.0 / ppu + 0.2), 1, 4)
	var par := get_parent() as Control
	if par == null or par is Container:
		if stretch_shrink != k:
			stretch_shrink = k
		return
	if _par != par:
		_par = par
		par.resized.connect(_fit_shrink)
		get_viewport().size_changed.connect(_fit_shrink)
	var f := minf(1.0 / k, SUPER * maxf((get_viewport().get_final_transform() * par.get_global_transform_with_canvas()).get_scale().x, 0.05))
	if stretch_shrink != 1:
		stretch_shrink = 1
	if anchor_right != 0.0 or anchor_bottom != 0.0:
		set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	scale = Vector2.ONE / f
	size = par.size * f


func _layout() -> void:
	_fit_shrink()
	if _ship_mode:
		_fit_ship()
		return
	if size.y <= 0.0:
		return
	# keep the view's world height fixed; work out world units per UI unit
	var per := cam.size / size.y
	for i in _items.size():
		var c: Vector2 = _spots[i][0]
		var s: float = _spots[i][1]
		if s <= 0.0:
			_items[i].visible = false
			continue
		_items[i].visible = true
		var off := (c - size * 0.5) * per
		# orthographic: a move on screen is a move along the camera's right and up axes
		var at := cam.basis.x * off.x - cam.basis.y * off.y
		_items[i].position = at + Vector3(0, -s * per * 0.42, 0)
		_items[i].set_meta("scale", s * per * 0.85)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	for i in _items.size():
		var it := _items[i]
		var spin := it.get_node("Spin") as Node3D
		var sw := float(it.get_meta("swing", 0.0))
		if sw > 0.0:
			spin.rotation.y = sw * sin(_t * 0.7 + i)
		else:
			spin.rotation.y += delta * (0.5 if _ship_mode else 0.7)
		if _ship_mode:
			continue
		var want: float = float(it.get_meta("scale", 1.0)) * (1.1 if i == _picked else 1.0)
		var s := lerpf(it.scale.x, want, minf(1.0, delta * 10.0)) if it.scale.x > 0.001 else want
		it.scale = Vector3.ONE * s
		spin.position.y = 0.08 + 0.05 * sin(_t * 1.6 + i)
		var b := (1.3 if i == _picked else 0.92) * float(_dims.get(i, 1.0))
		for m: ShaderMaterial in _mats[i]:
			m.set_shader_parameter("bright", b)
