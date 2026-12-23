class_name Dash
extends Node
## The dash / dodge (the user, 2026-12-23: "Lets add a dash / dodge as well, by swiping"). A quick swipe on the open
## view above the console, with either thumb (the stick and the console's other controls keep their own touches, so
## both work at once): left or right a sideways dodge with a barrel roll, up a dash ahead, down a hard brake that
## slips back; directions as the ship is seen on screen, diagonals blend. Taps and slow drags do nothing. On keys a
## double tap of a steering key or Shift with one; a mouse swipe works too.
## Instant and short (`TIME`, longer for big hulls), about 2-3 ship widths, then straight back into flight with speed
## and heading kept: it is a displacement laid over the ship's own move, never a takeover. The path is walked by
## Main._sweep, so it never goes into or through a planet, station or tube wall. Cooldown `COOLDOWN` a charge, two
## charges on small hulls, shown by the engines' glow dimming and coming back (no number). Not in orbit, landing, by
## a tube or docked; in a fold only a sideways slip of a ship's width, no roll (a190ff's limit for the wake: ~3 widths). Costs no spice.
## For shots, grabs and the card tow (acd1e's): `dodging` (a brief window mid-roll when shots miss) and `dir` (the
## way it moves, world, flat). Main's hook: `step()` after Ship.step, `lean()` rolls the chase camera a little.
## Numbers Claude's picks.

const TIME := 0.35 # seconds a dash takes (small hulls; big ones up to 1.3x)
const COOLDOWN := 1.5 # seconds to win a charge back
const SWIPE := 0.08 # a swipe must cover this share of the screen's short side...
const SWIPE_TIME := 0.16 # ...within this many seconds of the touch (a flick: slower drags never dash)
const DOUBLE_TAP := 0.28 # two presses of a steering key this close dash that way
const DODGE_FROM := 0.1 # the window of the roll when shots miss, as shares of the dash
const DODGE_TO := 0.65
const HINT_SAVE := "user://settings.cfg"

var main: Main
var dodging := false
var dir := Vector3.ZERO
var count := 0 # dashes made this run (for tools)

var _t := -1.0 # seconds into the dash, -1 when none
var _len := TIME
var _move := Vector3.ZERO # the whole displacement of this dash
var _done := 0.0 # how much of it is laid on so far (0..1)
var _roll := 0.0 # -1 left, 1 right, 0 none
var _charges := 2
var _refill := 0.0 # seconds into winning the next charge back
var _swipes := {} # touch index -> [start, time, fired]
var _key_at := {} # action -> time of its last press
var _hint: Control
var _hinted := false


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(HINT_SAVE) == OK:
		_hinted = bool(cfg.get_value("dash", "hinted", false))
	_charges = charges_max()


func charges_max() -> int:
	return 2 if main != null and main.ship_size() <= 3.0 else 1


## Whether a dash may start now.
func can() -> bool:
	if main == null or main.state != Main.S.FLY or main.ship == null:
		return false
	if main._land >= 0 or main._leaving >= 0 or main.ship.sphere:
		return false
	if main.fold != null and main.fold.waiting():
		return false # (climbing out of orbit to fold; in the fold itself only a slip, see go)
	if main.gates != null and main.gates.near_tube(main.ship.position):
		return false
	return _t < 0.0 and _charges > 0


## Dash the way `screen` points (x right, y up, as the ship is seen on screen; any length).
func go(screen: Vector2) -> bool:
	if not can() or screen.length() < 0.01:
		return false
	var v := screen.normalized()
	var s := main.ship
	var half := main.ship_half()
	var big := clampf((main.ship_size() - 2.5) / 3.5, 0.0, 1.0) # 0 the Drifter, 1 the Barge
	var width := maxf(half.x * 2.0, 6.0)
	var side := width * lerpf(2.6, 1.8, big) * v.x
	var along := 0.0
	var folding := main.fold != null and main.fold.busy()
	if folding:
		# in the fold only a gentle slip sideways, a ship's width, no roll: a190ff (the wake): at most ~3 widths over
		# 0.35 s or its sections skew against the path
		if absf(v.x) < 0.35:
			return false
		side = width * signf(v.x)
	elif v.y > 0.0:
		along = width * lerpf(3.0, 2.0, big) * v.y
	else:
		along = width * lerpf(1.4, 1.0, big) * v.y
		s.speed *= 1.0 + 0.6 * v.y # (brake hard: down to 40% of the speed straight down)
	_move = s.right() * side + s.forward() * along
	_move.y = 0.0
	dir = _move.normalized()
	_len = TIME if folding else TIME * lerpf(1.0, 1.3, big)
	_t = 0.0
	_done = 0.0
	_roll = signf(v.x) if absf(v.x) > 0.35 and not folding else 0.0
	_charges -= 1
	count += 1
	_looks(s.position, width)
	if not _hinted:
		_hinted = true
		var cfg := ConfigFile.new()
		cfg.load(HINT_SAVE)
		cfg.set_value("dash", "hinted", true)
		cfg.save(HINT_SAVE)
	return true


## Lays this frame's share of the dash on the ship (after Ship.step, before Main._sweep), rolls the model, dims the
## engines while a charge comes back.
func step(delta: float) -> void:
	var s := main.ship
	if _t >= 0.0:
		_t += delta
		var u := clampf(_t / _len, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 3.0) # (fast off the mark, easing back into flight)
		s.position += _move * (e - _done)
		_done = e
		dodging = u >= DODGE_FROM and u <= DODGE_TO
		if s.model != null and _roll != 0.0:
			s.model.rotation.z += -_roll * TAU * smoothstep(0.0, 1.0, u)
		if u >= 1.0:
			_t = -1.0
			dodging = false
			if s.model != null:
				s.model.rotation.z = wrapf(s.model.rotation.z, -PI, PI)
	if _charges < charges_max():
		_refill += delta
		if _refill >= COOLDOWN:
			_refill = 0.0
			_charges += 1
			if s.glow != null:
				Fx.burst(main, s.position - s.forward() * main.ship_half().z, "glow", _engine_col() * 0.6,
					maxf(main.ship_half().x, 3.0) * 1.6, 0.3, 0.3, 1.0)
	else:
		_refill = 0.0
	# the engines show the charge: dimmed with none left, coming back as it refills
	if s.glow != null and _charges == 0:
		s.glow.power *= lerpf(0.3, 0.9, _refill / COOLDOWN)


# The hint is checked every frame, whatever the state: step() runs only in flight, so a hint shown when flight
# stopped (robbed, a box, docking) was never hidden and stayed frozen over the port's planet.
func _process(_delta: float) -> void:
	if main != null and main.hud != null:
		_step_hint()


## How far the chase camera leans (radians, about its view axis) during a dash.
func lean() -> float:
	if _t < 0.0:
		return 0.0
	var u := clampf(_t / _len, 0.0, 1.0)
	var side := _move.dot(main.ship.right()) / maxf(_move.length(), 0.01)
	return -side * 0.06 * sin(u * PI)


## Cuts a dash short (docking, orbit, a new run).
func stop() -> void:
	_t = -1.0
	dodging = false
	_charges = charges_max()
	_refill = 0.0
	_swipes.clear()


func _engine_col() -> Color:
	var row: Dictionary = Models.hull_engine(main.run.kind) if main.run != null else {}
	var c = row.get("color", row.get("col", Color(0.5, 0.8, 1.0)))
	return c if c is Color else Color(0.5, 0.8, 1.0)


# Side thrusters flash on the side away from the move, and a faint streak lies along the path (Fx's flash sprite and
# streak plume: no new shader).
func _looks(from: Vector3, width: float) -> void:
	var c := _engine_col()
	var half := main.ship_half()
	var back := -dir
	Fx.burst(main, from + back * maxf(half.x, 2.0), "flash", c * 0.9, width * 0.9, 0.22, 0.3, 1.0)
	Fx.burst(main, from + back * maxf(half.x, 2.0) * 1.4, "glow", c * 0.5, width * 1.4, 0.35, 0.5, 1.2)
	var len := _move.length()
	if len < 1.0:
		return
	var p := Fx.plume("streak", c * 0.35, width * 0.5, len)
	var m := (p.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	p.material_override = m
	main.add_child(p)
	p.global_position = from
	if absf(dir.dot(Vector3.UP)) < 0.99:
		p.look_at(from + dir, Vector3.UP) # (the plume runs along -Z here: from the start along the dash)
	var tw := p.create_tween()
	tw.tween_property(m, "albedo_color", Color(0, 0, 0), 0.45).set_ease(Tween.EASE_IN)
	tw.tween_callback(p.queue_free)


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if main == null or main.state != Main.S.FLY:
		_swipes.clear()
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _on_view(t.position):
				_swipes[t.index] = [t.position, Time.get_ticks_msec(), false]
		else:
			_swipes.erase(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_drag(d.index, d.position)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed and _on_view(b.position):
				_swipes[-100] = [b.position, Time.get_ticks_msec(), false]
			elif not b.pressed:
				_swipes.erase(-100)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_drag(-100, (event as InputEventMouseMotion).position)
	elif event is InputEventKey and event.pressed and not event.echo:
		for a in [["turn_left", Vector2.LEFT], ["turn_right", Vector2.RIGHT], ["throttle_up", Vector2.UP], ["throttle_down", Vector2.DOWN]]:
			if not event.is_action(a[0]):
				continue
			var now := Time.get_ticks_msec()
			if (event as InputEventKey).shift_pressed or now - int(_key_at.get(a[0], -100000)) <= int(DOUBLE_TAP * 1000.0):
				_key_at.erase(a[0])
				go(_with_held(a[1]))
			else:
				_key_at[a[0]] = now


# Shift with two keys held (or a double tap while another is held) blends them: a diagonal.
func _with_held(v: Vector2) -> Vector2:
	var w := v
	if v.x == 0.0:
		w.x = Input.get_axis("turn_left", "turn_right")
	if v.y == 0.0:
		w.y = Input.get_axis("throttle_down", "throttle_up")
	return w


func _drag(index: int, at: Vector2) -> void:
	if not _swipes.has(index):
		return
	var sw: Array = _swipes[index]
	if sw[2]:
		return
	var age := (Time.get_ticks_msec() - int(sw[1])) / 1000.0
	if age > SWIPE_TIME:
		_swipes.erase(index) # (a slow drag: never a dash)
		return
	var vp := main.get_viewport().get_visible_rect().size
	var d: Vector2 = at - (sw[0] as Vector2)
	if d.length() >= SWIPE * minf(vp.x, vp.y):
		sw[2] = true
		go(Vector2(d.x, -d.y))


# The open view: above the console and its pop-ups, to the top of the screen (no top strip since 2026-12-23).
func _on_view(at: Vector2) -> bool:
	var hud := main.hud
	if hud == null:
		return false
	var bottom: float = hud.console.top() if hud.console != null and hud.console.is_visible_in_tree() else main.get_viewport().get_visible_rect().size.y
	if hud.console != null and hud.console.has_method("plate_rect") and (hud.console.plate_rect() as Rect2).grow(12.0).has_point(at):
		return false # (the Leave plate standing up out of the desk, af509's: its own key)
	return at.y < bottom - 8.0 and at.y > 0.0


# ---------------------------------------------------------------- the hint

# The first time a fight starts, a small swipe mark over the view (two arrows from a finger's stroke), gone after the
# first dash. Kept in settings, so once a player has dashed it never shows again.
func _step_hint() -> void:
	var want := not _hinted and main.pirates.size() > 0 and main.state == Main.S.FLY
	if want and _hint == null:
		_hint = _Hint.new()
		_hint.dash = self
		main.hud.add_child(_hint)
	if _hint != null:
		_hint.visible = want
		if want:
			_hint.queue_redraw()
		elif _hinted:
			_hint.queue_free()
			_hint = null


class _Hint extends Control:
	var dash: Dash

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var m := dash.main
		if m.cam.is_position_behind(m.ship.position):
			return
		var at := m.cam.unproject_position(m.ship.position) - Vector2(0.0, 170.0)
		var t := Time.get_ticks_msec() / 1000.0
		var k := 0.5 + 0.5 * sin(t * 4.0)
		var c := Color(1.0, 0.82, 0.45, 0.45 + 0.4 * k)
		var w := 4.0
		var sweep := 46.0 + 10.0 * k
		draw_line(at + Vector2(-sweep, 0), at + Vector2(sweep, 0), c, w, true)
		for sx in [-1.0, 1.0]:
			var tip := at + Vector2(sx * (sweep + 14.0), 0)
			draw_line(tip, tip + Vector2(-sx * 16.0, -12.0), c, w, true)
			draw_line(tip, tip + Vector2(-sx * 16.0, 12.0), c, w, true)
		# the finger: a soft dot riding the stroke
		draw_circle(at + Vector2(sin(t * 4.0) * sweep * 0.8, 0), 12.0, Color(c, c.a * 0.7), true, -1.0, true)
