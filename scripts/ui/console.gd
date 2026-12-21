class_name Console
extends Control
## The flight controls: a cockpit console along the bottom of the screen (the user, 2026-12-20: "The controls need to
## be an interactive spaceship controls kinda like the gulp mobile controls"; 2026-12-21: "more futuristic", "a
## screen so characters can hail you", "You should only move when you move your joystick rather than the lever that
## controls speed, which should instead control the fold jump", and "modular for the components you have installed").
## ConsoleModel draws the 3D model and moves its parts, ConsoleScreen draws the screen; this takes the touches
## (several fingers at once), writes them into Hud's ControlStates that Main reads, and calls Main for the rest.
##
## - The helm (left), always there: the stick. Push it and the ship flies that way (Main._fly: how far pushed is the
##   thrust, which way is the turn); let go and it coasts to a stop. A touch anywhere on the helm takes it. Over it the
##   red hull lamp, the chart key and the ship-viewer key.
## - The centre, always there: the screen (scanner, course, readouts, hails: ConsoleScreen; its touches go there), and
##   under it the dock and leave-orbit keys, lit when they can be used.
## - The rack (right): one socket per kind of module (ShipModules.SOCKETS); what the ship has fitted fills them
##   (ShipModules.fit), blank covers the rest, and what doesn't fit becomes a button on the screen. Today: the fire
##   button (guns), the fold lever (the fold drive: flip it up to charge and engage, bring it back down to drop out; a
##   tap throws it either way) and the launch key (a fighter bay). The console refits itself when the list changes.
##
## A mouse works as a finger (the project turns mouse presses into touches). Keys stay as shortcuts (Main, FoldDrive).

var main: Main
var stick: ControlState
## (Hud's throttle state: no longer a control on the console; Main reads it as a held cruise for tools and the bot)
var lever: ControlState
var fire: ControlState
var model: ConsoleModel
var screen: ConsoleScreen
## Where the fold lever stands: 0 at rest (down) .. 1 flipped up (engaged).
var fold_pos := 0.0
var slots := {} # socket -> ShipModules row, as fitted
var _comps := ""
var _stick_touch := -1
var _lever_touch := -1
var _fire_touch := -1
var _screen_touches := {}
var _lever_from := Vector2.ZERO
var _stick_from := Vector2.ZERO
var _press := {"Dock": 0.0, "Leave": 0.0, "Chart": 0.0, "View": 0.0, "Launch": 0.0}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	model = ConsoleModel.new()
	add_child(model)
	screen = ConsoleScreen.new()
	screen.main = main
	add_child(screen)
	model.set_screen(screen.get_texture())
	ShipModules.hook("guns", func() -> bool: return main.state == Main.S.FLY,
		func() -> void: fire.held = true, func() -> void: fire.held = false)
	ShipModules.hook("fold", func() -> bool: return main.fold != null and (_engaged() or main.fold.available()),
		func() -> void: _throw(not _engaged()))
	ShipModules.hook("launch", _can_launch, func() -> void: main.wing.toggle())
	ShipModules.hook("layer_up", func() -> bool: return main.can_switch_layer(1), func() -> void: main.switch_layer(1))
	ShipModules.hook("layer_down", func() -> bool: return main.can_switch_layer(-1), func() -> void: main.switch_layer(-1))


## Is this a phone or tablet (thumbs, not a mouse)? `-- --phone` forces it for pictures.
static var phone := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") \
	or OS.get_cmdline_user_args().has("--phone")


## One unit of the layout: 720 units across a portrait phone; on a wide screen sized by its height instead, so the
## console stays under a quarter of the screen tall (a desktop, mouse and keys), or about a third on a phone held
## sideways, where the housings and the screen must stay big enough for thumbs and eyes.
func unit() -> float:
	return minf(size.x / 720.0, size.y * (0.36 if phone else 0.24) / (_metres_tall() * ConsoleModel.METRE))


static func _metres_tall() -> float:
	return ConsoleModel.MID_TALL + ConsoleModel.LIFT + 0.12


## The strip of screen the console stands in.
func strip() -> Rect2:
	var u := unit()
	var tall := _metres_tall() * ConsoleModel.METRE * u
	tall *= minf(1.0, size.x / (ConsoleModel.need_wide() * ConsoleModel.METRE * u))
	tall = ceilf(tall)
	return Rect2(0.0, size.y - tall, size.x, tall)


## How far up from the bottom the console reaches (pixels), for what must stay clear of it.
func top() -> float:
	return strip().position.y


func _fit() -> void:
	model.lay_out(strip().size, unit())


## A part's place on the screen.
func point(named: String) -> Vector2:
	_fit()
	return model.point(named) + strip().position


## A housing's rectangle on the screen ("Helm", "Rack", "Centre", "Screen").
func housing(named: String) -> Rect2:
	_fit()
	var r := model.rect_of(named)
	r.position += strip().position
	return r


func fitted(id: String) -> bool:
	for s: String in slots:
		if slots[s]["id"] == id:
			return true
	return false


func release() -> void:
	_stick_touch = -1
	_lever_touch = -1
	_fire_touch = -1
	_screen_touches.clear()
	if screen:
		screen.release_all()
	if stick:
		stick.release()
	if fire:
		fire.release()


## Refits the rack from what the ship has (ShipModules): run each frame, rebuilt only when the list changes (a hull
## bought, a part fitted or taken out at a port).
func _refit() -> void:
	var comps := ShipModules.components(main.run if main != null else null)
	var key := ",".join(comps) + "|" + str(ShipModules.extra.size())
	if key == _comps:
		return
	_comps = key
	var f := ShipModules.fit(comps, model.has_part)
	slots = f["slots"]
	model.fit(slots)
	screen.set_modules(f["screen"])


func _engaged() -> bool:
	return main != null and main.fold != null and (main.fold.busy() or main.fold.waiting())


# Throws the fold lever: on (charge and engage) or off (drop out). Refused, it knocks back.
func _throw(on: bool) -> void:
	var f := main.fold
	if f == null:
		return
	if on and not _engaged():
		if f.available():
			f.toggle()
		else:
			model.nudge()
	elif not on and _engaged():
		f.toggle()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		model.render_target_update_mode = SubViewport.UPDATE_DISABLED
		screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if _stick_touch != -1 or _fire_touch != -1 or _lever_touch != -1:
			release()
		return
	model.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_fit()
	_refit()
	if main != null and main.hud != null and main.hud.popup != null and main.hud.popup.screen == null:
		main.hud.popup.screen = screen # (hails open on this screen: PopupUI.hail)
	for k: String in _press:
		_press[k] = move_toward(_press[k], 0.0, delta * 4.0)
	var fold: FoldDrive = main.fold if main != null else null
	# (FoldDrive still builds its flat spiral button into the flight view: retired, the fold lever replaces it)
	if fold != null and fold.button != null and fold.button.visible:
		fold.button.visible = false
	var on := _engaged()
	if _lever_touch == -1:
		fold_pos = move_toward(fold_pos, 1.0 if on else 0.0, delta * 6.0)
	var charging := fold != null and fold.mode == FoldDrive.F.CHARGE
	var charge := clampf(fold._t / maxf(fold.charge_time, 0.01), 0.0, 1.0) if charging else 0.0
	var hull_low := false
	if main != null and main.run != null:
		hull_low = main.run.hull < main.run.max_hull() * 0.3
	model.show_state(stick.value, fold_pos, fire.held, charging, charge,
		fold != null and fold.mode == FoldDrive.F.FOLD, hull_low, {
		"Dock": [_can_dock(), _press["Dock"]],
		"Leave": [_can_leave(), _press["Leave"]],
		"Chart": [true, _press["Chart"]],
		"View": [true, _press["View"]],
		"Launch": [_can_launch(), _press["Launch"]],
	}, delta)
	screen.step(delta)
	queue_redraw()


func _can_dock() -> bool:
	# (not while climbing out of the world being left; a station has no orbit, so orbit_planet is -1 there, as is
	# _leaving when not leaving: comparing the two alone kept the key dark at every station)
	return main != null and main.near_planet >= 0 and main.state == Main.S.FLY \
		and not (main._leaving >= 0 and main.orbit_planet == main._leaving)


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
			var moved := t.position.distance_to(_lever_from)
			_throw(not _engaged() if moved < 0.12 * px else fold_pos > 0.5)
		elif _screen_touches.has(t.index):
			_screen_touches.erase(t.index)
			screen.release(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_touch:
			_push(d.position, px)
		elif d.index == _lever_touch:
			_pull(d.position)


# A finger came down on the console: which part does it take? True if it took one.
func _touch(index: int, at: Vector2, px: float) -> bool:
	for k: String in ["Chart", "View", "Dock", "Leave", "Launch"]:
		if k == "Launch" and not fitted("launch"):
			continue
		if at.distance_to(point(k)) < 0.36 * px:
			_press[k] = 1.0
			match k:
				"Chart":
					main.open_map()
				"View":
					if main.state == Main.S.FLY and main.hud.has_method("open_viewer"):
						main.hud.call("open_viewer")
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
	var glass := housing("Screen")
	if glass.has_point(at):
		var local := (at - glass.position) / glass.size * Vector2(ConsoleScreen.SIZE)
		if screen.press(index, local):
			_screen_touches[index] = true
		return true
	if main.state != Main.S.FLY:
		return housing("Centre").has_point(at) # (while a hail waits, only the screen answers)
	if housing("Helm").grow(0.2 * px).has_point(at) and _stick_touch == -1:
		_stick_touch = index
		var home := point("Stick")
		_stick_from = home if at.distance_to(home) < 0.8 * px else at
		_push(at, px)
		return true
	if housing("Rack").grow(0.2 * px).has_point(at):
		if fitted("fold"):
			var hi := point("FoldHi")
			var lo := point("FoldLo")
			if absf(at.x - hi.x) < 0.4 * px and at.y > hi.y - 0.35 * px and at.y < lo.y + 0.35 * px and _lever_touch == -1:
				_lever_touch = index
				_lever_from = at
				return true
		if fitted("guns") and _fire_touch == -1:
			_fire_touch = index
			fire.held = true
			return true
		return true
	return housing("Centre").has_point(at)


func _push(at: Vector2, px: float) -> void:
	var pushed := (at - _stick_from) / (0.6 * px)
	stick.value = Vector2(pushed.x, -pushed.y).limit_length(1.0)


func _pull(at: Vector2) -> void:
	var hi := point("FoldHi")
	var lo := point("FoldLo")
	fold_pos = clampf((lo.y - at.y) / maxf(lo.y - hi.y, 1.0), 0.0, 1.0) # (up engages)


func _draw() -> void:
	draw_texture_rect(model.get_texture(), strip(), false)
