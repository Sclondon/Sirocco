class_name FoldDrive
extends Node3D
## The skein drive: a second way to travel, much faster, switched on and off with its button (or F). The user asked
## for a "folding space" drive (2026-12-20), then: "it should just be a different travel mode no rules".
##   - It works anywhere, any time the ship is flying: inside systems, near planets, with pirates about.
##   - The button is always live: a tap starts a short charge-up (charge_time) and the ship then runs at speed_mult
##     times its top speed; a tap while charging or folding drops out at once.
##   - Steering works while folding. With a course set roughly ahead, the ship steers itself to it until you steer.
##   - It drops out by itself on reaching the course planet (so it never overshoots), just short of any planet or star
##     straight ahead (so it never folds into one), and at the edge of the map.
##   - Days pass by distance, as if the ship had cruised the same way at full speed (travel time, so the 150-day
##     economy is unchanged).
##   - Encounters don't start mid-fold; one that falls due waits and can meet the ship when it drops out.
## (Names, numbers and the drop-out and encounter handling are Claude's picks.)
## The wake (the user, 2026-12-20: "The jump drive shouldnt be a tunnel but a wake like the boats in gulp", then "The
## wake should be left in like the galaxy soup medium"): no tunnel or decal; the galaxy's own stars, the cloud just
## under the plane, part behind the ship like water behind a boat (a churned lane behind the engines, a V of rings
## spreading out, settling back over a few seconds). Galaxy.stir() keeps the trail, scripts/fx/wake.gdshader (the
## stars' shader) moves and lights the stars. Ordinary flight leaves a faint version (Claude's pick). A light camera
## kick and a small view stretch while folding. The old tunnel, ribbon and streak textures (assets/fx/wake_tunnel.png,
## wake_ribbon.png, streak.png) are retired, unused.

enum F { IDLE, CHARGE, FOLD }


var main: Main
var mode := F.IDLE
var _calmed := false # the wake was settled on arriving over a planet
var _after_leave := false # pressed over a planet: the ship is climbing out of orbit, the fold starts once clear
var speed_mult := 8.0 # top speed while folding, times the ship's own
var charge_time := 0.5 # seconds from switching on to the jump (a brief charge-up)
var wake_strength := 1.0 # how hard the ship stirs the galaxy (0 none); passed to Galaxy.wake_strength
var button: Button
var _t := 0.0
var _amt := 0.0 # how much of the wake is showing, 0..1
var _aim := false
var _charge: MeshInstance3D
## The body (Main's numbering: planets, then stars) the fold started beside, ignored until the ship is this far
## over its surface (-1: none).
var _left := -1
const LEAVE_CLEAR := 300.0


func _ready() -> void:
	if not InputMap.has_action("fold"):
		InputMap.add_action("fold")
		var e := InputEventKey.new()
		e.physical_keycode = KEY_F
		InputMap.action_add_event("fold", e)
	_charge = Fx.sprite("glow", Color(0.7, 0.55, 1.0), 1.0)
	main.add_child.call_deferred(_charge)
	_charge.hide()
	visible = false
	_build_button()


func _build_button() -> void:
	button = Icon.button("fold", Vector2(150, 150))
	Hud.place(button, Vector2(1, 1), Vector2(-330, -440), Vector2(150, 150))
	button.pressed.connect(toggle)
	main.hud.flight.add_child(button)


## Can the drive be switched on now? Any time the ship is flying (the user: "no rules").
func available() -> bool:
	return main != null and main.run != null and main.state == Main.S.FLY and not main.run.dry() # (no fold on an empty tank)


## True while the ship climbs out of orbit to fold (Main hurries the climb).
func waiting() -> bool:
	return _after_leave


func busy() -> bool:
	return mode != F.IDLE


func toggle() -> void:
	if mode == F.IDLE:
		if _after_leave: # pressed again while still climbing out: never mind
			_after_leave = false
		elif available() and main.ship.sphere:
			# over a planet: climb out of orbit first (the fold flies the plane), then fold, as one action
			_after_leave = true
			main.leave_orbit()
		elif available():
			_engage()
	else:
		_drop()


func _engage() -> void:
	mode = F.CHARGE
	_t = 0.0
	_aim = false
	# the body the ship folds away from (just left its orbit, or flying by it): the drop-out checks ignore it, and
	# gates, until the ship is clear of it, or the fold would end at once, the nose still toward it (the Chrome check
	# of 43ff170: "the lever seems to do nothing")
	_left = -1
	var best := LEAVE_CLEAR
	for b in main.planets.size() + main.stars.size():
		var over := main.ship.position.distance_to(main.body_pos(b)) - main.body_radius(b)
		if over < best:
			best = over
			_left = b
	if main.has_course():
		var to := main.course_point() - main.ship.position
		_aim = main.ship.forward().angle_to(to) < deg_to_rad(100.0)


func _jump() -> void:
	mode = F.FOLD
	_nose_out()
	_t = 0.0
	var s := main.ship
	Fx.burst(main, s.position + s.forward() * 8.0 * main.ship_size(), "flash", Color(0.8, 0.7, 1.0) * 0.5, 12.0, 0.25, 0.2, 1.0)
	Fx.burst(main, s.position + s.forward() * 6.0, "ring", Color(0.5, 0.8, 1.0) * 0.45, 14.0, 0.5, 0.3, 1.6)
	main.shake = 0.1


# Jumping beside a body with the nose toward it (as after the swoop out of orbit, still over the planet's face), the
# fold would plough into it and skim round its surface: turn the nose to run past it and out, keeping the side it
# was turning to.
func _nose_out() -> void:
	var s := main.ship
	if _left < 0 or s.sphere:
		return
	var out := s.position - main.body_pos(_left)
	out.y = 0.0
	if out.length() < 0.01:
		return
	out = out.normalized()
	var f := s.forward()
	f.y = 0.0
	if f.dot(out) > 0.2:
		return # already heading away
	var along := f - out * f.dot(out)
	if along.length() < 0.05:
		along = out.cross(Vector3.UP)
	var d := (along.normalized() + out * 0.6).normalized()
	s.heading = atan2(-d.x, -d.z)
	s.rotation.y = s.heading


func _drop() -> void:
	if mode == F.FOLD:
		var s := main.ship
		Fx.burst(main, s.position + s.forward() * 6.0, "flash", Color(0.7, 0.85, 1.0) * 0.6, 14.0, 0.35, 0.2, 1.2)
		main.shake = 0.08
	mode = F.IDLE
	_charge.hide()
	main.ship.boost = 1.0
	main.ship.glow_extra = 0.0
	# come out at a little over top speed, so a card or the chart opening at the drop-out can't hold fold speed
	main.ship.speed = minf(main.ship.speed, main.ship.max_speed * 1.5)


## Off at once, wake and all (a new run, a dock, the end).
func stop() -> void:
	mode = F.IDLE
	_after_leave = false
	_left = -1
	if main != null and main.galaxy != null:
		main.galaxy.calm()
	_amt = 0.0
	visible = false
	_charge.hide()
	if main != null and main.ship != null:
		main.ship.boost = 1.0
		main.ship.glow_extra = 0.0


## Days pass this many times faster than the clock: by distance, as if cruising at full speed (see above).
func day_rate() -> float:
	if mode != F.FOLD or main.run == null:
		return 1.0
	return maxf(1.0, main.ship.speed / maxf(main.run.max_speed(), 1.0))


## Extra camera view angle: a squeeze as it charges, a stretch while folding.
func fov_add() -> float:
	var c := -2.0 * clampf(_t / maxf(charge_time, 0.01), 0.0, 1.0) if mode == F.CHARGE else 0.0
	return c + 7.0 * _amt * (1.0 if mode == F.FOLD else 0.5)


## Called by Main._fly before the ship moves: steering, speed and when to drop out.
func step(delta: float) -> void:
	var s := main.ship
	if mode == F.IDLE:
		s.boost = 1.0
		if _after_leave and not s.sphere:
			_after_leave = false
			if available():
				_engage()
		return
	if main.state != Main.S.FLY:
		_drop()
		return
	_t += delta
	# the player's own steering always wins; with none, a course roughly ahead steers the ship
	if absf(s.steer) > 0.1:
		_aim = false
	if _aim and main.has_course():
		var to := main.course_point() - s.position
		var diff := wrapf(atan2(-to.x, -to.z) - s.heading, -PI, PI)
		s.steer = clampf(-diff * 2.5, -1.0, 1.0)
	if mode == F.CHARGE:
		var k := clampf(_t / maxf(charge_time, 0.01), 0.0, 1.0)
		s.glow_extra = k * 1.5
		if _t >= charge_time:
			_jump()
		return
	s.boost = speed_mult
	s.throttle = 1.0
	s.glow_extra = 0.0
	# how far the ship runs before it can slow: a little lead so it stops short, not inside
	var lead := 40.0 + s.speed * 0.35
	if _left >= 0 and s.position.distance_to(main.body_pos(_left)) - main.body_radius(_left) > LEAVE_CLEAR + 100.0:
		_left = -1 # clear of the body it started beside
	# arrived at the course planet or place (not a gate mouth on the way: gates drop it out below)
	if main.has_course() and main.course_via.is_empty() and (_left < 0 or main.course != _left):
		var pc := main.course_point()
		var pr := Data.planet_radius(main.course) if main.course >= 0 else 60.0
		if pc != Vector3.INF and s.position.distance_to(pc) < pr + 60.0 + lead:
			_drop()
			return
	# a planet or star straight ahead: drop out just short of it
	for i in Data.PLANETS.size():
		if i != _left and Data.planet_on_layer(i) and _ahead(s, Data.planet_pos(i), Data.planet_radius(i), lead):
			_drop()
			return
	for i in Data.SYSTEMS.size():
		if i + main.planets.size() != _left and Data.on_layer(i) and _ahead(s, Data.system_pos(i), Data.star_radius(i) * maxf(main.star_big, 1.0), lead):
			_drop()
			return
	if _left < 0 and main.gates != null and main.gates.blocks(s, lead): # a Wheel gate, as any other body
		_drop()
		return
	if s.position.length() > Data.WORLD_EDGE - 40.0:
		_drop()


## True when a body of radius r at c lies across the ship's path within lead of its surface.
func _ahead(s: Ship, c: Vector3, r: float, lead: float) -> bool:
	var to := c - s.position
	var along := to.dot(s.forward())
	if along <= 0.0:
		return false
	var side := (to - s.forward() * along).length()
	return side < r + 12.0 and along - r < lead


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fold") and main.state == Main.S.FLY:
		toggle()


func _process(delta: float) -> void:
	if main == null or main.ship == null:
		return
	var s := main.ship
	var want := 1.0 if mode == F.FOLD else 0.0
	_amt = move_toward(_amt, want, delta * (1.2 if want > _amt else 0.6))
	# the wake: the ship stirs the galaxy below as it goes (only while flying)
	if main.galaxy != null:
		main.galaxy.wake_strength = wake_strength
		if main.switching_layer():
			# the galaxy dives past by a layer (400) under the ship: the wake left in the old layer's soup would hang
			# above the new one, so settle it once when the switch starts (the fold can't run during one)
			if not _calmed:
				main.galaxy.calm()
				_calmed = true
		elif s.sphere:
			# over a planet the camera rolls to the planet's radius, and the flat wake ribbon left behind on the plane
			# then stands across the view as a wall: settle the wake once on arrival, and stir none while there
			if not _calmed:
				main.galaxy.calm()
				_calmed = true
		elif main.state == Main.S.FLY:
			_calmed = false
			main.galaxy.stir(s.position, s.speed, delta, s.forward())
	# the charge: a glow gathering at the nose
	if mode == F.CHARGE:
		var c := clampf(_t / maxf(charge_time, 0.01), 0.0, 1.0)
		_charge.show()
		_charge.global_position = s.position + s.forward() * (4.0 + 3.0 * c) * main.ship_size() + Vector3.UP * 0.5
		var flick := 0.85 + 0.15 * sin(_t * 40.0)
		_charge.scale = Vector3.ONE * (2.0 + 14.0 * c * c) * main.ship_size() * flick
		(_charge.material_override as StandardMaterial3D).albedo_color = Color(0.6, 0.5, 1.0) * (0.5 + 2.0 * c)
	else:
		_charge.hide()
	# the button: lit when it can be used, glowing while charging or folding
	if button != null and button.is_visible_in_tree():
		var on := mode != F.IDLE
		var ic: Icon = button.get_meta("icon")
		var tint := Icon.AMBER
		if on:
			tint = Color(0.7, 0.6, 1.0).lerp(Color(0.5, 0.95, 1.0), 0.5 + 0.5 * sin(_t * 8.0))
		if ic.tint != tint:
			ic.set_kind("fold", tint)
