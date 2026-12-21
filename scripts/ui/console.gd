class_name Console
extends Control
## The flight controls: a dusty desert-tech cockpit console along the bottom of the screen (the user, 2026-12-20:
## "The controls need to be an interactive spaceship controls kinda like the gulp mobile controls"). ConsoleModel
## draws the 3D model and moves its parts; this takes the touches (several fingers at once: steer, throttle and fire
## together), writes them into Hud's ControlStates that Main reads, calls Main for the one-shot controls, and draws
## the docking planet's name over the console.
##
## - The helm (left): the stick. A touch anywhere on the helm takes it; on the stick itself it pushes from the
##   stick's middle, elsewhere from where the finger came down. Over it, a red hull lamp (flashes when the hull is
##   low) and the chart key.
## - The centre: the fold lever. A tap on it (or anywhere on the centre housing above the keys) throws it over and
##   the drive charges, its five lamps lighting one by one, then pulse while folding; another tap throws it back.
##   Under it the dock key and the leave-orbit key, lit when they can be used.
## - The engine (right): the throttle slides in its slot and stays where it is left; the big button fires while it
##   is held. A touch near the slot takes the throttle; anywhere else on the engine fires. The dial is the speed.
##   Over them the launch key: a carrier with fighters puts them out, and calls them home (lit when it can).
##
## A mouse works as a finger (the project turns mouse presses into touches). Keys stay as shortcuts (Main, FoldDrive).

var main: Main
var stick: ControlState
var lever: ControlState
var fire: ControlState
var model: ConsoleModel
var _stick_touch := -1
var _lever_touch := -1
var _fire_touch := -1
var _stick_from := Vector2.ZERO
var _press := {"Dock": 0.0, "Leave": 0.0, "Chart": 0.0, "Launch": 0.0}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	model = ConsoleModel.new()
	add_child(model)


## Is this a phone or tablet (thumbs, not a mouse)? `-- --phone` forces it for pictures.
static var phone := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") \
	or OS.get_cmdline_user_args().has("--phone")


## One unit of the layout: 720 units across a portrait phone; on a wide screen sized by its height instead, so the
## console stays about a fifth of the screen tall (a desktop, mouse and keys), or about a third on a phone held
## sideways, where the housings must stay big enough for thumbs.
func unit() -> float:
	return minf(size.x / 720.0, size.y / (880.0 if phone else 1300.0))


## The strip of screen the console stands in.
func strip() -> Rect2:
	var u := unit()
	var tall := (ConsoleModel.SIDE_TALL + ConsoleModel.LIFT + 0.12) * ConsoleModel.METRE * u
	tall *= minf(1.0, size.x / ((ConsoleModel.SIDE_WIDE * 2.0 + ConsoleModel.MID_WIDE + ConsoleModel.GAP * 4.0) * ConsoleModel.METRE * u))
	tall = ceilf(tall)
	return Rect2(0.0, size.y - tall, size.x, tall)


## How far up from the bottom the console reaches (pixels), for what must stay clear of it.
func top() -> float:
	return strip().position.y


func _fit() -> void:
	var r := strip()
	model.lay_out(r.size, unit())


## A part's place on the screen.
func point(named: String) -> Vector2:
	_fit()
	return model.point(named) + strip().position


func housing(named: String) -> Rect2:
	_fit()
	var r := model.rect_of(named)
	r.position += strip().position
	return r


func release() -> void:
	_stick_touch = -1
	_lever_touch = -1
	_fire_touch = -1
	if stick:
		stick.release()
	if fire:
		fire.release()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		model.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if _stick_touch != -1 or _fire_touch != -1 or _lever_touch != -1:
			release()
		return
	model.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_fit()
	for k: String in _press:
		_press[k] = move_toward(_press[k], 0.0, delta * 4.0)
	var fold: FoldDrive = main.fold if main != null else null
	# (FoldDrive still builds its flat spiral button into the flight view: retired, the fold lever replaces it)
	if fold != null and fold.button != null and fold.button.visible:
		fold.button.visible = false
	var fold_on := fold != null and fold.busy()
	var charging := fold_on and fold.mode == FoldDrive.F.CHARGE
	var charge := clampf(fold._t / maxf(fold.charge_time, 0.01), 0.0, 1.0) if charging else (1.0 if fold_on else 0.0)
	var speed := 0.0
	var hull_low := false
	if main != null and main.ship != null and main.run != null:
		speed = main.ship.speed / maxf(main.run.max_speed() * 1.15, 1.0)
		hull_low = main.run.hull < main.run.max_hull() * 0.3
	model.show_state(stick.value, lever.lever, fire.held, fold_on, charge, fold_on and not charging, speed, hull_low, {
		"Dock": [_can_dock(), _press["Dock"]],
		"Leave": [_can_leave(), _press["Leave"]],
		"Chart": [false, _press["Chart"]],
		"Launch": [_can_launch(), _press["Launch"]],
	}, delta)
	queue_redraw()


func _can_dock() -> bool:
	return main != null and main.near_planet >= 0 and main.state == Main.S.FLY and main.orbit_planet != main._leaving


func _can_launch() -> bool:
	return main != null and main.wing != null and main.wing.usable()


func _can_leave() -> bool:
	# (the same test as Main.leave_orbit, so the key is never lit when pressing it would do nothing)
	return main != null and main.can_leave()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or main == null:
		return
	var px := model.px_per_metre()
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if t.position.y < top() - 0.2 * px:
				return
			if _touch(t.index, t.position, px):
				get_viewport().set_input_as_handled()
		elif t.index == _stick_touch:
			_stick_touch = -1
			stick.value = Vector2.ZERO
		elif t.index == _fire_touch:
			_fire_touch = -1
			fire.held = false
		elif t.index == _lever_touch:
			_lever_touch = -1
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_touch:
			_push(d.position, px)
		elif d.index == _lever_touch:
			_pull(d.position)


# A finger came down on the console: which part does it take? True if it took one.
func _touch(index: int, at: Vector2, px: float) -> bool:
	var helm := housing("Helm").grow(0.2 * px)
	var engine := housing("Engine").grow(0.2 * px)
	var centre := housing("Centre").grow(0.1 * px)
	for k: String in ["Chart", "Dock", "Leave", "Launch"]:
		if at.distance_to(point(k)) < (0.36 if k == "Launch" else 0.4) * px:
			_press[k] = 1.0
			match k:
				"Chart":
					main.open_map()
				"Dock":
					if _can_dock():
						main.dock_near()
				"Leave":
					if _can_leave():
						main.leave_orbit()
				"Launch":
					if _can_launch():
						main.wing.toggle()
			return true
	if centre.has_point(at):
		if main.fold != null:
			if main.fold.busy() or main.fold.available():
				main.fold.toggle()
			else:
				model.nudge() # refused (in a planet's orbit, say): the lever knocks against its stop
		return true
	if helm.has_point(at) and _stick_touch == -1:
		_stick_touch = index
		var home := point("Stick")
		_stick_from = home if at.distance_to(home) < 1.0 * px else at
		_push(at, px)
		return true
	if engine.has_point(at):
		var lo := point("ThrottleLo")
		var hi := point("ThrottleHi")
		var near_slot := absf(at.x - lo.x) < 0.42 * px and at.y > hi.y - 0.35 * px and at.y < lo.y + 0.35 * px
		if near_slot and _lever_touch == -1:
			_lever_touch = index
			_pull(at)
			return true
		if _fire_touch == -1:
			_fire_touch = index
			fire.held = true
			return true
	return false


func _push(at: Vector2, px: float) -> void:
	var pushed := (at - _stick_from) / (0.75 * px)
	stick.value = Vector2(pushed.x, -pushed.y).limit_length(1.0)


func _pull(at: Vector2) -> void:
	var lo := point("ThrottleLo")
	var hi := point("ThrottleHi")
	lever.set_lever((lo.y - at.y) / maxf(lo.y - hi.y, 1.0))


func _draw() -> void:
	var r := strip()
	draw_texture_rect(model.get_texture(), r, false)
	# the planet that can be docked at, named over the dock key
	if _can_dock():
		var font := get_theme_default_font()
		var high := int(maxf(28.0 * unit(), 14.0))
		var text := Data.planet_name(main.near_planet)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, high).x
		var at := Vector2(size.x * 0.5 - w * 0.5, housing("Centre").position.y - 0.18 * model.px_per_metre())
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, high, int(6.0 * unit()) + 2, Color(0, 0, 0, 0.8))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, high, Color(1.0, 0.82, 0.5))
