class_name YardDesk
extends Control
## The shipyard and ships pages in the 3D trade desk's make (the user's yes, 2026-12-23, through the coordinator: "so
## they match the 3D trade desk"). The desk stays below on every page (its three keys, the globe, the crest's coin and
## money, leave); the tray, where the hand lies on the trade page, is the page's own work surface.
## mode 1, the shipyard: your ship as a hologram over the open planet, slowly turning, its part slots as roundels on its
## projector's ring (fitted ones lit). The parts this port sells lie in the tray as plates (symbol, name, price; short
## of money: dimmed, the price red). A tap on one shows it on the ship (its roundel in the next free slot) with its one
## plain line on the deal line; accept buys it. A tap on a fitted roundel: its line and what it sells back for; accept
## sells it; a drag along the slots moves it (RunState.move_part). Parts are the only upgrades (the user, 2026-12-26: "the
## only way to upgrade should be those parts"): the ship ones (pale blue symbols, Cards.PARTS "ship") light their place on
## the hull, which turns to show it. A drag on the ship turns it.
## mode 2, ships: one hull at a time as a large hologram (arrows or a swipe for the next), its name on a cartouche, four
## gauges in the tray against yours (hold, shield, speed, guns), the price on the deal line; accept buys it. Hulls not
## sold here: a dark outline, with where they are sold.
## DeskHook asks keys_at() where leave and accept stand, can_accept() and accept(); leave() first drops a pick.
## Built in small steps (build_step, as TradeExchange). Layout and look Claude's picks (a first look for the user).

const ON := true # false: PortUI's old parts and ships pages
const HOLO := preload("res://shaders/hologram.gdshader")
const BRONZE := Color(0.93, 0.7, 0.38)
const INK := Color(1.0, 0.88, 0.62)
const TEAL := Color(0.45, 0.97, 0.87)
const PLATE_H := 112.0
const SPIN := 0.25 # rad/s
const RIM := 1.3 # the hologram ship's bright edge
const BIG := 1.4 # the ship's size in its view (1: the first look's)
const FACE := PI * 0.5 - 0.45 # ships page: each hull stands three-quarter on, swaying, so all show their length alike
const SWAY := 0.3
var _shade: TextureRect # a dark soft pool behind the ship, so the light reads in front of a bright world

var port: PortUI
var mode := 1
var _phase := 0
const _PHASES := 3

var _vp: SubViewport
var _cam: Camera3D
var _view: TextureRect
var _pivot: Node3D
var _spin: Node3D
var _model: Node3D
var _mats: Array = []
var _hmats: Array = [] # the ship's own hologram materials (their rim pulses while a part is picked)
var _shown := -2 # the hull on the hologram (-2 none)
var _locked := false
var _tray: Control # the plates (shipyard) or gauges (ships), over the desk's tray
var _plates: Array = [] # _Plate
var _gauges: _Gauges
var _over: _Over # drawn over the hologram: the slots' roundels, the cartouche, the line's words
var _anchors := {} # (the _spin node's space) where each ship part sits on the hull shown
var _turn_x := INF # shipyard: a finger turning the ship (its last x)
var _turned := -99999 # when it was last turned by hand (ms): it stands still a while after
var _grab := -1 # shipyard: the fitted slot under the finger ...
var _grab_from := Vector2.ZERO
var _grab_at := Vector2.ZERO # ... and where the finger is (local)
var _prev_b: Button
var _next_b: Button
var _sel := "" # a part picked: "buy:<id>" or "sell:<id>"
var _hulls: Array[int] = [] # every hull shown on the ships page (for sale here first, then the rest)
var _at := 0 # the hull shown (index into _hulls)
var _sig: Array = []
var _holo_r := Rect2() # (local) the hologram's area
var _line_y := 0.0 # (local) the deal line's height
var _wide := false # held sideways: the tray a column on the left, leave and accept stacked beside it (as the trade page)
var _mid_x := 0.0 # (local) the hologram's middle
var _hx := Vector2.ZERO # (local) the hologram area's left and right
var _keys: Array = [Vector2.ZERO, Vector2.ZERO] # (local) leave and accept
var _top := 0.0 # (local) the screen's top, past the page's own (the hologram stands over the world above the page)
var _swipe_x := INF
var _held := {} # glb path -> the hull models loaded ahead on a loader thread (the one shown and its neighbours)
var _pending := -1 # a hull waiting on its load before it is shown


func _init(m: int) -> void:
	mode = m
	name = "Shipyard" if m == 1 else "Ships"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func built() -> bool:
	return _phase >= _PHASES


func build_step(usec: int) -> bool:
	var t0 := Time.get_ticks_usec()
	while _phase < _PHASES:
		match _phase:
			0:
				_build_view()
			1:
				_build_over()
			2:
				_build_tray()
		_phase += 1
		if Time.get_ticks_usec() - t0 >= usec:
			break
	return built()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree() and not built():
		build_step(1 << 40)
	if what == NOTIFICATION_VISIBILITY_CHANGED and _vp != null:
		# hidden: the view holds no picture (as the desk's views)
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
		if not is_visible_in_tree():
			_vp.size = Vector2i(2, 2)
			_sig = []
			_view.size = Vector2.ZERO


func _build_view() -> void:
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.size = Vector2i(2, 2)
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 4.0
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.position = Vector3(0, 1.3, 6.0)
	_cam.rotation_degrees = Vector3(-12, 0, 0)
	_cam.current = true
	_vp.add_child(_cam)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_spin = Node3D.new()
	_spin.rotation.y = 0.8
	_pivot.add_child(_spin)
	for k in 2: # the projector's disc and faint beam (HoloStage's meshes)
		var mi := MeshInstance3D.new()
		mi.mesh = HoloStage._disc_mesh() if k == 0 else HoloStage._beam_mesh()
		var m := ShaderMaterial.new()
		m.shader = HOLO
		m.set_shader_parameter("mode", 1.0 if k == 0 else 2.0)
		if k == 1:
			m.render_priority = 1
		mi.material_override = m
		mi.scale = Vector3.ONE * 3.0 if k == 0 else Vector3(3.0, 2.4, 3.0)
		mi.position.y = -1.05 if k == 0 else 0.1
		_pivot.add_child(mi)
		_mats.append(m)
	add_child(_vp)
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_on_view_input)
	_shade = TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 64
	var gr := Gradient.new()
	gr.set_color(0, Color(0, 0, 0, 0.62))
	gr.set_color(1, Color(0, 0, 0, 0))
	gr.add_point(0.55, Color(0, 0, 0, 0.42))
	gt.gradient = gr
	_shade.texture = gt
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	add_child(_view)


func _build_over() -> void:
	_over = _Over.new()
	_over.page = self
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_over)
	# (the ship key that stood here, to the ship viewer's levels, went 2026-12-26: parts are the only upgrades)
	if mode == 2:
		_prev_b = _Arrow.new(-1)
		_next_b = _Arrow.new(1)
		for b: Button in [_prev_b, _next_b]:
			add_child(b)
		_prev_b.pressed.connect(func() -> void: _turn(-1))
		_next_b.pressed.connect(func() -> void: _turn(1))


func _build_tray() -> void:
	_tray = Control.new()
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tray)
	if mode == 2:
		_gauges = _Gauges.new()
		_gauges.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tray.add_child(_gauges)


func _run() -> RunState:
	return port.main.run if port != null and port.main != null else null


func _desk() -> TradeDesk:
	return port.get_node_or_null("TradeDesk") as TradeDesk if port != null else null


## Opened on a port: the hulls in order (for sale here, then the rest), yours shown first.
func open_at(p: int) -> void:
	_sel = ""
	_hulls.clear()
	var run := _run()
	if run == null:
		return
	for h in Data.HULLS.size():
		if bool(Data.HULLS[h].get("retired", false)):
			continue
		if Data.for_sale_at(h, p) or h == run.kind:
			_hulls.append(h)
	for h in Data.HULLS.size():
		if not _hulls.has(h) and not bool(Data.HULLS[h].get("retired", false)):
			_hulls.append(h)
	_at = maxi(0, _hulls.find(run.kind))
	_sig = []


func _process(delta: float) -> void:
	if not built() or not is_visible_in_tree() or _run() == null or port.planet < 0:
		return
	if _hulls.is_empty():
		open_at(port.planet)
	if mode == 2:
		_spin.rotation.y = FACE + SWAY * sin(Time.get_ticks_msec() / 1000.0 * 0.45)
	else:
		var at := picked_anchor()
		if at.is_finite() and _turn_x == INF and Time.get_ticks_msec() - _turned > 1500: # (its place turned to the front)
			_spin.rotation.y = lerp_angle(_spin.rotation.y, 0.5 - atan2(at.x, at.z), minf(1.0, delta * 4.0))
		elif _turn_x == INF and Time.get_ticks_msec() - _turned > 2500:
			_spin.rotation.y += delta * SPIN
	_lay()
	if mode == 1: # the part picked glows on the hull: the ship's edge pulses in the confirming teal
		var on := _sel != ""
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0) if on else 0.0
		var glow: Color = Skins.pal(port.skin)["glow"] if port.skin != "" else Color(1.0, 0.72, 0.3)
		for m: ShaderMaterial in _hmats:
			m.set_shader_parameter("rim_k", RIM + (1.5 + 2.5 * pulse if on else 0.0))
			m.set_shader_parameter("rim_col", TEAL if on else glow)
	var run := _run()
	var sig: Array = [run.gold, run.parts.duplicate(), run.kind, _sel, _at, size, port.skin, run.levels.duplicate()]
	if sig != _sig:
		_sig = sig
		_refresh()
	if _pending >= 0 and _loaded(_pending):
		var h := _pending
		_pending = -1
		_show_hull(h, not (Data.for_sale_at(h, port.planet) or h == run.kind))
	_over.queue_redraw()


## Where things stand. Upright: the hologram over the planet down to the deal line, the line just over the desk's crest,
## the tray's surface between the arch and the lip. Sideways: the tray a column on the left (wide_tray), leave over
## accept beside it with the price between, the hologram over the rest down to the desk's foot, its words under it.
func _lay() -> void:
	var d := _desk()
	var inv := get_global_transform().affine_inverse()
	var w := size.x
	var v := get_viewport_rect().size
	_wide = v.x > v.y
	_top = minf(0.0, (inv * Vector2(0, 16.0 if _wide else 40.0)).y)
	var bottom := size.y * 0.55
	_hx = Vector2(0.0, w)
	var t: Array = d._xf.get("tray", []) if d != null and d.is_visible_in_tree() else []
	if t.is_empty():
		_line_y = size.y * 0.6
		bottom = _line_y
		_tray.position = Vector2(0, size.y * 0.65)
		_tray.size = Vector2(w, size.y * 0.3)
	else:
		var dx := d.get_global_transform()
		var tr: Rect2 = t[1]
		var arch := (inv * (dx * Vector2(tr.position.x + tr.size.x * 0.12, d.arch_y(tr.position.x + tr.size.x * 0.12)))).y
		var lip := (inv * (dx * Vector2(0, d.lip_y()))).y
		var l := (inv * (dx * Vector2(tr.position.x + tr.size.x * 0.07, 0))).x
		var r := (inv * (dx * Vector2(tr.end.x - tr.size.x * 0.07, 0))).x
		var crest_foot := (inv * (dx * d.crest_rect().end)).y
		var t0 := maxf(arch + 14.0, crest_foot + 8.0)
		_tray.position = Vector2(l, t0)
		_tray.size = Vector2(r - l, maxf(40.0, lip - 12.0 - t0))
		if not _wide:
			_line_y = (inv * (dx * Vector2(0, d.top_y()))).y - 50.0
			bottom = _line_y
		else:
			var wt := wide_tray()
			var kx := (inv * Vector2(wt.end.x + v.x * 0.05, 0)).x
			var y0 := (inv * Vector2(0, wt.position.y)).y
			var y1 := (inv * Vector2(0, wt.end.y)).y
			_keys = [Vector2(kx, y0 + 46.0), Vector2(kx, y1 - 46.0)]
			var foot: Rect2 = d._wide_rects[1]
			bottom = (inv * (dx * foot.position)).y - 10.0
			for c: Control in [d._coin, d._money_l]: # (the coin and money stand over the foot sideways)
				if c != null and c.visible:
					bottom = minf(bottom, (inv * c.get_global_rect().position).y - 8.0)
			_hx = Vector2(kx + 70.0, (inv * Vector2(v.x - 10.0, 0)).x)
			_line_y = bottom - 30.0
	if not _wide or t.is_empty():
		_keys = [Vector2(64.0, _line_y), Vector2(w - 64.0, _line_y)]
	_mid_x = (_hx.x + _hx.y) * 0.5
	var hw := _hx.y - _hx.x
	var vr: Rect2
	if mode == 1: # (over the slots' arc; upright a picked part's words stand between the slots and the price)
		vr = Rect2(_hx.x + hw * 0.04, _top, hw * 0.92, maxf(40.0, bottom - (140.0 if _wide else 174.0) - _top))
	else: # (under the cartouche, between the arrows)
		vr = Rect2(_hx.x + 70.0, _top + 100.0, hw - 140.0, maxf(40.0, bottom - 24.0 - _top - 100.0))
	if _view.position != vr.position or _view.size != vr.size:
		_view.position = vr.position
		_view.size = vr.size
		var sw := minf(vr.size.x * 1.05, vr.size.y * 2.2)
		_shade.size = Vector2(sw, sw * 0.62)
		_shade.position = vr.get_center() - _shade.size * 0.5 - Vector2(0, vr.size.y * 0.05)
		# 0.75 of a unit, and never more than the pixels it covers: held sideways the page is laid out larger and scaled
		# down (0.61 px a unit at 844x390), where 0.75 made a 1225x509 view with MSAA (14 MB) for ~995x414 pixels
		var k := minf(0.75, (get_viewport().get_final_transform() * get_global_transform_with_canvas()).get_scale().x)
		var px := Vector2i(maxi(2, roundi(vr.size.x * k)), maxi(2, roundi(vr.size.y * k)))
		if _vp.size != px:
			_vp.size = px
		_fit()
	_over.position = Vector2.ZERO
	_over.size = size
	if mode == 2:
		var cy := _view.position.y + _view.size.y * 0.5
		_prev_b.position = Vector2(_hx.x + 8.0, cy - 42.0)
		_next_b.position = Vector2(_hx.y - 92.0, cy - 42.0)
		_gauges.position = Vector2.ZERO
		_gauges.size = _tray.size
	else:
		_lay_plates()


## (canvas) Held sideways: the desk's tray stands here, a column on the left (where the trade page's hand stands).
func wide_tray() -> Rect2:
	var v := get_viewport_rect().size
	return Rect2(v.x * 0.01, v.y * 0.03, v.x * 0.27, v.y * 0.94)


## (canvas) Where the deal line's leave and accept keys stand.
func keys_at() -> Array:
	var g := get_global_transform()
	return [g * (_keys[0] as Vector2), g * (_keys[1] as Vector2)]


# ---------------------------------------------------------------- the hologram

func _show_hull(h: int, locked: bool) -> void:
	if h == _shown and locked == _locked:
		return
	_shown = h
	_locked = locked
	if _model != null:
		_model.queue_free()
		_model = null
	_hmats.clear()
	if h < 0:
		return
	_model = Models.hull_ship(h)
	_spin.add_child(_model)
	var glow: Color = Skins.pal(port.skin)["glow"] if port.skin != "" else Color(1.0, 0.72, 0.3)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var src: Material = mi.get_active_material(0)
		var tex: Texture2D = null
		var col := Color(0.75, 0.7, 0.62)
		if src is BaseMaterial3D:
			tex = (src as BaseMaterial3D).albedo_texture
			col = (src as BaseMaterial3D).albedo_color
		if tex == null:
			var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
			img.fill(col)
			tex = ImageTexture.create_from_image(img)
		var m := ShaderMaterial.new()
		m.shader = HOLO
		m.set_shader_parameter("albedo", tex)
		m.set_shader_parameter("glow_col", glow)
		m.set_shader_parameter("bright", 0.05 if locked else 1.05) # (not sold here: its outline only)
		m.set_shader_parameter("alpha", 0.4 if locked else 0.86) # (light, a touch see-through, over its dark pool)
		m.set_shader_parameter("scan_k", 0.14)
		m.set_shader_parameter("glow_mix", 0.38)
		m.set_shader_parameter("lit_k", 0.75)
		m.set_shader_parameter("rim_k", RIM)
		m.set_shader_parameter("rim_col", glow)
		mi.material_override = m
		_hmats.append(m)
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("glow_col", glow)
		m.set_shader_parameter("bright", 0.45 if locked else 1.0)
	_fit()


## The ship's longest side fills most of the view, over its projector.
func _fit() -> void:
	if _model == null or _view == null:
		return
	_model.scale = Vector3.ONE
	_model.position = Vector3.ZERO
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != _spin:
			if n is Node3D:
				t = (n as Node3D).transform * t
			n = n.get_parent()
		var b := t * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	var aspect := _view.size.x / maxf(1.0, _view.size.y)
	var k := minf(_cam.size * 0.75 * BIG, _cam.size * aspect * 0.92) / maxf(0.01, longest)
	if mode == 2: # by its length as seen three-quarter on: every hull the same width on screen
		var wx := 0.0
		var c0 := box.get_center()
		for i in 8:
			var q := Basis(Vector3.UP, FACE) * (box.get_endpoint(i) - c0)
			wx = maxf(wx, absf(q.x))
		k = minf(_cam.size * aspect * 0.4 / maxf(0.01, wx), _cam.size * 0.34 / maxf(0.01, box.size.y * 0.5))
	_model.scale = Vector3.ONE * k
	_model.position = -box.get_center() * k + Vector3(0, 0.15, 0)
	if mode == 1:
		_anchors = ShipViewer.anchors_of(box, _shown)
		for a: String in _anchors:
			_anchors[a] = _model.position + (_anchors[a] as Vector3) * k
	var dr := minf(3.0, _cam.size * aspect * 0.5 * 0.86) # (the projector's disc inside the view on narrow screens)
	for mi: MeshInstance3D in _pivot.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D):
		var beam := mi.position.y > -0.5
		mi.scale = Vector3(dr, 2.4, dr) if beam else Vector3.ONE * dr
		var foot := (box.position.y - box.get_center().y) * k + 0.15 # (just under the ship, whatever its size)
		mi.position.y = foot + 1.15 if beam else maxf(-1.6, foot - 0.35)


## (the _spin node's space) Where the part picked sits on the hull; INF for a trading part or none.
func picked_anchor() -> Vector3:
	var id := _sel.get_slice(":", 1)
	if id == "" or not Cards.PARTS.has(id):
		return Vector3.INF
	return _anchors.get(String(Cards.PARTS[id].get("at", "")), Vector3.INF)


## (local) The picked part's place on the hologram; the middle of the ship for a trading part.
func picked_spot() -> Vector2:
	var a := picked_anchor()
	if not a.is_finite() or _vp.size.x < 4:
		return _view.get_rect().get_center()
	return _view.position + _cam.unproject_position(_spin.global_transform * a) * _view.size / Vector2(_vp.size)


func _on_view_input(e: InputEvent) -> void:
	if mode != 2: # the shipyard: a drag turns the ship
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_turn_x = (e as InputEventMouseButton).position.x if e.pressed else INF
		elif e is InputEventMouseMotion and _turn_x != INF:
			var x := (e as InputEventMouseMotion).position.x
			_spin.rotation.y += (x - _turn_x) * 0.009
			_turn_x = x
			_turned = Time.get_ticks_msec()
		return
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_swipe_x = (e as InputEventMouseButton).position.x
		elif _swipe_x != INF:
			var dx := (e as InputEventMouseButton).position.x - _swipe_x
			_swipe_x = INF
			if absf(dx) > 60.0:
				_turn(-1 if dx > 0.0 else 1)


func _turn(d: int) -> void:
	if _hulls.is_empty():
		return
	_at = wrapi(_at + d, 0, _hulls.size())


static func _glb(h: int) -> String:
	var model := String(Data.HULLS[h]["model"])
	return "res://assets/models/houses/%s.glb" % model.substr(6) if model.begins_with("house:") and ShipRig.row(model).is_empty() else "res://assets/models/ships/%s.glb" % ShipRig.row(model).get("glb", model) # (rebuilt hulls: their model with parts)


## True once hull h's model can be made without a load (asks a loader thread for it if not).
func _loaded(h: int) -> bool:
	var p := _glb(h)
	if _held.has(p) and _held[p] != null:
		return true
	if ResourceLoader.has_cached(p):
		_held[p] = load(p)
		return true
	if not _held.has(p):
		_held[p] = null
		ResourceLoader.load_threaded_request(p)
		return false
	match ResourceLoader.load_threaded_get_status(p):
		ResourceLoader.THREAD_LOAD_LOADED:
			_held[p] = ResourceLoader.load_threaded_get(p)
			return true
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	_held.erase(p) # (failed: made the plain way)
	return true


## Keeps the hull shown and its two neighbours loaded; lets the rest go.
func _hold_near() -> void:
	var want := {}
	for d in [0, -1, 1]:
		var h := _hulls[wrapi(_at + d, 0, _hulls.size())]
		want[_glb(h)] = true
		_loaded(h)
	for p: String in _held.keys():
		if not want.has(p) and _held[p] != null:
			_held.erase(p)

# ---------------------------------------------------------------- what is shown

func _refresh() -> void:
	var run := _run()
	if mode == 2:
		if _hulls.is_empty():
			return
		var h := _hulls[_at]
		_gauges.set_hulls(run, h)
		_pending = h # (shown once its model is in: a first load is ~30 ms, so it comes on a loader thread)
		_hold_near()
		return
	_show_hull(run.kind, false)
	var offers: Array = []
	for id: String in run.all_offers(port.planet):
		if not run.parts.has(id) and (run.rival_part(id) == "" or Cards.PARTS[id].has("heavy")): # (a light part is no use beside its heavy one)
			offers.append(id)
	while _plates.size() < offers.size():
		var p := _Plate.new()
		p.page = self
		_tray.add_child(p)
		_plates.append(p)
	for i in _plates.size():
		var p: _Plate = _plates[i]
		p.visible = i < offers.size()
		if p.visible:
			p.id = offers[i]
			p.price = run.swap_price(p.id)
			p.old = run.rival_part(p.id)
			p.short = run.gold < p.price
			p.picked = _sel == "buy:" + p.id
			p.queue_redraw()
	if _sel.begins_with("buy:") and not offers.has(_sel.substr(4)):
		_sel = ""
	if _sel.begins_with("sell:") and not run.parts.has(_sel.substr(5)):
		_sel = ""


## The plates in the tray: as many columns as fit plates ~300 wide, rows down the tray.
func _lay_plates() -> void:
	var shown: Array = _plates.filter(func(p: _Plate) -> bool: return p.visible)
	if shown.is_empty():
		return
	var w := _tray.size.x
	var cols := clampi(int(w / 300.0), 1, 3)
	var gap := 10.0
	var pw := (w - gap * (cols - 1)) / cols
	var rows := ceili(float(shown.size()) / cols)
	var ph := minf(PLATE_H, (_tray.size.y - gap * (rows - 1)) / rows)
	for i in shown.size():
		var p: _Plate = shown[i]
		p.position = Vector2((i % cols) * (pw + gap), (i / cols) * (ph + gap))
		p.size = Vector2(pw, ph)


func pick(sel: String) -> void:
	_sel = "" if _sel == sel else sel


# ---------------------------------------------------------------- the desk's keys

func can_accept() -> bool:
	var run := _run()
	if run == null:
		return false
	if mode == 2:
		if _hulls.is_empty():
			return false
		var h := _hulls[_at]
		return h != run.kind and Data.for_sale_at(h, port.planet) and run.can_change_hull(h)
	if _sel.begins_with("buy:"):
		return run.can_buy_part(port.planet, _sel.substr(4))
	return _sel.begins_with("sell:") and run.can_sell_part(_sel.substr(5))


func accept() -> void:
	if not can_accept():
		Sound.play("refused", -8.0)
		return
	var run := _run()
	if mode == 2:
		port._act(func() -> void: port.main.buy_hull(_hulls[_at]))
	elif _sel.begins_with("buy:"):
		run.buy_part(port.planet, _sel.substr(4))
		_sel = ""
		port.refresh()
	elif _sel.begins_with("sell:"):
		run.sell_part(_sel.substr(5))
		_sel = ""
		port.refresh()
	_sig = []


## Leave: a pick is dropped first; true when it was (the port stays open).
func leave() -> bool:
	if _sel != "":
		_sel = ""
		return true
	return false


# ---------------------------------------------------------------- the slots on the ship (shipyard)

## (local) The part slots' roundels: a shallow arc under the hologram's ship, over its projector.
func slot_spots() -> Array:
	var run := _run()
	var n := maxi(run.part_slots(), run.parts.size()) if run != null else 0 # (a smaller hull keeps what was fitted)
	var out: Array = []
	var c := Vector2(_mid_x, _view.position.y + _view.size.y + 40.0)
	var step := minf(116.0, size.x * 0.8 / maxf(1.0, n))
	for k in n:
		var x := (k - (n - 1) * 0.5) * step
		out.append(c + Vector2(x, -absf(x) * 0.12))
	return out


func slot_r() -> float:
	return 42.0


func _input(e: InputEvent) -> void:
	if mode != 1 or not built() or not is_visible_in_tree():
		return
	if not e is InputEventMouse:
		return
	var run := _run()
	var at := get_global_transform_with_canvas().affine_inverse() * (e as InputEventMouse).position
	if e is InputEventMouseMotion:
		if _grab >= 0:
			_grab_at = at
			get_viewport().set_input_as_handled()
		return
	var b := e as InputEventMouseButton
	if b == null or b.button_index != MOUSE_BUTTON_LEFT:
		return
	if b.pressed:
		var k := _slot_at(at)
		if k >= 0 and run != null and k < run.parts.size():
			_grab = k
			_grab_from = at
			_grab_at = at
			get_viewport().set_input_as_handled()
	elif _grab >= 0:
		var k := _grab
		_grab = -1
		get_viewport().set_input_as_handled()
		if run == null or k >= run.parts.size():
			return
		if not _dragged(at):
			pick("sell:" + run.parts[k])
			return
		var to := _slot_at(at, true)
		if to >= 0 and mini(to, run.parts.size() - 1) != k:
			run.move_part(k, mini(to, run.parts.size() - 1))
			Sound.play("key", -8.0)


func _dragged(at: Vector2) -> bool:
	return at.distance_to(_grab_from) > 26.0


## The slot at a point (-1 none); near: the nearest within a slot and a half (a part let go).
func _slot_at(at: Vector2, near := false) -> int:
	var spots := slot_spots()
	var best := -1
	var d := slot_r() * (3.0 if near else 1.2)
	for k in spots.size():
		if at.distance_to(spots[k]) <= d:
			d = at.distance_to(spots[k])
			best = k
	return best


## A part for sale in the tray: a solid plate in the desk's make (bronze rim, dark glass), its symbol, name and price.
class _Plate extends Control:
	var page: YardDesk
	var id := ""
	var old := "" # the fitted part it would replace (RunState.rival_part), shown going out; the price is what is left to pay
	var price := 0
	var short := false
	var picked := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			page.pick("buy:" + id)
			accept_event()

	func _draw() -> void:
		if id == "":
			return
		var a := 0.55 if short else 1.0
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.035, 0.03, 0.92)
		sb.border_color = Color(1.0, 0.86, 0.55) if picked else Color(YardDesk.BRONZE, 0.9)
		sb.set_border_width_all(4 if picked else 3)
		sb.set_corner_radius_all(int(size.y * 0.22))
		sb.shadow_color = Color(1.0, 0.7, 0.35, 0.45) if picked else Color(0, 0, 0, 0.5)
		sb.shadow_size = 10 if picked else 4
		sb.anti_aliasing = true
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		draw_rect(Rect2(size.y * 0.3, 6, size.x - size.y * 0.6, 2), Color(1, 0.9, 0.7, 0.14 * a)) # (the glass's top light)
		PartPlate.draw_roundel(self, id, Vector2(size.y * 0.5, size.y * 0.5), size.y * 0.36, a, 1.0 if picked else 0.0)
		var x := size.y * 0.98
		var nm := String(Cards.PARTS[id].name)
		var df := Fonts.display()
		var fs := Fonts.dsize(30)
		while fs > 18 and df.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - x - 10.0:
			fs -= 2
		draw_string(df, Vector2(x, size.y * 0.45), nm, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 8.0, fs, Color(YardDesk.INK, a))
		var tf := Fonts.text()
		var pfs := 30
		Icon.draw_coin(self, Vector2(x + 13.0, size.y * 0.72), 12.0, Color(1, 1, 1, a))
		var pc := Color(1.0, 0.42, 0.34) if short else Color(1.0, 0.9, 0.72)
		draw_string(tf, Vector2(x + 32.0, size.y * 0.72 + pfs * 0.34), str(price), HORIZONTAL_ALIGNMENT_LEFT, -1, pfs, pc)
		if old != "":
			var c := Vector2(size.x - 34.0, size.y * 0.69)
			PartPlate.draw_roundel(self, old, c, 21.0, 0.75 * a, 0.0)
			YardDesk.draw_swap(self, c - Vector2(42.0, 0.0), 11.0, a)


## Two arrows passing: one part for another.
static func draw_swap(ci: CanvasItem, c: Vector2, s: float, a := 1.0) -> void:
	for k: float in [-1.0, 1.0]:
		var y := c.y + k * s * 0.5
		var col := Color(TEAL if k < 0.0 else BRONZE, a)
		ci.draw_line(Vector2(c.x - s, y), Vector2(c.x + s, y), col, 3.0, true)
		ci.draw_polyline(PackedVector2Array([Vector2(c.x - k * s * 0.4, y - s * 0.5), Vector2(c.x - k * s, y), Vector2(c.x - k * s * 0.4, y + s * 0.5)]), col, 3.0, true)


## Over the page: the part slots on the ship's projector (shipyard), the hull's cartouche (ships), the deal line and its
## words.
class _Over extends Control:
	var page: YardDesk

	func _draw() -> void:
		var p := page
		if p == null or not p.built() or p._run() == null:
			return
		var run := p._run()
		var glow: Color = Skins.pal(p.port.skin)["glow"] if p.port.skin != "" else Color(1.0, 0.72, 0.3)
		var y := p._line_y
		var x0 := p._hx.x + 120.0 if not p._wide else p._hx.x + 10.0
		var x1 := p._hx.y - 120.0 if not p._wide else p._hx.y - 10.0
		var k0: Vector2 = p._keys[0]
		var k1: Vector2 = p._keys[1]
		draw_line(k0 + (k1 - k0).normalized() * 56.0, k1 - (k1 - k0).normalized() * 56.0, Color(1.0, 0.85, 0.6, 0.55), 3.0, true) # (the deal line, between leave and accept)
		var pc := (k0 + k1) * 0.5
		var words := ""
		var price := 0
		var price_col := Color(1.0, 0.9, 0.72)
		var hold_cap := -1
		if p.mode == 1:
			var spots := p.slot_spots()
			var buy := p._sel.substr(4) if p._sel.begins_with("buy:") else ""
			var out := run.rival_part(buy) if buy != "" else "" # (the part it replaces: lifted out over its slot, the new one in it)
			var at := run.parts.find(out) if out != "" else run.parts.size()
			for k in spots.size():
				var id := run.parts[k] if k < run.parts.size() else ""
				var lit := 1.0 if id != "" else 0.0
				if buy != "" and k == at:
					id = buy # (the picked part, shown where it would go)
					lit = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 200.0)
				elif id != "" and p._sel == "sell:" + id:
					lit = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 200.0)
				if k == p._grab and p._dragged(p._grab_at): # (lifted: its place shows empty, it follows the finger below)
					id = ""
					lit = 0.0
				PartPlate.draw_roundel(self, id, spots[k], p.slot_r(), 1.0 if id != "" else 0.6, lit)
			if p._grab >= 0 and p._grab < run.parts.size() and p._dragged(p._grab_at):
				PartPlate.draw_roundel(self, run.parts[p._grab], p._grab_at - Vector2(0, 30), p.slot_r() * 1.15, 1.0, 0.5)
			if buy != "":
				words = String(Cards.PARTS[buy].say)
				var sp: Vector2 = spots[mini(at, spots.size() - 1)] if not spots.is_empty() else Vector2.ZERO
				if out != "" and not spots.is_empty():
					var off := sp + Vector2(0, -p.slot_r() * 1.75)
					PartPlate.draw_roundel(self, out, off, p.slot_r() * 0.6, 0.75, 0.0)
					YardDesk.draw_swap(self, off + Vector2(p.slot_r() * 1.1, 0.0), 13.0)
				_beam(sp, p.picked_spot(), p.slot_r())
			elif p._sel == "":
				var sold := p._plates.any(func(q: Control) -> bool: return q.visible)
				words = "Slots for parts" if sold else "No parts sold here" # (your own still sell: tap a slot)
				var fac := Data.planet_faction(p.port.planet)
				if Data.port_dev(p.port.planet) > 0 and not run.rep_open(fac, "parts"):
					words = ("%s sells you ship parts only" % Data.FACTIONS[fac]["name"]) if fac >= 0 else "Only ship parts for you here" # (your standing shuts the trading parts)
			elif p._sel.begins_with("sell:"):
				var sid := p._sel.substr(5)
				words = String(Cards.PARTS[sid].say)
				price = -roundi(int(Cards.PARTS[sid].price) * RunState.PART_BACK)
				price_col = Color(0.62, 0.95, 0.5)
				if not run.can_sell_part(sid):
					price = 0
					words = "Your cards need this hold"
				var k := run.parts.find(sid)
				if k >= 0 and k < spots.size():
					_beam(spots[k], p.picked_spot(), p.slot_r())
		else:
			var h: int = p._hulls[p._at] if not p._hulls.is_empty() else run.kind
			_cartouche(String(Data.HULLS[h]["name"]), Vector2(p._mid_x, p._top + 50.0))
			if h != run.kind and not Data.for_sale_at(h, p.port.planet):
				words = String(Data.HULLS[h].get("house", ""))
			elif h != run.kind and run.cargo_count() > run.hull_capacity(h): # (your cards would not fit: its hold, in red, as the old page)
				hold_cap = run.hull_capacity(h)
			elif h != run.kind:
				price = run.hull_cost(h)
				price_col = Color(1.0, 0.9, 0.72) if run.gold >= price else Color(1.0, 0.42, 0.34)
			var n := p._hulls.size()
			for k in n: # its place among the hulls: dots under the cartouche
				var c := Vector2(p._mid_x + (k - (n - 1) * 0.5) * 22.0, p._top + 104.0)
				draw_circle(c, 5.0 if k == p._at else 3.5, Color(glow, 0.95 if k == p._at else 0.35), true, -1.0, true)
		var tf := Fonts.text()
		if hold_cap >= 0:
			var t := str(hold_cap)
			var fs := 44
			var tw := tf.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var cx := pc.x - (tw + 34.0) * 0.5
			var red := Color(1.0, 0.42, 0.34)
			draw_rect(Rect2(cx - 14.0, pc.y - 30.0, tw + 62.0, 60.0), Color(0.03, 0.025, 0.03, 0.9))
			draw_rect(Rect2(cx + 4.0, pc.y - 15.0, 18.0, 30.0), red, false, 3.0) # (a card: the hold)
			draw_string(tf, Vector2(cx + 34.0, pc.y + fs * 0.34), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, red)
		if price != 0:
			var t := ("+%d" % -price) if price < 0 else str(price)
			var fs := 44
			var tw := tf.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var cx := pc.x - (tw + 34.0) * 0.5
			draw_rect(Rect2(cx - 14.0, pc.y - 30.0, tw + 62.0, 60.0), Color(0.03, 0.025, 0.03, 0.9))
			Icon.draw_coin(self, Vector2(cx + 13.0, pc.y), 15.0)
			draw_string_outline(tf, Vector2(cx + 34.0, pc.y + fs * 0.34), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.7))
			draw_string(tf, Vector2(cx + 34.0, pc.y + fs * 0.34), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, price_col)
		if words != "":
			var fs := 42 # (as large as the deal's value leaves room for)
			while fs > 22 and tf.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > x1 - x0 - 20.0:
				fs -= 2
			var tw := tf.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var on_line := price == 0 and not p._wide # (upright with no price: on the line, in a box)
			var wy := y + fs * 0.34 if on_line or p._wide else y - 40.0 - fs * 0.4
			var wx := p._mid_x - tw * 0.5
			if on_line:
				draw_rect(Rect2(wx - 14.0, y - fs * 0.75, tw + 28.0, fs * 1.5), Color(0.03, 0.025, 0.03, 0.9))
			draw_string_outline(tf, Vector2(wx, wy), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.8))
			draw_string(tf, Vector2(wx, wy), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.92, 0.78))

	## The picked part's light: from its slot up to the hull, pulsing.
	func _beam(a: Vector2, b: Vector2, r: float) -> void:
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
		var from := a + (b - a).normalized() * r
		for w in [14.0, 6.0, 2.0]:
			draw_line(from, b, Color(YardDesk.TEAL, (0.06 if w > 10.0 else (0.16 if w > 3.0 else 0.6)) * (0.6 + 0.4 * pulse)), w, true)
		if page.picked_anchor().is_finite(): # (a ship part: its place on the hull)
			draw_circle(b, 26.0 + 8.0 * pulse, Color(YardDesk.TEAL, 0.16), true, -1.0, true)
			draw_circle(b, 9.0, Color(YardDesk.TEAL, 0.9), true, -1.0, true)

	## A name on a cartouche: a dark glass plate with a bronze rim and pointed ends, in the display face.
	func _cartouche(t: String, c: Vector2) -> void:
		var df := Fonts.display()
		var fs := Fonts.dsize(46)
		var tw := df.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var hw := tw * 0.5 + 40.0
		var hh := 32.0
		var pts := PackedVector2Array([c + Vector2(-hw - 22.0, 0), c + Vector2(-hw, -hh), c + Vector2(hw, -hh), c + Vector2(hw + 22.0, 0), c + Vector2(hw, hh), c + Vector2(-hw, hh)])
		draw_colored_polygon(pts, Color(0.05, 0.035, 0.03, 0.9))
		var ring := pts.duplicate()
		ring.append(pts[0])
		draw_polyline(ring, YardDesk.BRONZE, 3.0, true)
		var inner := PackedVector2Array()
		for q in ring:
			inner.append(c + (q - c) * Vector2(0.94, 0.78))
		draw_polyline(inner, Color(YardDesk.BRONZE, 0.35), 1.5, true)
		draw_string(df, Vector2(c.x - tw * 0.5, c.y + fs * 0.32), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, YardDesk.INK)


## Ships: four small gauges in the tray's glass, this hull against yours (hold, shield, speed, guns): a dial each, its
## arc this hull's, a bronze tick yours; the number green when better, red when worse.
class _Gauges extends Control:
	var vals: Array = [] # [this, yours, most]
	const KINDS := ["crate", "hull", "engine", "fire"]

	func set_hulls(run: RunState, h: int) -> void:
		var lv: Dictionary = run.levels
		var mine := run.kind
		var sh := RunState.SHIELD_STEP * int(lv.get("shield", 0)) + run.ship_bonus("shield") # (your parts go with you)
		var sp := 9 * int(lv["engine"]) + run.ship_bonus("engine")
		var gn := 6 * int(lv["guns"]) + run.ship_bonus("guns")
		vals = [
			[Data.hull_stat(h, "hold") + 15 * int(lv["hold"]), Data.hull_stat(mine, "hold") + 15 * int(lv["hold"]), 150.0],
			[Data.hull_stat(h, "hull") * RunState.SHIELD_PER_HULL + sh, Data.hull_stat(mine, "hull") * RunState.SHIELD_PER_HULL + sh, 360.0 * RunState.SHIELD_PER_HULL],
			[Data.hull_stat(h, "speed") + sp, Data.hull_stat(mine, "speed") + sp, 94.0],
			[Data.hull_stat(h, "guns") + gn, Data.hull_stat(mine, "guns") + gn, 42.0],
		]
		queue_redraw()

	func _draw() -> void:
		if vals.is_empty():
			return
		var n := vals.size()
		var cols := 2 if size.y > size.x * 0.8 else n # (sideways the tray is a column: two by two)
		var rows := ceili(float(n) / cols)
		var w := size.x / cols
		var hh := size.y / rows
		var r := minf(w * 0.34, hh * 0.3)
		var tf := Fonts.text()
		for i in n:
			var c := Vector2(w * (i % cols + 0.5), hh * (i / cols) + hh * 0.37)
			var v: float = vals[i][0]
			var m: float = vals[i][1]
			var most: float = vals[i][2]
			var a0 := PI * 0.75
			var sweep := PI * 1.5
			draw_circle(c, r * 1.12, Color(0.04, 0.03, 0.03, 0.9), true, -1.0, true)
			draw_arc(c, r * 1.12, 0.0, TAU, 48, YardDesk.BRONZE, 2.5, true)
			draw_arc(c, r * 0.86, a0, a0 + sweep, 40, Color(1, 1, 1, 0.12), r * 0.16, true)
			var col := Color(0.62, 0.95, 0.5) if v > m else (Color(1.0, 0.45, 0.36) if v < m else YardDesk.TEAL)
			draw_arc(c, r * 0.86, a0, a0 + sweep * clampf(v / most, 0.0, 1.0), 40, col, r * 0.16, true)
			var dm := Vector2.from_angle(a0 + sweep * clampf(m / most, 0.0, 1.0)) # yours: a bright needle across the arc and a pointer outside the ring
			draw_line(c + dm * r * 0.6, c + dm * r * 1.06, Color(0, 0, 0, 0.7), 8.0, true)
			draw_line(c + dm * r * 0.6, c + dm * r * 1.06, Color(1.0, 0.95, 0.85), 4.0, true)
			var sd := Vector2(-dm.y, dm.x)
			draw_colored_polygon(PackedVector2Array([c + dm * r * 1.14, c + dm * r * 1.42 + sd * r * 0.16, c + dm * r * 1.42 - sd * r * 0.16]), Color(1.0, 0.95, 0.85))
			var t := str(int(v))
			var fs := int(r * 0.62)
			var tw := tf.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(tf, c + Vector2(-tw * 0.5, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			_sym(KINDS[i], c + Vector2(0, r * 1.66), r * 0.78)

	## The stat's symbol under its dial: a card (the hold), the flight desk's shield, an engine flame (speed), a laser bolt
	## (guns).
	func _sym(k: String, c: Vector2, s: float) -> void:
		var ink := YardDesk.INK
		match k:
			"crate":
				var r := Rect2(c - Vector2(s * 0.36, s * 0.55), Vector2(s * 0.72, s * 1.1))
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(0, 0, 0, 0)
				sb.border_color = ink
				sb.set_border_width_all(maxi(2, int(s * 0.09)))
				sb.set_corner_radius_all(int(s * 0.12))
				sb.anti_aliasing = true
				draw_style_box(sb, r)
				draw_circle(c, s * 0.14, ink, true, -1.0, true)
			"hull":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-0.45, -0.5) * s, c + Vector2(0.45, -0.5) * s,
					c + Vector2(0.45, 0.02) * s, c + Vector2(0, 0.56) * s, c + Vector2(-0.45, 0.02) * s]), Color(ink, 0.9))
			"engine":
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.58) * s, c + Vector2(0.32, 0.0) * s, c + Vector2(0.24, 0.42) * s,
					c + Vector2(0, 0.56) * s, c + Vector2(-0.24, 0.42) * s, c + Vector2(-0.32, 0.0) * s]), Color(1.0, 0.55, 0.2))
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.12) * s, c + Vector2(0.14, 0.2) * s, c + Vector2(0, 0.46) * s,
					c + Vector2(-0.14, 0.2) * s]), Color(1.0, 0.85, 0.4))
			"fire":
				var a := c + Vector2(-0.55, 0.3) * s
				var b := c + Vector2(0.55, -0.3) * s
				draw_line(a, b, Color(1.0, 0.4, 0.3, 0.35), s * 0.32, true)
				draw_line(a, b, Color(1.0, 0.55, 0.45), s * 0.14, true)
				draw_line(a, b, Color(1.0, 0.92, 0.85), s * 0.05, true)



## The ships page's arrows in the desk's make: a dark glass disc in a bronze rim (as leave and accept), an amber point.
class _Arrow extends Button:
	var dir := 1 # (0: a symbol instead of a point)

	func _init(d: int, icon := "") -> void:
		dir = d
		if icon != "":
			var ic := Icon.make(icon, 8.0, DeskMedal.GLYPH if d == 0 else YardDesk.INK) # (a symbol key: on the desk medallions' disc and frame)
			add_child(ic)
			ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			for side in [SIDE_LEFT, SIDE_TOP]:
				ic.set_offset(side, 24.0)
			for side in [SIDE_RIGHT, SIDE_BOTTOM]:
				ic.set_offset(side, -24.0)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(84, 84)
		size = custom_minimum_size
		for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		var down := is_pressed() or button_pressed
		draw_circle(c + Vector2(0, 3), r, Color(0, 0, 0, 0.45), true, -1.0, true)
		if dir == 0: # the blank medallion of the desk keys (DeskMedal), its frame where the bronze rim was
			var side := DeskMedal.side_for_frame(r)
			var i := DeskMedal.ORDER.find("blank")
			var sh := 0.82 if down else 1.0
			draw_texture_rect_region(DeskMedal.TEX, Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side)),
				Rect2(i * DeskMedal.CELL + DeskMedal.PAD, DeskMedal.PAD, DeskMedal.CELL - DeskMedal.PAD * 2.0, DeskMedal.CELL - DeskMedal.PAD * 2.0),
				Color(sh, sh, sh))
			return
		draw_circle(c, r, Color(0.05, 0.035, 0.03, 0.92), true, -1.0, true)
		draw_arc(c, r * 0.97, 0.0, TAU, 48, YardDesk.BRONZE, r * 0.11, true)
		draw_arc(c, r * 0.8, PI * 1.1, PI * 1.9, 24, Color(1, 0.9, 0.7, 0.18), 2.0, true) # (the glass's top light)
		if dir == 0:
			return
		var s := r * 0.42
		var o := c + Vector2(dir * s * 0.12, 0)
		var col := Color(1.0, 0.95, 0.8) if down else YardDesk.INK
		draw_colored_polygon(PackedVector2Array([o + Vector2(dir * s, 0), o + Vector2(-dir * s * 0.7, -s * 0.9), o + Vector2(-dir * s * 0.7, s * 0.9)]), col)
