class_name Console
extends Control
## The flight controls: a cockpit console along the bottom of the screen (the user, 2026-12-20: "The controls need to
## be an interactive spaceship controls kinda like the gulp mobile controls"; 2026-12-21: "more futuristic", "a
## screen so characters can hail you", "You should only move when you move your joystick rather than the lever that
## controls speed, which should instead control the fold jump", and "modular for the components you have installed").
## Since 2026-12-23 the approved desk (console v4, tools/build_console_v4.py), with no layer keys (the user removed
## layers). ConsoleModel draws the desk and moves its parts, ConsoleScreen draws the round glass; this lays them out,
## takes the touches (several fingers at once) through the desk's own camera, writes them into Hud's ControlStates that
## Main reads, and calls Main for the rest.
##
## - The helm (left), always there: the stick. Push it and the ship flies that way (Main._fly: how far pushed is the
##   thrust, which way is the turn); let go and it coasts to a stop. A touch anywhere left of the centre shelf takes it.
## - The centre, always there: the round glass (scanner, course, hails: ConsoleScreen; its touches go there), the
##   collar's lamps round it (hull, fuel, fold), and under it the chart key (the model's "Chart") and the ship-viewer
##   key ("View"), always lit. Landing and leaving orbit are FlightPops: buttons that pop up over the glass and the
##   stick only when they can be used.
## - The rack (right): one socket per kind of module (ShipModules.SOCKETS); what the ship has fitted fills them
##   (ShipModules.fit), blank covers the rest, and what doesn't fit becomes a button on the glass. Today: the fire
##   button (guns; the rest of the rack is its touch), the fold lever (flip it up to charge and engage, bring it back
##   down to drop out; a tap throws it either way) and the launch key (a fighter bay, only on ships with one).
##
## Held sideways the desk is cut at the centre shelf's seams: helm in the left corner, rack in the right, the centre in
## the middle (ConsoleModel.pieces). A mouse works as a finger (the project turns mouse presses into touches). Keys stay
## as shortcuts (Main, FoldDrive).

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
var _press := {"Chart": 0.0, "View": 0.0, "Launch": 0.0}
var pops: FlightPops
var _laid := ""
var _glass := {}

## Touch reach (m on the desk): a key's circle, the lever's band either side of its line, the stick's push for full.
const R_KEY := 0.45
const R_LEVER := 0.5
const STICK_FULL := 0.6
## Old names of the keys (before the v4 desk), for scripts that still ask for them.
const OLD_NAMES := {"Dock": "Chart", "Leave": "View"}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	model = ConsoleModel.new()
	add_child(model)
	screen = ConsoleScreen.new()
	screen.main = main
	add_child(screen)
	pops = FlightPops.new()
	add_child(pops)
	ShipModules.hook("guns", func() -> bool: return main.state == Main.S.FLY,
		func() -> void: fire.held = true, func() -> void: fire.held = false)
	ShipModules.hook("fold", func() -> bool: return main.fold != null and (_engaged() or main.fold.available()),
		func() -> void: _throw(not _engaged()))
	ShipModules.hook("launch", _can_launch, func() -> void: main.wing.toggle())


## Is this a phone or tablet (thumbs, not a mouse)? `-- --phone` forces it for pictures.
static var phone := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") \
	or OS.get_cmdline_user_args().has("--phone")


## Held sideways (wider than tall): the desk is split.
func wide() -> bool:
	return size.x > size.y


## One unit of the layout: 1 on a portrait phone (720 units across), less when the strip is shorter than that.
func unit() -> float:
	return minf(size.x / 720.0, strip().size.y / (720.0 / ConsoleModel.ASPECT))


## The strip of screen the console stands in: the screen's width; upright as tall as the desk's view at that width
## (~26% of a 390x844 phone), held sideways 30% of the height on a phone, 24% on a desktop.
func strip() -> Rect2:
	var tall := size.y * (0.3 if phone else 0.24) if wide() else size.x / ConsoleModel.ASPECT
	tall = ceilf(tall)
	return Rect2(0.0, size.y - tall, size.x, tall)


## How far up from the bottom the console reaches (pixels), for what must stay clear of it: in flight, the pop-up
## buttons over it too (so the chase camera keeps the ship above them).
func top() -> float:
	var y := strip().position.y
	if pops != null and main != null and main.state == Main.S.FLY:
		y = minf(y, pops.top())
	return y


var _seen_draws := -1
var _fresh := 0


func _fit() -> void:
	var s := strip()
	var k := get_viewport().get_final_transform().get_scale().x if is_inside_tree() else 1.0
	var key := "%s|%s|%.3f" % [s, wide(), k]
	if key == _laid:
		return
	_laid = key
	model.lay_out(s.size, k, wide())
	_glass = model.glass()
	_fresh = 3
	queue_redraw()


## A part's place on the screen: "Stick", "StickTop", "Fire", "FoldLo", "FoldHi", "FoldGrip", "Chart", "View",
## "Launch", "Screen" (old names "Dock" and "Leave" are the chart and viewer keys).
func point(named: String) -> Vector2:
	_fit()
	return model.point(OLD_NAMES.get(named, named)) + strip().position


## A part of the desk as a rectangle on the screen ("Helm", "Centre", "Rack", "Screen"), for older scripts and the
## pop-ups: the helm left of the centre shelf, the rack right of it, the screen round the glass.
func housing(named: String) -> Rect2:
	_fit()
	var s := strip()
	var l := model.cut_l
	var r := model.rack_x()
	match named:
		"Helm":
			return Rect2(s.position, Vector2(l, s.size.y))
		"Rack":
			return Rect2(s.position.x + r, s.position.y, s.size.x - r, s.size.y)
		"Screen":
			var c: Vector2 = _glass["c"]
			var e := Vector2(absf(_glass["u"].x) + absf(_glass["v"].x), absf(_glass["u"].y) + absf(_glass["v"].y))
			return Rect2(s.position + c - e, e * 2.0)
	var m := model.pieces()[1 if model.split else 0][1] as Rect2 # (the centre: held sideways, its own piece)
	if not model.split:
		m = Rect2(l, 0.0, r - l, s.size.y)
	return Rect2(s.position + m.position, m.size)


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
		screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if _stick_touch != -1 or _fire_touch != -1 or _lever_touch != -1:
			release()
		return
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_fit()
	_refit()
	# Draw the strip again once the desk has drawn a frame (and its first frames after a lay-out): drawn before the
	# desk's and the glass's pictures first exist, the strip showed nothing but the overlay key until something else
	# asked for a redraw (2026-12-23, seen in every flight still).
	if model.draws != _seen_draws or _fresh > 0:
		_seen_draws = model.draws
		_fresh -= 1
		queue_redraw()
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
	var hull := 1.0
	var fuel := 1.0
	if main != null and main.run != null:
		hull = main.run.hull / maxf(main.run.max_hull(), 1.0)
		fuel = main.run.fuel / maxf(main.run.fuel_max(), 0.01)
	model.show_state(stick.value, fold_pos, fire.held, charging, charge,
		fold != null and fold.mode == FoldDrive.F.FOLD, hull, fuel, {
		"Chart": [true, _press["Chart"]],
		"View": [true, _press["View"]],
		"Launch": [_can_launch(), _press["Launch"]],
	}, delta)
	var flying := main != null and main.state == Main.S.FLY
	# the pop-ups stand on the glass's top rim and the stick's head
	var g_top: Vector2 = strip().position + _glass["c"] - _glass["v"]
	pops.step(delta, flying and _can_dock(), g_top, flying and _can_leave(), point("StickTop"), unit())
	screen.step(delta)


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
			var pop := pops.hit(t.position)
			if pop != "":
				if pop == "land" and _can_dock():
					main.dock_near()
				elif pop == "leave" and _can_leave():
					main.leave_orbit()
				get_viewport().set_input_as_handled()
				return
			if t.position.y < strip().position.y - 0.2 * px:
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


## Where a place on the screen falls on the glass: -1..1 across and down (past 1 off the glass).
func on_glass(at: Vector2) -> Vector2:
	_fit()
	var u: Vector2 = _glass["u"]
	var v: Vector2 = _glass["v"]
	var d: Vector2 = at - strip().position - _glass["c"]
	var det := u.x * v.y - u.y * v.x
	if absf(det) < 0.001:
		return Vector2(9, 9)
	return Vector2(d.x * v.y - d.y * v.x, u.x * d.y - u.y * d.x) / det


# A finger came down on the console: which part does it take? True if it took one.
func _touch(index: int, at: Vector2, px: float) -> bool:
	var s := strip()
	for k: String in ["Chart", "View", "Launch"]:
		if k == "Launch" and not fitted("launch"):
			continue
		if at.distance_to(point(k)) < R_KEY * px:
			_press[k] = 1.0
			match k:
				"Chart":
					main.open_map()
				"View": # (the overlay key since 2026-12-23; the top bar's ship button keeps the viewer)
					if main.hud.overlay != null:
						main.hud.overlay.cycle()
						queue_redraw()
				"Launch":
					if _can_launch():
						main.wing.toggle()
			return true
	# the glass and its collar (a tap on the collar counts at the glass's edge)
	var g := on_glass(at)
	if g.length() < 1.5:
		g = g.limit_length(1.0)
		if screen.press(index, (g * 0.5 + Vector2(0.5, 0.5)) * Vector2(ConsoleScreen.SIZE)):
			_screen_touches[index] = true
		return true
	if main.state != Main.S.FLY:
		return model.on_desk(at.x - s.position.x) # (while a hail waits, only the glass answers)
	if at.x < housing("Helm").end.x and _stick_touch == -1:
		_stick_touch = index
		var home := point("Stick")
		_stick_from = home if at.distance_to(home) < 0.8 * px else at
		_push(at, px)
		return true
	var rack := housing("Rack")
	if at.x > rack.position.x:
		if fitted("fold") and _lever_touch == -1 and _lever_band(px).has_point(at):
			_lever_touch = index
			_lever_from = at
			return true
		if fitted("guns") and _fire_touch == -1:
			_fire_touch = index
			fire.held = true
		return true
	return model.on_desk(at.x - s.position.x) # (held sideways the view between the pieces is open)


# The lever's touch band: its grip at rest and thrown, R_LEVER either side.
func _lever_band(px: float) -> Rect2:
	var grips := model.lever_band()
	var lo := point("FoldLo")
	var half := R_LEVER * px
	var top_y := minf(grips[0].y, grips[1].y) + strip().position.y
	return Rect2(lo.x - half, top_y - 0.55 * half, half * 2.0, lo.y - top_y + 1.05 * half)


func _push(at: Vector2, px: float) -> void:
	var pushed := (at - _stick_from) / (STICK_FULL * px)
	stick.value = Vector2(pushed.x, -pushed.y).limit_length(1.0)


func _pull(at: Vector2) -> void:
	var g := model.lever_band()
	var lo: float = g[0].y + strip().position.y
	var hi: float = g[1].y + strip().position.y
	fold_pos = clampf((lo - at.y) / maxf(lo - hi, 1.0), 0.0, 1.0) # (up engages)


func _draw() -> void:
	var s := strip()
	var tex := model.get_texture()
	for p in model.pieces():
		var r: Rect2 = p[1]
		draw_texture_rect_region(tex, Rect2(r.position + s.position, r.size), p[0])
	# the glass: the screen's picture laid on the glass's own triangles as drawn
	if not _glass.is_empty():
		var pts := PackedVector2Array()
		for q: Vector2 in _glass["points"]:
			pts.append(q + s.position)
		var cols := PackedColorArray()
		cols.resize(pts.size())
		cols.fill(Color.WHITE)
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _glass["index"], pts, cols, _glass["uvs"],
			PackedInt32Array(), PackedFloat32Array(), screen.get_texture().get_rid())
	_draw_overlay_key()


## The overlay key's symbol over the model's old viewer relief (until the model carries its own): two routes
## crossing over a border line, the lit parts by the overlay's mode.
func _draw_overlay_key() -> void:
	if main == null or main.hud == null or main.hud.overlay == null:
		return
	var c := point("View")
	var r := 0.27 * model.px_per_metre()
	draw_circle(c, r, Color(0.07, 0.055, 0.04), true, -1.0, true)
	draw_arc(c, r, 0.0, TAU, 32, Color(0.55, 0.4, 0.22), maxf(1.0, r * 0.08), true)
	FlightOverlay.draw_symbol(self, c, r * 0.6, FlightOverlay.mode, Color(1.0, 0.78, 0.36), Color(0.42, 0.33, 0.22))
