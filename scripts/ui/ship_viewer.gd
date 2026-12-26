class_name ShipViewer
extends Control
## The ship viewer (the user, 2026-12-21: "a shipviewer mode where you can check your components"): your ship full
## screen and lit, turned by a drag and zoomed by a pinch (or the wheel), its fitted parts in a row under it. A tap on
## one shows its name and what it does, and the ship turns to the place it sits. Nothing is sold here (the user,
## 2026-12-26: "the only way to upgrade should be those parts"): parts are bought on the shipyard page (YardDesk). Opened
## in flight from the console's Ship key; the game waits while it is open.
## The version with a marker and levels to buy per component is retired: retired/ship_viewer_v1.gd.txt.

const ROW_R := 50.0 # a slot's roundel

var main: Main
var docked := false
var skin := "desert"
var focus := "" # the fitted part shown ("" none)

var _bg: TextureRect
var _body: Control
var _view: SubViewportContainer
var _vp: SubViewport
var _cam: Camera3D
var _pivot: Node3D
var _model: Node3D
var _box := AABB()
var _anchors := {}
var _row: _Row
var _close: Button
var _mute: MuteKey
var _yaw := 0.7
var _pitch := -0.35
var _dist := 10.0
var _target := Vector3.ZERO
var _want_yaw := 0.7
var _want_pitch := -0.35
var _want_dist := 10.0
var _want_target := Vector3.ZERO
var _touches := {}
var _pinch0 := 0.0
var _dist0 := 0.0
var _paused_game := false
var _kind := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # (the panel kit's art is 2x, mipmapped)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bg = TextureRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.stretch_mode = TextureRect.STRETCH_TILE
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.modulate = Color(0.55, 0.55, 0.55)
	add_child(_bg)
	_view = SubViewportContainer.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.stretch = true
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR # (its picture has no mipmaps)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_view_input)
	add_child(_view)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_view.add_child(_vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.68, 0.65)
	e.ambient_light_energy = 0.75
	we.environment = e
	_vp.add_child(we)
	for l in [[Vector3(-45, 35, 0), 1.5, Color(1.0, 0.92, 0.82)], [Vector3(-15, 210, 0), 0.8, Color(0.7, 0.8, 1.0)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		_vp.add_child(d)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_vp.add_child(_cam)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_row = _Row.new()
	_row.page = self
	_body.add_child(_row)
	_close = Icon.button("cross", Vector2(104, 104))
	_close.name = "Close"
	_close.pressed.connect(close)
	_body.add_child(_close)
	_mute = MuteKey.make(Vector2(104, 104)) # the sound key (voice agent; easy to move: MuteKey is self-contained)
	_body.add_child(_mute)
	resized.connect(_fit)
	hide()
	_release()


# ---------------------------------------------------------------- open / close

func open(at_port: bool, s: String) -> void:
	docked = at_port
	skin = s
	theme = Skins.theme(s)
	_bg.texture = Skins.tex(s, "pattern")
	if main.run.kind != _kind:
		_load_ship(main.run.kind)
	focus = ""
	_want_target = Vector3.ZERO
	_want_dist = _home_dist()
	_want_yaw = 0.7
	_want_pitch = -0.35
	_view.stretch = true # (its picture at full size again: see close)
	show()
	_fit()
	if not docked and not get_tree().paused:
		get_tree().paused = true
		_paused_game = true
	refresh()


func close() -> void:
	hide()
	_release()
	if _paused_game:
		get_tree().paused = false
		_paused_game = false
	if docked and main.hud.port.visible:
		main.hud.port.refresh()


## While closed the view holds no picture and no hull (memory on phones, the coordinator's memory work, 2026-12-23):
## a SubViewport keeps its colour and depth allocated until its size changes, so it drops to 2x2; the hull model (and
## any full-size maps it carries) is freed and loaded again on open.
func _release() -> void:
	_view.stretch = false
	_vp.size = Vector2i(2, 2)
	if _model != null:
		_model.queue_free()
		_model = null
	_kind = -1


func _load_ship(h: int) -> void:
	_kind = h
	if _model != null:
		_model.queue_free()
	_model = Models.hull_ship(h)
	Models.full_maps(_model) # the fleet's maps ship at 512; the viewer fills the screen with the hull
	_pivot.add_child(_model)
	_box = _aabb(_model)
	_anchors = anchors_of(_box, h)


## Where each kind of ship part sits on hull h (its bounds box, nose -Z; the engine from the hull's nozzles): model metres.
static func anchors_of(box: AABB, h: int) -> Dictionary:
	var c := box.get_center()
	var noz: Array = Models.hull_engine(h).get("nozzles", [])
	var e := Vector3(c.x, c.y, box.end.z)
	if not noz.is_empty():
		e = Vector3.ZERO
		for n: Vector3 in noz:
			e += n
		e /= noz.size()
	return {
		"engine": e,
		"guns": Vector3(c.x, c.y + box.size.y * 0.3, box.position.z + box.size.z * 0.08),
		"hold": Vector3(c.x, c.y - box.size.y * 0.2, c.z + box.size.z * 0.05),
		"shield": Vector3(box.end.x - box.size.x * 0.12, c.y, c.z - box.size.z * 0.1),
		"tank": Vector3(box.position.x + box.size.x * 0.15, c.y, c.z + box.size.z * 0.3),
	}


func _home_dist() -> float:
	return maxf(_box.size.x, maxf(_box.size.y, _box.size.z)) * 1.9 + 2.0


func _aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var p: Node = mi
		while p != null and p != n.get_parent():
			if p is Node3D:
				t = (p as Node3D).transform * t
			p = p.get_parent()
		var b := t * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


func _fit() -> void:
	var k := Skins.zoom(self)
	_body.scale = Vector2(k, k)
	_body.size = size / k
	var w := _body.size
	_close.position = Vector2(16, 16)
	_mute.position = Vector2(w.x - 16 - _mute.size.x, 16)
	_row.size = Vector2(w.x, 250.0)
	_row.position = Vector2(0, w.y - _row.size.y - 10.0)
	_row.queue_redraw()


# ---------------------------------------------------------------- the parts

## Shows fitted part id: its words, and the ship turned to its place (a trading part has none: the whole ship).
func pick(id: String) -> void:
	focus = "" if focus == id else id
	var at := String(Cards.PARTS[focus].get("at", "")) if focus != "" else ""
	if _anchors.has(at):
		var a: Vector3 = _anchors[at]
		_want_target = a * 0.5
		_want_dist = _home_dist() * 0.8
		_want_yaw = _yaw + wrapf(atan2(a.x, a.z) + 0.5 - _yaw, -PI, PI)
		_want_pitch = -0.35
	else:
		_want_target = Vector3.ZERO
		_want_dist = _home_dist()
	refresh()


func refresh() -> void:
	if main == null or main.run == null:
		return
	if focus != "" and not main.run.parts.has(focus):
		focus = ""
	_row.queue_redraw()


# ---------------------------------------------------------------- camera and touches

func _process(delta: float) -> void:
	if not visible:
		return
	var t := minf(1.0, delta * 5.0)
	_yaw = lerpf(_yaw, _want_yaw, t)
	_pitch = lerpf(_pitch, _want_pitch, t)
	_dist = lerpf(_dist, _want_dist, t)
	_target = _target.lerp(_want_target, t)
	var dir := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch))
	# a narrow (portrait) view backs off so the ship fits across
	var aspect := _view.size.x / maxf(1.0, _view.size.y)
	_cam.position = _target + dir * _dist * (1.2 if aspect > 1.05 else maxf(1.0, 1.1 / maxf(0.1, aspect)))
	_cam.look_at(_target, Vector3.UP)
	_cam.v_offset = -_dist * (0.13 if aspect > 1.05 else 0.03) # (the ship stands clear of the words over the slots)
	if focus != "":
		_row.queue_redraw()


func _view_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
		else:
			_touches.erase(t.index)
		if _touches.size() == 2:
			var ps: Array = _touches.values()
			_pinch0 = (ps[0] as Vector2).distance_to(ps[1])
			_dist0 = _want_dist
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() >= 2:
			var ps: Array = _touches.values()
			var now := (ps[0] as Vector2).distance_to(ps[1])
			if _pinch0 > 1.0 and now > 1.0:
				_want_dist = clampf(_dist0 * _pinch0 / now, _home_dist() * 0.3, _home_dist() * 2.0)
		else:
			_want_yaw -= d.relative.x * 0.008
			_want_pitch = clampf(_want_pitch - d.relative.y * 0.006, -1.4, 1.2)
	elif e is InputEventMouseButton and e.pressed:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_want_dist = maxf(_home_dist() * 0.3, _want_dist * 0.9)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_want_dist = minf(_home_dist() * 2.0, _want_dist * 1.1)


## The fitted parts' roundels along the foot, empty slots dashed, the picked one's name and line over them, and a light on
## its place on the ship.
class _Row extends Control:
	var page: ShipViewer

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func spots() -> Array:
		var run := page.main.run
		var n := maxi(run.part_slots(), run.parts.size())
		var step := minf(124.0, (size.x - 40.0) / maxf(1.0, n))
		var out: Array = []
		for k in n:
			out.append(Vector2(size.x * 0.5 + (k - (n - 1) * 0.5) * step, size.y - 64.0))
		return out

	func _gui_input(e: InputEvent) -> void:
		var b := e as InputEventMouseButton
		if b == null or not b.pressed or b.button_index != MOUSE_BUTTON_LEFT:
			return
		var at := spots()
		for k in mini(at.size(), page.main.run.parts.size()):
			if b.position.distance_to(at[k]) <= ShipViewer.ROW_R * 1.2:
				page.pick(page.main.run.parts[k])
				accept_event()
				return

	func _draw() -> void:
		if page == null or page.main == null or page.main.run == null:
			return
		var run := page.main.run
		var at := spots()
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
		for k in at.size():
			var id := run.parts[k] if k < run.parts.size() else ""
			PartPlate.draw_roundel(self, id, at[k], ShipViewer.ROW_R, 1.0 if id != "" else 0.6, (0.6 + 0.4 * pulse) if id != "" and id == page.focus else 0.0)
		if page.focus == "":
			return
		var row: Dictionary = Cards.PARTS[page.focus]
		_line(Fonts.display(), String(row.name), 50.0, Fonts.dsize(46), YardDesk.INK)
		_line(Fonts.text(), String(row.say), 100.0, 38, Color(1.0, 0.92, 0.78))
		var a: Vector3 = page._anchors.get(String(row.get("at", "")), Vector3.INF)
		if a.is_finite() and not page._cam.is_position_behind(a):
			var p := page._cam.unproject_position(a) / page._body.scale.x - position
			draw_circle(p, 30.0 + 8.0 * pulse, Color(YardDesk.TEAL, 0.18), true, -1.0, true)
			draw_circle(p, 10.0, Color(YardDesk.TEAL, 0.9), true, -1.0, true)

	func _line(f: Font, t: String, y: float, fs: int, col: Color) -> void:
		while fs > 24 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 40.0:
			fs -= 2
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(f, Vector2((size.x - w) * 0.5, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.8))
		draw_string(f, Vector2((size.x - w) * 0.5, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
