class_name FuelBubble
extends Control
## The fuel gauge and the refuelling control (the user, 2026-12-23: "The fuel gauge should be a little bubble filled
## with your spice melange fluid, and you should have to consume spice cards to fill it up"). A glass bubble held in
## the desk's bronze claw over the fold lever (the model's "Bubble" marker), drawn in 2D over the desk picture by one
## quad with shaders/fuel_bubble.gdshader, so the desk itself never redraws for it.
## - Its level is the tank (run.fuel / fuel_max); its fluid is marbled from the spices in it (run.fuel_mix: good id ->
##   share; Ochre 1, Amaranth 7, Cerule 8, Solferine 13). The surface leans and bobs as the ship turns, dodges and
##   brakes, and swirls in a fold. Under a fifth a red pulse; empty, dry glass with a stain.
## - A tap opens the pick: the spice cards in the towed line light (CardTow.lit), the rest dim; a tap on a lit card
##   burns it (it flies in, dissolves, and the fluid takes its colour); a tap anywhere else closes the pick. Holding
##   the bubble HOLD s burns the cheapest. With no spice in hand it shakes. Nothing burns from a single tap.

const SHADER := preload("res://shaders/fuel_bubble.gdshader")
const NOISE := preload("res://assets/models/goods/marble_noise.png")
const SPICE_IDS := [1, 7, 8, 13] # Ochre, Amaranth, Cerule, Solferine (the shader's mix order)
const HOLD := 0.6
const TOUCH_PX := 25.0 # screen pixels of touch radius at least (50 across)
const CARD_REACH := 0.75 # a tap within this many card heights (as drawn) of a lit card takes it
const LOW := 0.2

var console: Console
var mat: ShaderMaterial
var centre := Vector2.ZERO # in Console's canvas
var radius := 10.0
var picking := false
var _level := 1.0
var _tilt := 0.0
var _tilt_v := 0.0
var _bob := 0.0
var _bob_v := 0.0
var _last_heading := INF
var _last_speed := 0.0
var _swirl := 0.0
var _press := -1 # touch index holding the bubble
var _press_t := 0.0
var _held_done := false
var _shake := 0.0
var _glow := 0.0
var _new_col := Color.BLACK
var _new_k := 0.0
var _mix := Vector4(1, 0, 0, 0)
## The share of the tank a card held over the bubble would add (HandView sets it while a card is dragged).
var preview := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"noise", NOISE)
	for k in 4:
		var c: Color = Data.GOODS[SPICE_IDS[k]].get("color", Color.WHITE)
		mat.set_shader_parameter([&"col_ochre", &"col_amaranth", &"col_cerule", &"col_solferine"][k], c)
	material = mat


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)


## Each frame from Console: places the bubble over the claw and moves the fluid.
func step(delta: float, at: Vector2, r: float, main: Main) -> void:
	centre = at
	radius = r
	position = at - Vector2(r, r)
	size = Vector2(r, r) * 2.0
	if main == null or main.run == null:
		return
	var run: RunState = main.run
	var want := clampf(run.fuel / maxf(run.fuel_max(), 0.01), 0.0, 1.0)
	_level = move_toward(_level, want, delta * (0.15 + 3.0 * absf(want - _level)))
	# the slosh: a spring on the surface's lean, pushed by the ship's turning (and a dodge); a bob by its braking
	var ship := main.ship
	var turn := 0.0
	var brake := 0.0
	if ship != null and delta > 0.0:
		if _last_heading != INF:
			turn = wrapf(ship.heading - _last_heading, -PI, PI) / delta * ship.speed
		brake = (ship.speed - _last_speed) / delta
		_last_heading = ship.heading
		_last_speed = ship.speed
	var push := clampf(turn * 0.02, -0.8, 0.8)
	if main.dash != null and main.dash._t >= 0.0 and main.cam != null:
		push += clampf(main.dash.dir.dot(main.cam.global_basis.x) * 0.6, -0.6, 0.6)
	# the engines' rumble keeps it jostling a little while moving (the user: "The fluid should jostle as you fly about")
	var share := clampf(ship.speed / maxf(run.max_speed(), 1.0), 0.0, 1.5) if ship != null else 0.0
	_tilt_v += randf_range(-1.0, 1.0) * (1.5 + 5.0 * _swirl) * share * sqrt(delta)
	_bob_v += randf_range(-1.0, 1.0) * (0.35 + 1.2 * _swirl) * share * sqrt(delta)
	_tilt_v += ((push - _tilt) * 38.0 - _tilt_v * 3.2) * delta
	_tilt += _tilt_v * delta
	_bob_v += (clampf(-brake * 0.0015, -0.25, 0.25) - _bob * 30.0 - _bob_v * 3.0) * delta
	_bob += _bob_v * delta
	var folding := main.fold != null and main.fold.busy() and main.fold.mode == FoldDrive.F.FOLD
	_swirl = move_toward(_swirl, 1.0 if folding else 0.0, delta * 1.5)
	var m := Vector4(1, 0, 0, 0)
	var fm = run.get("fuel_mix")
	if fm is Dictionary and not (fm as Dictionary).is_empty():
		m = Vector4(float(fm.get(1, 0.0)), float(fm.get(7, 0.0)), float(fm.get(8, 0.0)), float(fm.get(13, 0.0)))
	_mix = _mix.lerp(m, minf(1.0, delta * 2.0))
	# the hold: burn the cheapest
	if _press >= 0 and not _held_done:
		_press_t += delta
		if _press_t >= HOLD:
			_held_done = true
			_burn(_cheapest(run), main)
	_shake = maxf(0.0, _shake - delta)
	_glow = move_toward(_glow, 1.0 if (picking or _press >= 0) else 0.0, delta * 5.0)
	_new_k = maxf(0.0, _new_k - delta * 0.7)
	_flash = maxf(0.0, _flash - delta)
	if picking and _spice_in_hand(run).is_empty():
		_close(main)
	var t := Time.get_ticks_msec() * 0.001
	mat.set_shader_parameter(&"level", _level)
	mat.set_shader_parameter(&"tilt", _tilt)
	mat.set_shader_parameter(&"bob", _bob)
	mat.set_shader_parameter(&"swirl", _swirl)
	mat.set_shader_parameter(&"mix_share", _mix)
	mat.set_shader_parameter(&"glow_k", 1.0 + 0.5 * _glow + 4.0 * _flash)
	mat.set_shader_parameter(&"low", (0.5 + 0.5 * sin(t * 7.0)) * smoothstep(LOW, LOW * 0.6, _level) if _level > 0.003 else 0.0)
	mat.set_shader_parameter(&"shake", _shake / 0.4)
	mat.set_shader_parameter(&"col_new", _new_col)
	mat.set_shader_parameter(&"new_k", _new_k)
	mat.set_shader_parameter(&"preview", preview)
	_light(main, _spice_in_hand(run) if picking else [])


## The touch radius (canvas units).
func reach() -> float:
	var k := maxf(get_viewport().get_final_transform().get_scale().x, 0.01) if is_inside_tree() else 1.0
	return maxf(TOUCH_PX / k, radius * 1.4)


## A touch (Console._input, before anything else). True when the bubble or the pick took it.
## `lever`: the fold lever's grip on the screen; a touch nearer it than the bubble is the lever's.
func touch(index: int, at: Vector2, pressed: bool, main: Main, lever := Vector2.INF) -> bool:
	if main == null or main.run == null or main.state != Main.S.FLY:
		return false
	if not pressed:
		if index != _press:
			return false
		_press = -1
		if not _held_done: # (a short tap: opens or closes the pick)
			if picking:
				_close(main)
			elif _spice_in_hand(main.run).is_empty():
				_shake = 0.4
			else:
				picking = true
		return true
	if at.distance_to(centre) <= reach() and at.distance_to(centre) < at.distance_to(lever):
		_press = index
		_press_t = 0.0
		_held_done = false
		return true
	if picking:
		var k := _card_at(at, main)
		if k >= 0:
			_burn(k, main)
		else:
			_close(main)
		return k >= 0
	return false


func _close(main: Main) -> void:
	picking = false
	_light(main, [])


# Lights these hand cards in the towed line, dimming the rest (CardTow.lit, acd1e's).
func _light(main: Main, which: Array) -> void:
	if main.lanes != null and main.lanes.tow != null and "lit" in main.lanes.tow:
		main.lanes.tow.set("lit", which)


func _spice_in_hand(run: RunState) -> Array:
	return run.burnable() if run.has_method("burnable") else []


# The cheapest spice card in hand (the lowest rank: J before Q, K, A), -1 for none.
func _cheapest(run: RunState) -> int:
	var best := -1
	for k: int in _spice_in_hand(run):
		if best < 0 or Cards.rank(run.hand[k]) < Cards.rank(run.hand[best]):
			best = k
	return best


# The lit card under a tap, from where the towed line was drawn (CardTow.line_of(-1): one point a hand card).
func _card_at(at: Vector2, main: Main) -> int:
	if main.lanes == null or main.lanes.tow == null or main.cam == null:
		return -1
	var tow = main.lanes.tow
	if tow.has_method("card_at"): # (acd1e's: tilt and drawn size allowed for, 48 px at least)
		var k: int = tow.card_at(at, 48.0)
		return k if _spice_in_hand(main.run).has(k) else -1
	var line: Dictionary = tow.line_of(-1)
	if line.is_empty():
		return -1
	var best := -1
	var best_d := INF
	for k: int in _spice_in_hand(main.run):
		if k >= (line.pts as Array).size():
			continue
		var p: Vector3 = line.pts[k]
		if main.cam.is_position_behind(p):
			continue
		var s := main.cam.unproject_position(p)
		var h := main.cam.unproject_position(p + main.cam.global_basis.y * float(line.h)).distance_to(s)
		var d := s.distance_to(at)
		if d < maxf(h * CARD_REACH, 30.0) and d < best_d:
			best = k
			best_d = d
	return best


# Burns hand card k into the tank: it flies from its place in the line into the bubble and dissolves there.
func _burn(k: int, main: Main) -> void:
	var run: RunState = main.run
	if k < 0:
		_shake = 0.4
		return
	var c: int = run.hand[k]
	var line: Dictionary = main.lanes.tow.line_of(-1) if main.lanes != null and main.lanes.tow != null else {}
	if run.burn_card(k) <= 0.0:
		_shake = 0.4 # (the tank is full)
		return
	var col: Color = Data.GOODS[Cards.good(c)].get("color", Color.WHITE)
	var tow = main.lanes.tow if main.lanes != null else null
	if not line.is_empty() and k < (line.pts as Array).size() and main.cam != null:
		var to_screen := get_global_transform_with_canvas() * (size * 0.5)
		if tow.has_method("burn_into"): # (it flies and shrinks to the bubble; the colour washes in when it arrives)
			if not tow.is_connected("card_arrived", _arrived):
				tow.connect("card_arrived", _arrived)
			_waiting[c] = col
			tow.burn_into(c, line.pts[k], to_screen, 0.45)
			return
		tow.fly(c, line.pts[k], main.cam.project_position(to_screen, 6.0), 0.45, float(line.h) * 0.8, false)
	_new_col = col
	_new_k = 1.0
	if picking and _spice_in_hand(run).is_empty():
		_close(main)


var _waiting := {} # card -> its spice colour, flying in


# A burnt card reached the bubble (CardTow.card_arrived): a flash in its suit's colour, its spice washing through.
func _arrived(card: int, _screen: Vector2) -> void:
	_new_col = _waiting.get(card, Color.WHITE)
	_waiting.erase(card)
	_new_k = 1.0
	_flash = 0.35
	_flash_col = GoodsCard.SUITS[Cards.suit(card)].metal if not Cards.is_joker(card) else Color.WHITE
	queue_redraw()


var _flash := 0.0
var _flash_col := Color.WHITE


## A spice card went into the tank from elsewhere (HandView): the flash in its suit's colour, its spice washing through.
func drank(card: int) -> void:
	_waiting[card] = Data.GOODS[Cards.good(card)].get("color", Color.WHITE)
	_arrived(card, Vector2.ZERO)


## Refused (no spice, the tank full): the bubble shakes.
func shake() -> void:
	_shake = 0.4
