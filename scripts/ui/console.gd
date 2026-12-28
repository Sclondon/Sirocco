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
##   collar round it, and under it the chart key (the model's "Chart", wearing the game's logo, Gust) and the overlay
##   key ("View"), always lit. **The glass is the dock key** (the user, 2026-12-23: "Your radar screen should just turn
##   into the dock button on screen"): while you can dock, the scanner closes into the dock symbol in teal, the collar
##   catches teal, and a tap anywhere on glass or collar docks (`dock_on`; held `DOCK_HOLD` past the edge of reach, taps
##   in the first `DOCK_GRACE` ignored, a hail on the glass first). **Leave is a plate of the desk** (the user, same
##   day: "The leave button then instead should pop up above the radar, and not just a disembodied button but like a
##   digetic panel pops up out of rhe controls"; then "The exit button should pop up right here, not block your ship"):
##   out of a slot at the back of the helm shelf, standing left of the radar between it and the stick, while you can
##   leave (`ConsoleModel.show_plate`; its symbol is FlightGlyphs.LEAVE, the user's pick). FlightPops' land and leave buttons are retired (kept, never asked for).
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
var _press := {"Chart": 0.0, "View": 0.0, "Ship": 0.0, "Launch": 0.0}
var pops: FlightPops
## The glass as the dock key: on while docking can be done (held DOCK_HOLD after it can't), _dock_k its 0..1 change.
const DOCK_TIME := 0.25
const DOCK_HOLD := 0.5
const DOCK_GRACE := 0.2
var dock_on := false
var _dock_k := 0.0
var _dock_lost := 0.0
var _dock_since := 9.0
var _dock_press := 0.0
var _dock_pulse := -1.0
## The leave plate left of the radar: up in PLATE_UP s with a small overshoot, its face flickering on; down in
## PLATE_DOWN s, face off first. plate_on while it applies; _plate_t 0..1 its travel.
const PLATE_UP := 0.4
const PLATE_DOWN := 0.3
const PLATE_GAP := 20.0 # canvas units (~11 px on a 390 phone) round the plate's touch area that the glass doesn't take
var plate_on := false
var _plate_t := 0.0
var _leave_t := 0.0
var _plate_full := 0.0
var _plate_press := 0.0
var _laid := ""
var _glass := {}

## Touch reach (m on the desk): a key's circle, the lever's band either side of its line, the stick's push for full.
const R_KEY := 0.45
const R_LEVER := 0.62 # (grown with the big grip, 2026-12-23)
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
	bubble = FuelBubble.new()
	bubble.console = self
	add_child(bubble)
	ledger = Ledger.new()
	ledger.console = self
	add_child(ledger)
	band = ShieldBand.new()
	add_child(band)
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


## How tall the desk stands from the screen's foot with all that rises past its strip (the plate, the globe, the glass tube):
## DeskSwap moves it that far down.
func tall() -> float:
	return strip().size.y * (1.0 + (ConsoleModel.TOP_K_WIDE if wide() else ConsoleModel.TOP_K)) + 12.0


## Docked: the glass is no longer the land key and the leave plate is down, so neither shows when the desk comes back.
func settle() -> void:
	dock_on = false
	_dock_k = 0.0
	_dock_press = 0.0
	_dock_pulse = -1.0
	screen.dock_k = 0.0
	screen.dock_press = 0.0
	screen.dock_pulse = -1.0
	plate_on = false
	_plate_t = 0.0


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
## "Ship", "Launch", "Screen" (old names "Dock" and "Leave" are the chart and viewer keys).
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
			if bubble != null and main.run != null and main.run.dry(): # (dry: no fold; the empty bubble shakes)
				bubble.shake()
	elif not on and _engaged():
		f.toggle()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		# (the projection settles even while the desk is hidden, so it never comes back dark)
		_proj = _box_projection()
		_proj_off = 1.0 if _proj > 0.0 else 0.0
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
	_step_proj(delta)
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
	model.fold_dead = main != null and main.run != null and main.run.dry() # (dry: the lever's lamps go out)
	model.show_state(stick.value, fold_pos, fire.held, charging, charge,
		fold != null and fold.mode == FoldDrive.F.FOLD, hull, fuel, {
		"Chart": [true, _press["Chart"]],
		"View": [true, _press["View"], _overlay_glow()],
		"Ship": [true, _press["Ship"]],
		"Launch": [_can_launch(), _press["Launch"]],
	}, delta)
	var flying := main != null and main.state == Main.S.FLY
	# the pop-ups stand on the glass's top rim and the stick's head
	var g_top: Vector2 = strip().position + _glass["c"] - _glass["v"]
	pops.step(delta, false, g_top, false, point("StickTop"), unit()) # (retired: the glass docks, the plate leaves)
	_step_plate(delta, flying)
	_step_dock(delta, flying)
	_step_tanks(delta)
	screen.fight = main.traffic != null and main.traffic.in_fight()
	screen.step(delta)


# The plate rising out of the helm shelf left of the radar while leaving applies, and folding away.
func _step_plate(delta: float, flying: bool) -> void:
	plate_on = flying and _can_leave()
	var t0 := _plate_t
	_plate_t = move_toward(_plate_t, 1.0 if plate_on else 0.0, delta / (PLATE_UP if plate_on else PLATE_DOWN))
	_plate_full = _plate_full + delta if plate_on and _plate_t >= 1.0 else 0.0
	_plate_press = move_toward(_plate_press, 0.0, delta * 4.0)
	var pos := _back(_plate_t) if plate_on else smoothstep(0.0, 1.0, _plate_t)
	var face := 0.0
	if plate_on and _plate_t > 0.75: # (its face flickers on as it settles)
		face = 1.0 if _plate_full > 0.18 else (1.0 if fmod(Time.get_ticks_msec() * 0.001, 0.09) < 0.05 else 0.25)
	# the leave symbol moving (FlightGlyphs.draw's leave, on the plate's two glows: the near chevron and curve lift,
	# then the far one, then a rest), quicker when pressed; stepped at 15 a second, as each step draws the desk again
	var near := 1.0
	var far := 1.0
	if face >= 1.0:
		_leave_t += get_process_delta_time() * (1.0 + 1.2 * minf(1.0, _plate_press * 3.0))
		var t := snappedf(FlightGlyphs.loop(_leave_t, 1.5), 0.05)
		near = 0.55 + 0.6 * maxf(0.0, 1.0 - absf(t - 0.2) / 0.22)
		far = 1.0 + 0.8 * maxf(0.0, 1.0 - absf(t - 0.38) / 0.22)
	else:
		_leave_t = 0.0
	model.show_plate(pos, clampf(_plate_t * 3.0, 0.0, 1.0), face, _plate_press, near, far)
	if _plate_t > 0.0 or t0 > 0.0:
		queue_redraw()


# The gauge tubes over the fold lever (the user, 2026-12-23: "Shield health and fuel should have dedicated panels
# gauges above the hyperjump toggle", then "I think you should only have a shield gauge its just about protecting the
# cards, if you get hit without shields thats it"). Levels move smoothly; a drop (a hit) flickers the glass and jolts
# the level past where it lands; under LOW it pulses red; the shield empty goes dark with a crack of light, then its
# crack pulses red (the next hit is the last). Fuel shows dimmer the part a fold to the set course would burn.
const LOW := 0.25
var _tank := {"Shield": 1.0}
var _tank_jolt := {"Shield": 0.0}
var _tank_flick := {"Shield": 0.0}
var bubble: FuelBubble # the fuel gauge: FuelBubble, drawn in 2D over the desk's claw
var ledger: Ledger # money and cards held, on the left panel's glass (Ledger)
var band: ShieldBand # the shield: the band over the radar (ShieldBand), drawn in 2D between the desk's caps
## The band's radius and half width in the glass's own units (the builder's BAND_R / RADAR_R and BAND_HALF / RADAR_R).
const BAND_R := 1.46
const BAND_HALF := 0.19
var _crack_flash := 0.0
var _was_empty := false


func _step_tanks(delta: float) -> void:
	var want := {"Shield": 1.0}
	var keep := 2.0
	if main != null and main.run != null:
		var r: RunState = main.run
		if r.has_method("shield_max"):
			want["Shield"] = clampf(float(r.get("shield")) / maxf(float(r.call("shield_max")), 0.01), 0.0, 1.0)
	if bubble != null and model.has_part("Bubble"):
		var bc := point("Bubble")
		bubble.step(delta, bc, point("BubbleRim").distance_to(bc), main)
	if ledger != null and model.has_part("LedgerTL") and main != null:
		ledger.step(delta, PackedVector2Array([point("LedgerTL"), point("LedgerTR"), point("LedgerBR"), point("LedgerBL")]),
			main.run)
	if band != null and model.has_part("BandC"):
		band.step(delta, point("BandC"), point("BandX"), point("BandY"), point("BandEnd0"), point("BandEnd1"), BAND_R,
			BAND_HALF, want["Shield"])
	var t := Time.get_ticks_msec() * 0.001
	var tubes := {}
	for nm: String in _tank:
		var w: float = want[nm]
		if w < _tank[nm] - 0.03: # (a hit, or a gulp: jolt past and flicker)
			_tank_jolt[nm] = minf(0.08, (_tank[nm] - w) * 0.5)
			_tank_flick[nm] = 0.35
			_tank[nm] = w
		else:
			_tank[nm] = move_toward(_tank[nm], w, delta * (0.6 + 2.0 * absf(w - _tank[nm])))
		_tank_jolt[nm] = move_toward(_tank_jolt[nm], 0.0, delta * 0.4)
		_tank_flick[nm] = maxf(0.0, _tank_flick[nm] - delta)
		var lv := maxf(0.0, _tank[nm] - _tank_jolt[nm])
		var col: Color = ConsoleModel.TANK_COL[nm]
		var b := 1.3
		if lv < LOW:
			var pulse := 0.5 + 0.5 * sin(t * 7.0)
			col = col.lerp(ConsoleModel.TANK_LOW, 0.4 + 0.6 * pulse)
			b = 1.0 + 0.6 * pulse
		if _tank_flick[nm] > 0.0:
			b *= 0.35 if fmod(t, 0.08) < 0.04 else 1.6
		tubes[nm] = [lv, keep if nm == "Fuel" else 2.0, col, b]
	var empty: bool = _tank["Shield"] <= 0.001
	if empty and not _was_empty:
		_crack_flash = 0.3
	_was_empty = empty
	_crack_flash = maxf(0.0, _crack_flash - delta)
	var crack := 0.0
	if empty:
		crack = 0.55 + 0.45 * sin(t * 6.0)
		tubes["Shield"][2] = ConsoleModel.TANK_LOW # (dark glass, its crest red and pulsing)
		tubes["Shield"][3] = 0.4 + 0.5 * (0.5 + 0.5 * sin(t * 6.0))
	if _crack_flash > 0.0:
		crack = 3.0 * _crack_flash / 0.3 + crack
	model.show_tanks(tubes, crack)


# Rises past its stand a little and settles (easeOutBack).
func _back(t: float) -> float:
	var c := 1.4
	var u := t - 1.0
	return 1.0 + (c + 1.0) * u * u * u + c * u * u


## The plate's touch area on the screen (empty while it is down or folding).
func plate_rect() -> Rect2:
	if not plate_on or _plate_t < 0.7:
		return Rect2()
	var r := model.plate_rect()
	return Rect2(r.position + strip().position, r.size)


## On the round plate: its touch area is the disc as drawn (an ellipse, seen at a slant), `grow` more round it.
func on_plate(at: Vector2, grow := 0.0) -> bool:
	var r := plate_rect()
	if not r.has_area():
		return false
	var d := (at - r.get_center()) / (r.size * 0.5 + Vector2(grow, grow))
	return d.length_squared() <= 1.0


# The glass turning into the dock key and back.
func _step_dock(delta: float, flying: bool) -> void:
	var want := flying and _can_dock() and not screen.hailing
	var was := dock_on
	if want:
		_dock_lost = 0.0
		dock_on = true
	elif not flying or screen.hailing:
		dock_on = false
	elif dock_on:
		_dock_lost += delta
		if _dock_lost >= DOCK_HOLD:
			dock_on = false
	if dock_on != was:
		_dock_since = 0.0
		_dock_pulse = 0.0 if dock_on else -1.0
	_dock_since += delta
	var k0 := _dock_k
	_dock_k = move_toward(_dock_k, 1.0 if dock_on else 0.0, delta / DOCK_TIME)
	if _dock_pulse >= 0.0:
		_dock_pulse += delta
		if _dock_pulse > 1.2:
			_dock_pulse = -1.0
	var p0 := _dock_press
	_dock_press = move_toward(_dock_press, 0.0, delta * 5.0)
	screen.dock_k = _dock_k
	screen.dock_pulse = _dock_pulse
	screen.dock_press = _dock_press
	if _dock_k > 0.0 or k0 > 0.0 or p0 > 0.0:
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
		if bubble != null and bubble.touch(t.index, t.position, t.pressed, main,
				point("FoldGrip") if model.has_part("FoldGrip") else Vector2.INF):
			get_viewport().set_input_as_handled()
			return
		if t.pressed:
			if on_plate(t.position, 4.0):
				_plate_press = 1.0
				if _can_leave():
					main.leave_orbit()
				get_viewport().set_input_as_handled()
				return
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
	for k: String in ["Chart", "View", "Ship", "Launch"]:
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
				"Ship": # (the ship viewer: your components, as the top bar's ship key)
					main.hud.open_viewer()
				"Launch":
					if _can_launch():
						main.wing.toggle()
			return true
	# the glass and its collar (a tap on the collar counts at the glass's edge)
	var g := on_glass(at)
	if g.length() < 1.5:
		if projecting() and not on_plate(at, PLATE_GAP):
			return true # (the glass is a projector's lens just now: a press does nothing)
		if on_plate(at, PLATE_GAP):
			return true # (the gap between the plate and the glass: neither)
		g = ConsoleScreen.dome(g.limit_length(1.0)) # (the glass is a shallow dome: its picture swells in the middle)
		var on_screen := (g * 0.5 + Vector2(0.5, 0.5)) * Vector2(ConsoleScreen.SIZE)
		if dock_on and _dock_k > 0.5 and not screen.hailing and not screen.on_module(on_screen):
			if _dock_since >= DOCK_GRACE and _can_dock(): # (a tap meant for the radar as it turned docks nothing)
				_dock_press = 1.0
				main.dock_near()
			return true
		if screen.press(index, (g * 0.5 + Vector2(0.5, 0.5)) * Vector2(ConsoleScreen.SIZE)):
			_screen_touches[index] = true
		elif main.state == Main.S.FLY:
			screen.tap() # (nothing else on the glass: the next screen; before 2026-12-23 such a tap did nothing)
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
	var solos := model.solo_pieces() # (held sideways: the ledger under the desk, the plate over it)
	for so: Array in solos:
		if not so[2]:
			draw_texture_rect(so[0], Rect2((so[1] as Rect2).position + s.position, (so[1] as Rect2).size), false)
	for p in model.pieces():
		var r: Rect2 = p[1]
		draw_texture_rect_region(tex, Rect2(r.position + s.position, r.size), p[0])
	for top: Array in model.top_pieces(): # (the plate and the gauges standing above the strip: their own little picture)
		var tr: Rect2 = top[2]
		draw_texture_rect_region(top[0], Rect2(tr.position + s.position, tr.size), top[1])
	var mount := model.plate_mount() # (held sideways: a short bronze arm from the radar's piece to the plate's stems)
	if not mount.is_empty() and _plate_t > 0.0:
		var foot: Vector2 = (mount[0] as Vector2) + s.position
		var x1: float = float(mount[1]) + s.position.x + 2.0
		var th := float(mount[2]) * 0.13
		var y := foot.y - th * 1.1
		_bronze_bar(Rect2(foot.x - th * 1.2, y, x1 - foot.x + th * 1.2, th))
		_bronze_bar(Rect2(foot.x - th * 1.5, y - th * 0.35, th * 1.1, th * 1.7)) # the collar round the stems
		_bronze_bar(Rect2(x1 - th * 0.5, y - th * 0.45, th * 0.6, th * 1.9)) # the flange on the radar's piece
	for so: Array in solos:
		if so[2]:
			draw_texture_rect(so[0], Rect2((so[1] as Rect2).position + s.position, (so[1] as Rect2).size), false)
	# the glass: the screen's picture laid on the glass's own triangles as drawn
	if not _glass.is_empty():
		var pts := PackedVector2Array()
		var gc: Vector2 = _glass["c"] + s.position
		var sink := 1.0 - 0.05 * _dock_press # (pressed, the glass sinks a little)
		for q: Vector2 in _glass["points"]:
			pts.append(gc + (q + s.position - gc) * sink)
		var cols := PackedColorArray()
		cols.resize(pts.size())
		var shown := 1.0 - _proj_off # (projecting: the picture goes, the dark glass is a lens)
		cols.fill(Color(shown, shown, shown))
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _glass["index"], pts, cols, _glass["uvs"],
			PackedInt32Array(), PackedFloat32Array(), screen.get_texture().get_rid())
		if _proj > 0.0:
			_draw_lens(pts)
		if _dock_k > 0.0 and shown > 0.0:
			_draw_collar(gc, sink)


# ---------------------------------------------------------------- the projector (a785's hologram event boxes)
# The user, 2026-12-23: "The radar screen should go away while its projecting too". project(amount, colour): the
# glass's picture flicks off (PROJ_FLICK s) and the dark glass glows in the speaker's colour, brightest at the middle,
# with a slow shimmer; a press on the glass does nothing meanwhile; back as it was at amount 0. glass_centre() and
# glass_radius() are the glass as drawn on the screen (canvas units).
const PROJ_FLICK := 0.1
const BRONZE := Color(0.62, 0.45, 0.24)
const BRONZE_HI := Color(0.93, 0.76, 0.48)
const BRONZE_LO := Color(0.2, 0.13, 0.07)
var _proj := 0.0
var _proj_col := Color(0.5, 0.8, 1.0)
var _proj_off := 0.0 # 0 the picture shown .. 1 gone


func project(amount: float, colour: Color) -> void:
	_proj = clampf(amount, 0.0, 1.0)
	_proj_col = colour
	queue_redraw()


func projecting() -> bool:
	return _proj > 0.0 or _proj_off > 0.0


func glass_centre() -> Vector2:
	_fit()
	return (_glass.get("c", Vector2.ZERO) as Vector2) + strip().position


## The glass's radius as drawn (its widest, across; seen at a slant it is an ellipse a little shorter up and down).
func glass_radius() -> float:
	_fit()
	var r := 0.0
	var c: Vector2 = _glass.get("c", Vector2.ZERO)
	for q: Vector2 in _glass.get("points", PackedVector2Array()):
		r = maxf(r, q.distance_to(c))
	return r


## What is projecting now, read off the box itself each frame, not trusted from paired project() calls: the glass
## once went black and stayed black (no sweep, no marks, no land key) after a run of boxes (robbed, towed, a hail
## answered), so the picture is off only while an encounter box is really on screen with its beam out.
func _box_projection() -> float:
	var box: Node = main.talk if main != null and "talk" in main else null
	if box == null or not is_instance_valid(box) or not box.is_inside_tree() or not (box as CanvasItem).is_visible_in_tree():
		return 0.0
	var k = box.get("_projected")
	return clampf(float(k), 0.0, 1.0) if k != null else 0.0


func _step_proj(delta: float) -> void:
	var live := _box_projection()
	if absf(live - _proj) > 0.001 or (live == 0.0 and _proj != 0.0): # (any light left, however faint, is put out: it kept the glass black)
		_proj = live
		var c = main.talk.get("_holo") if live > 0.0 else null
		if c is Color:
			_proj_col = c
		queue_redraw()
	var want := 1.0 if _proj > 0.0 else 0.0
	if _proj_off != want:
		_proj_off = move_toward(_proj_off, want, delta / PROJ_FLICK)
		queue_redraw()
	elif _proj > 0.0:
		queue_redraw() # (the shimmer)


# The lens glow: the glass's own triangles again, coloured by how near the middle each point is.
func _draw_lens(pts: PackedVector2Array) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var cols := PackedColorArray()
	var uvs: PackedVector2Array = _glass["uvs"]
	for i in pts.size():
		var d := (uvs[i] - Vector2(0.5, 0.5)).length() * 2.0
		var sh := 0.85 + 0.15 * sin(t * 2.3 + d * 5.0 + uvs[i].x * 3.0)
		var k := _proj * (1.0 - d * d * 0.85) * sh
		cols.append(Color(_proj_col.r, _proj_col.g, _proj_col.b, clampf(k, 0.0, 1.0)))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _glass["index"], pts, cols, PackedVector2Array(),
		PackedInt32Array(), PackedFloat32Array())


## The land ring: a glow along the inside of the glass's own rim as drawn (the model's rim vertices, so it follows
## the round glass in perspective at any size), its outer edge on the rim, so it never reaches the bezel or past it.
## The pulse runs inward from the rim and fades. (Before 2026-12-24 it was an ellipse from the dome's top, 1.09-1.35x
## the glass: off centre and over the bezel's lip and the shield tube, the user's "misshapen glowing ring".)
func _draw_collar(gc: Vector2, sink: float) -> void:
	var rim: PackedVector2Array = _glass.get("rim", PackedVector2Array())
	if rim.size() < 8:
		return
	var rc: Vector2 = _glass["rim_c"]
	var e := smoothstep(0.0, 1.0, _dock_k)
	var breath := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.004)
	var size := 0.0
	for q in rim:
		size = maxf(size, q.distance_to(rc))
	var w := maxf(2.0, size * 0.06)
	# each ring: [how far in from the rim (px, to the line's middle), colour, width]
	var rings := [[w * 1.6 * 0.5, Color(ConsoleScreen.STATION, 0.22 * e * breath), w * 1.6],
		[w * 0.5, Color(ConsoleScreen.STATION, 0.8 * e * breath), w]]
	if _dock_pulse >= 0.0:
		var p := _dock_pulse / 1.2
		var pw := w * (1.0 - 0.5 * p)
		rings.append([pw * 0.5 + size * 0.3 * p, Color(ConsoleScreen.STATION, 0.6 * (1.0 - p)), pw])
	for ring in rings:
		var pts := PackedVector2Array()
		for q in rim:
			var at: Vector2 = gc + (q + strip().position - gc) * sink # (pressed, the glass sinks a little)
			var cc: Vector2 = gc + (rc + strip().position - gc) * sink
			pts.append(at + (cc - at).normalized() * float(ring[0]))
		pts.append(pts[0])
		draw_polyline(pts, ring[1], ring[2], true)


## The overlay key's symbol, carved in the model (agreed with the overlay's owner, 2026-12-23): its routes
## (ViewGlow) and border (ViewBorderGlow) lit amber by the overlay's mode, the unlit one a dim teal (the key works).
const OVERLAY_ON := Color(1.0, 0.62, 0.2)
func _overlay_glow() -> Dictionary:
	var m := FlightOverlay.mode
	var off := ConsoleModel.KEY_GLOW * 0.55
	return {"ViewGlow": OVERLAY_ON if (m == FlightOverlay.ROUTES or m == FlightOverlay.BOTH) else off,
		"ViewBorderGlow": OVERLAY_ON if (m == FlightOverlay.TERRITORY or m == FlightOverlay.BOTH) else off}


# A bronze rod seen from the side, lit from above like the desk's: a highlight along its top, dark beneath.
func _bronze_bar(r: Rect2) -> void:
	var ys := [0.0, 0.22, 0.5, 0.85, 1.0]
	var cs := [BRONZE.darkened(0.1), BRONZE_HI, BRONZE, BRONZE.darkened(0.45), BRONZE_LO]
	for i in 4:
		var y0: float = r.position.y + r.size.y * float(ys[i])
		var y1: float = r.position.y + r.size.y * float(ys[i + 1])
		draw_polygon(PackedVector2Array([Vector2(r.position.x, y0), Vector2(r.end.x, y0), Vector2(r.end.x, y1),
			Vector2(r.position.x, y1)]), PackedColorArray([cs[i], cs[i], cs[i + 1], cs[i + 1]]))
	draw_rect(r, Color(BRONZE_LO, 0.7), false, 1.0)
