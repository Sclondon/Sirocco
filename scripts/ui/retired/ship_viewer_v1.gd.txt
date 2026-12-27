class_name ShipViewer
extends Control
## The ship viewer (the user, 2026-12-21: "a shipviewer mode where you can check your components"): your ship full
## screen and lit, turned by a drag and zoomed by a pinch (or the wheel). Each component (the upgrades in
## Data.UPGRADE_KEYS, and the fold drive) has a glowing marker on its part of the model; tap one and the camera eases
## to it and a panel in the local skin shows its level and numbers. Docked, the panel also sells the next level (and
## repair on the hull): this replaced the shipyard's upgrade list. In flight the game waits while it is open.
## Marker places: engines from the hull's nozzles in Data.HULLS; guns, hold, hull and fold drive from the model's
## bounds (nose -Z), so every hull gets them without per-hull data.

## No hull any more (the user, 2026-12-23: "I think you should only have a shield gauge its just about protecting the
## cards"): the hull's marker is the shield's (its upgrade, Data.UPGRADE_KEYS), no repair. The tank fills only from
## spice cards ("you should have to consume spice cards to fill it up"), so it has no fill key here.
const KEYS := ["engine", "guns", "hold", "shield", "tank", "fold", "bay"]
const ICONS := {"hold": "crate", "hull": "hull", "shield": "hull", "engine": "engine", "guns": "fire", "fold": "fold", "bay": "launch", "tank": "fuel"}
## Always fitted (the hull itself and what every ship has); the rest only when ShipModules lists them.
const CORE := ["engine", "hold", "shield", "tank"]

var main: Main
var docked := false
var skin := "desert"
var focus := ""

var _bg: TextureRect
var _body: Control
var _view: SubViewportContainer
var _vp: SubViewport
var _cam: Camera3D
var _pivot: Node3D
var _model: Node3D
var _box := AABB()
var _anchors := {}
var _markers := {}
var _panel: PanelContainer
var _p_icon: Icon
var _p_pips: HBoxContainer
var _p_now: Label
var _p_arrow: Icon
var _p_next: Label
var _p_bar: ProgressBar
var _p_buy: Button
var _p_buy_l: Label
var _p_fix: Button
var _p_fix_l: Label
var _p_done: Icon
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
var _fitted: Array = []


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
	for k: String in KEYS:
		var b := Button.new()
		b.name = "Mark_" + k
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(96, 96)
		b.size = Vector2(96, 96)
		b.flat = true
		var glow := Glow.new()
		glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(glow)
		var ic := Icon.make(String(ICONS[k]), 46)
		ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = 24
		ic.offset_top = 24
		ic.offset_right = -24
		ic.offset_bottom = -24
		b.add_child(ic)
		b.pressed.connect(func() -> void: pick(k))
		_body.add_child(b)
		_markers[k] = {"button": b, "glow": glow}
	_build_panel()
	_close = Icon.button("cross", Vector2(104, 104))
	_close.name = "Close"
	_close.pressed.connect(close)
	_body.add_child(_close)
	_mute = MuteKey.make(Vector2(104, 104)) # the sound key (voice agent; easy to move: MuteKey is self-contained)
	_body.add_child(_mute)
	resized.connect(_fit)
	hide()
	_release()


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_body.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_panel.add_child(col)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 12)
	col.add_child(r1)
	_p_icon = Icon.make("engine", 80)
	r1.add_child(_p_icon)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	r1.add_child(mid)
	_p_pips = HBoxContainer.new()
	_p_pips.add_theme_constant_override("separation", 6)
	mid.add_child(_p_pips)
	var st := HBoxContainer.new()
	st.add_theme_constant_override("separation", 6)
	mid.add_child(st)
	_p_now = Label.new()
	_p_now.add_theme_font_size_override("font_size", 42)
	st.add_child(_p_now)
	_p_arrow = Icon.make("right", 28)
	st.add_child(_p_arrow)
	_p_next = Label.new()
	_p_next.add_theme_font_size_override("font_size", 42)
	st.add_child(_p_next)
	_p_buy = _price_button("BuyButton", "coin")
	_p_buy.name = "Upgrade"
	_p_buy.pressed.connect(func() -> void:
		if main.run.upgrade(focus):
			refresh())
	_p_buy_l = _p_buy.get_meta("label")
	r1.add_child(_p_buy)
	_p_done = Icon.make("check", 72)
	_p_done.custom_minimum_size = Vector2(200, 80)
	r1.add_child(_p_done)
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 12)
	col.add_child(r2)
	_p_bar = ProgressBar.new()
	_p_bar.show_percentage = false
	_p_bar.custom_minimum_size = Vector2(120, 32)
	_p_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r2.add_child(_p_bar)
	_p_fix = _price_button("Button", "wrench")
	_p_fix.name = "Repair"
	_p_fix.pressed.connect(func() -> void:
		if focus == "tank":
			main.run.fill(main.docked_at)
		else:
			main.run.repair()
		refresh())
	_p_fix_l = _p_fix.get_meta("label")
	r2.add_child(_p_fix)


func _price_button(variation: String, icon: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(200, 100)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 6)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(r)
	var ic := Icon.make(icon, 44)
	r.add_child(ic)
	b.set_meta("icon", ic)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 42)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(l)
	b.set_meta("label", l)
	return b


# ---------------------------------------------------------------- open / close

func open(at_port: bool, s: String) -> void:
	docked = at_port
	skin = s
	theme = Skins.theme(s)
	_bg.texture = Skins.tex(s, "pattern")
	var glow: Color = Skins.pal(s)["glow"]
	for k in _markers:
		(_markers[k]["glow"] as Glow).col = glow
	if main.run.kind != _kind:
		_load_ship(main.run.kind)
	_fitted = fitted(main.run)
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
	pick("shield")


## The markers this ship gets: the core parts, plus the fitted components from ShipModules.components (the same
## list the console builds its controls from: "guns", "fold", "bay"). Loaded by path, so without that script
## every component shows.
static func fitted(run: RunState) -> Array:
	var out: Array = CORE.duplicate()
	var path := "res://scripts/ship_modules.gd"
	if ResourceLoader.exists(path):
		for c in load(path).components(run):
			if KEYS.has(c) and not out.has(c):
				out.append(c)
	else:
		out.append_array(["guns", "fold"])
	return out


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
	var c := _box.get_center()
	var noz: Array = Models.hull_engine(h).get("nozzles", [])
	var e := Vector3.ZERO
	for n: Vector3 in noz:
		e += n
	e /= maxf(1.0, noz.size())
	_anchors = {
		"engine": e,
		"guns": Vector3(c.x, c.y + _box.size.y * 0.3, _box.position.z + _box.size.z * 0.08),
		"hold": Vector3(c.x, c.y - _box.size.y * 0.2, c.z + _box.size.z * 0.05),
		"shield": Vector3(_box.end.x - _box.size.x * 0.12, c.y, c.z - _box.size.z * 0.1),
		"fold": Vector3(c.x, _box.end.y - _box.size.y * 0.1, c.z + _box.size.z * 0.25),
		"bay": Vector3(c.x, _box.position.y + _box.size.y * 0.12, c.z + _box.size.z * 0.15),
		"tank": Vector3(_box.position.x + _box.size.x * 0.15, c.y, c.z + _box.size.z * 0.3),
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
	var wide := w.x > w.y * 1.05
	if wide:
		_panel.custom_minimum_size = Vector2(minf(620, w.x * 0.45), 0)
		_panel.size = Vector2(_panel.custom_minimum_size.x, 0)
		_panel.reset_size()
		_panel.position = Vector2(w.x - _panel.size.x - 16, w.y - _panel.size.y - 16)
	else:
		_panel.custom_minimum_size = Vector2(w.x - 32, 0)
		_panel.reset_size()
		_panel.position = Vector2(16, w.y - _panel.size.y - 16)


# ---------------------------------------------------------------- the panel

func pick(k: String) -> void:
	focus = k
	var a: Vector3 = _anchors.get(k, Vector3.ZERO)
	_want_target = a * 0.7
	_want_dist = _home_dist() * 0.75
	# turn so the part faces the camera: look from its side of the ship
	var flat := Vector2(a.x, a.z)
	if flat.length() > 0.3:
		_want_yaw = atan2(a.x, a.z)
		while _want_yaw - _yaw > PI:
			_want_yaw -= TAU
		while _yaw - _want_yaw > PI:
			_want_yaw += TAU
	_want_pitch = -0.55 if k == "fold" else -0.3
	refresh()


func refresh() -> void:
	if main == null or main.run == null or focus == "":
		return
	var run := main.run
	var pal := Skins.pal(skin)
	for k: String in _markers:
		(_markers[k]["glow"] as Glow).on = k == focus
	_p_icon.set_kind(String(ICONS[focus]), Icon.AMBER)
	var upgrade := Data.UPGRADE_KEYS.has(focus)
	_p_pips.visible = upgrade
	for c in _p_pips.get_children():
		c.queue_free()
	if upgrade:
		var lvl := int(run.levels[focus])
		for i in (Data.UPGRADE_COSTS[focus] as Array).size():
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(30, 30)
			pip.color = pal["bar"] if i < lvl else (pal["bar_back"] as Color).lightened(0.15)
			_p_pips.add_child(pip)
	var cost := run.upgrade_cost(focus) if upgrade else -1
	var st := _stat(focus)
	_p_now.text = str(st[0])
	_p_next.text = str(st[1])
	_p_next.modulate = pal["cheap"]
	_p_arrow.set_kind("right", pal["cheap"])
	_p_next.visible = docked and cost >= 0
	_p_arrow.visible = _p_next.visible
	_p_buy.visible = docked and cost >= 0
	_p_done.visible = upgrade and cost < 0
	if cost >= 0:
		_p_buy_l.text = str(cost)
		_p_buy.disabled = run.gold < cost
	var shield := focus == "shield"
	var tank := focus == "tank"
	_p_bar.get_parent().visible = shield or tank
	_p_bar.max_value = run.fuel_max() if tank else run.shield_max()
	_p_bar.value = run.fuel if tank else run.shield
	_p_fix.visible = false # (no repair, no fill for gold)
	_fit.call_deferred()


func _stat(k: String) -> Array:
	var run := main.run
	match k:
		"hold":
			return [run.capacity(), run.capacity() + RunState.HOLD_STEP]
		"shield":
			return [int(run.shield_max()), int(run.shield_max() + RunState.SHIELD_STEP)]
		"engine":
			return [int(run.max_speed()), int(run.max_speed()) + 9]
		"guns":
			return [int(run.gun_damage()), int(run.gun_damage()) + 6]
		"tank":
			return [int(run.fuel_max()), int(run.fuel_max()) + Data.TANK_STEP]
		"bay":
			return [int(Data.HULLS[run.kind].get("bay", 0)), ""]
		"fold":
			return ["x%d" % int(main.fold.speed_mult) if main.fold != null else "-", ""]
	return [0, 0]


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
	_cam.position = _target + dir * _dist * maxf(1.0, 1.1 / maxf(0.1, aspect))
	_cam.look_at(_target, Vector3.UP)
	# markers follow their parts on screen (in the body's scaled units)
	var k := _body.scale.x
	for key: String in _markers:
		var b: Button = _markers[key]["button"]
		var p: Vector3 = _anchors.get(key, Vector3.ZERO)
		# parts on the far side of the ship hide until it is turned round
		var c := _box.get_center()
		var far := (p - c).dot((_cam.position - c).normalized()) < -0.08 * _box.size.length()
		b.visible = _fitted.has(key) and not _cam.is_position_behind(p) and not far
		var sp := _cam.unproject_position(p) / k
		b.position = sp - b.size * 0.5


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


## A glowing ring for a component marker; brighter and pulsing when picked.
class Glow extends Control:
	var col := Color(1.0, 0.7, 0.3)
	var on := false
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		var pulse := 0.5 + 0.5 * sin(_t * 4.0)
		draw_circle(c, r, Color(0, 0, 0, 0.45))
		draw_circle(c, r * (1.0 + (0.12 * pulse if on else 0.0)), Color(col, 0.18 + (0.2 if on else 0.0)))
		draw_arc(c, r, 0.0, TAU, 40, Color(col, 0.95 if on else 0.65), 5.0 if on else 3.0, true)
