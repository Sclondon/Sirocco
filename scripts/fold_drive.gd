class_name FoldDrive
extends Node3D
## The skein drive (the user's "folding space" drive, 2026-12-20; the name and every rule here are Claude's picks):
## a drive for the long legs between systems that the player switches on with its button (or F).
##   - It works only in open space: not inside a system's reach, not near a planet, not with pirates about
##     (pirates paid off and leaving don't count). The button is dim when it can't be used.
##   - Switched on, it charges for charge_time (the engines build, a glow gathers at the nose), then the ship runs
##     at speed_mult times its top speed. With a course set roughly ahead, it steers itself to the course.
##   - It drops out by itself on reaching the edge of a system it is heading into (so near the course target),
##     at the edge of the map, or when the button is pressed again.
##   - Days pass by distance, as if the ship had cruised the same way at full speed: it saves the player's time,
##     not the calendar, so the 150-day economy is unchanged. No other cost.
##   - Nothing can stop it mid-fold: encounters that fall due while folding wait, and at most one meets the ship
##     where it drops out.
## The wake, toned way down after the user's "The worm hole effect is wayyy too much" (2026-12-20): a thin set of
## light streaks rushing by, two faint coloured ribbons spiralling past, and a barely-there ring of colour streaks at
## the screen's edges (the tunnel no longer pinches to the middle); a light camera kick and a small view stretch. After a drop-out the wake stays where it was and fades.
## One animated shader (scripts/fx/wake.gdshader) for all three; colour is in the baked textures (tools/bake_fx.gd).

enum F { IDLE, CHARGE, FOLD }

const TUNNEL_R := 55.0
const AHEAD := 900.0
const BEHIND := 260.0
const STREAKS := 56

var main: Main
var mode := F.IDLE
var speed_mult := 8.0 # top speed while folding, times the ship's own
var charge_time := 1.2 # seconds from switching on to the jump
var wake_strength := 1.0 # brightness of the wake (0 none)
var button: Button
var _t := 0.0
var _amt := 0.0 # how much of the wake is showing, 0..1
var _aim := false
var _tunnel_mat: ShaderMaterial
var _ribbon_mat: ShaderMaterial
var _streak_mat: ShaderMaterial
var _ribbons: Node3D
var _charge: MeshInstance3D


func _ready() -> void:
	if not InputMap.has_action("fold"):
		InputMap.add_action("fold")
		var e := InputEventKey.new()
		e.physical_keycode = KEY_F
		InputMap.action_add_event("fold", e)
	var sh := load("res://scripts/fx/wake.gdshader") as Shader
	_tunnel_mat = _mat(sh, "wake_tunnel")
	_tunnel_mat.set_shader_parameter("tile", Vector2(3.0, 5.0))
	_tunnel_mat.set_shader_parameter("flow", -1.4)
	_tunnel_mat.set_shader_parameter("spin", 0.05)
	_tunnel_mat.set_shader_parameter("twist", 0.5)
	_tunnel_mat.set_shader_parameter("wobble", 0.03)
	_tunnel_mat.set_shader_parameter("breathe", 0.06)
	_ribbon_mat = _mat(sh, "wake_ribbon")
	_ribbon_mat.set_shader_parameter("tile", Vector2(1.0, 6.0))
	_ribbon_mat.set_shader_parameter("flow", -0.9)
	_streak_mat = _mat(sh, "streak")
	_streak_mat.set_shader_parameter("streak_run", AHEAD + BEHIND)
	_add_mesh(_tunnel(), _tunnel_mat, self)
	_ribbons = Node3D.new()
	add_child(_ribbons)
	_add_mesh(_ribbon_mesh(), _ribbon_mat, _ribbons)
	var st := _add_mesh(_streak_mesh(), _streak_mat, self)
	st.position.z = (BEHIND - AHEAD) * 0.5 # the run's middle sits ahead of the ship
	_charge = Fx.sprite("glow", Color(0.7, 0.55, 1.0), 1.0)
	main.add_child.call_deferred(_charge)
	_charge.hide()
	visible = false
	_build_button()


func _mat(sh: Shader, tex_name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tex", Fx.tex(tex_name))
	m.set_shader_parameter("strength", 0.0)
	return m


func _add_mesh(mesh: Mesh, m: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-200, -200, -AHEAD - 200), Vector3(400, 400, AHEAD + BEHIND + 400))
	parent.add_child(mi)
	return mi


## The tunnel: a tube along z round the ship, wide about it and pinching to a point far ahead.
## UV.x round (0..1), UV.y along (0 far ahead, 1 behind).
func _tunnel() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := 40
	var along := 36
	for j in along:
		for i in around:
			var q := [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]
			for k in [0, 1, 2, 0, 2, 3]:
				var a: int = q[k][0]
				var b: int = q[k][1]
				var t := float(b) / along
				var z := lerpf(-AHEAD, BEHIND, t)
				var ahead := clampf(-z / AHEAD, 0.0, 1.0)
				var r := TUNNEL_R * lerpf(1.0, 0.55, pow(ahead, 0.7)) * (1.0 + 0.3 * clampf(z / BEHIND, 0.0, 1.0))
				var ang := TAU * a / around
				st.set_uv(Vector2(float(a) / around, t))
				st.add_vertex(Vector3(cos(ang) * r, sin(ang) * r * 0.8, z))
	return st.commit()


## Two ribbons spiralling round the ship's path, from far ahead to just behind it.
func _ribbon_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 90
	for strand in 2:
		var ph := TAU * strand / 2.0
		var pts: Array = []
		for k in seg + 1:
			var t := float(k) / seg
			var z := lerpf(-AHEAD * 0.75, 60.0, t)
			var a := ph + t * TAU * 2.5
			var r := lerpf(6.0, 26.0, pow(t, 0.8))
			var c := Vector3(cos(a) * r, sin(a) * r * 0.7, z)
			var w := Vector3(-sin(a), cos(a) * 0.7, 0.0).normalized() * lerpf(0.3, 1.3, t)
			pts.append([c - w, c + w, t])
		for k in seg:
			var p0: Array = pts[k]
			var p1: Array = pts[k + 1]
			var quad := [[p0[0], Vector2(0, p0[2])], [p0[1], Vector2(1, p0[2])], [p1[1], Vector2(1, p1[2])], [p1[0], Vector2(0, p1[2])]]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_uv(quad[idx][1])
				st.add_vertex(quad[idx][0])
	return st.commit()


## Streaks of light: thin quads laid along z on a shell round the path; the shader runs them back past the ship.
func _streak_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 23
	for n in STREAKS:
		var a := r.randf() * TAU
		var rad := r.randf_range(34.0, 110.0) # clear of the chase camera (about 20 off the path)
		var c := Vector3(cos(a) * rad, sin(a) * rad * 0.75, 0.0)
		var side := Vector3(-sin(a), cos(a), 0.0) * r.randf_range(0.06, 0.16)
		var phase := r.randf()
		var corners := [[c - side + Vector3(0, 0, -0.5), Vector2(0, 0)], [c + side + Vector3(0, 0, -0.5), Vector2(1, 0)],
			[c + side + Vector3(0, 0, 0.5), Vector2(1, 1)], [c - side + Vector3(0, 0, 0.5), Vector2(0, 1)]]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_uv(corners[idx][1])
			st.set_uv2(Vector2(phase, 0.0))
			st.add_vertex(corners[idx][0])
	return st.commit()


func _build_button() -> void:
	button = Icon.button("fold", Vector2(150, 150))
	Hud.place(button, Vector2(1, 1), Vector2(-330, -440), Vector2(150, 150))
	button.pressed.connect(toggle)
	main.hud.flight.add_child(button)


## Can the drive be switched on now?
func available() -> bool:
	return blocked_by() == ""


## What stops the drive now: "" (nothing), "pirate" (pirates chasing), "map" (inside a system or near a planet),
## "busy" (not flying). Named after the symbol shown when the button is pressed anyway.
func blocked_by() -> String:
	if main == null or main.run == null or main.state != Main.S.FLY:
		return "busy"
	for p in main.pirates:
		if not p.leaving:
			return "pirate"
	if Data.system_at(main.ship.position) >= 0 or main.near_planet >= 0:
		return "map"
	return ""


func busy() -> bool:
	return mode != F.IDLE


func toggle() -> void:
	if mode == F.IDLE:
		var why := blocked_by()
		if why == "":
			_engage()
		elif why != "busy":
			_refuse(why)
	else:
		_drop()


## Pressed when it can't be used: the button shakes and a symbol says why (the 2026-12-20 web check found presses
## on the dim button gave no sign at all).
func _refuse(why: String) -> void:
	main.hud.toast(why, "", Color(1.0, 0.4, 0.3) if why == "pirate" else Icon.AMBER)
	var x := button.position.x
	var tw := button.create_tween()
	for k in 4:
		tw.tween_property(button, "position:x", x + (10.0 if k % 2 == 0 else -10.0), 0.04)
	tw.tween_property(button, "position:x", x, 0.04)


func _engage() -> void:
	mode = F.CHARGE
	_t = 0.0
	_aim = false
	if main.course >= 0:
		var to := Data.planet_pos(main.course) - main.ship.position
		_aim = main.ship.forward().angle_to(to) < deg_to_rad(100.0)


func _jump() -> void:
	mode = F.FOLD
	_t = 0.0
	var s := main.ship
	Fx.burst(main, s.position + s.forward() * 8.0 * main.ship_size(), "flash", Color(0.8, 0.7, 1.0) * 0.5, 12.0, 0.25, 0.2, 1.0)
	Fx.burst(main, s.position + s.forward() * 6.0, "ring", Color(0.5, 0.8, 1.0) * 0.45, 14.0, 0.5, 0.3, 1.6)
	main.shake = 0.1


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
		return
	if main.state != Main.S.FLY:
		_drop()
		return
	_t += delta
	if _aim and main.course >= 0:
		var to := Data.planet_pos(main.course) - s.position
		var diff := wrapf(atan2(-to.x, -to.z) - s.heading, -PI, PI)
		s.steer = clampf(-diff * 2.5, -1.0, 1.0)
	elif mode == F.FOLD:
		s.steer *= 0.35
	if mode == F.CHARGE:
		var k := clampf(_t / maxf(charge_time, 0.01), 0.0, 1.0)
		s.glow_extra = k * 1.5
		if not available():
			_drop()
		elif _t >= charge_time:
			_jump()
		return
	s.boost = speed_mult
	s.throttle = 1.0
	s.glow_extra = 0.0
	# drop out at the edge of a system ahead, or at the map's edge
	for i in Data.SYSTEMS.size():
		var to_star := Data.system_pos(i) - s.position
		if to_star.length() < Data.SYSTEM_REACH + 30.0 and to_star.dot(s.forward()) > 0.0:
			_drop()
			return
	if s.position.length() > Data.WORLD_EDGE - 40.0:
		_drop()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fold") and main.state == Main.S.FLY:
		toggle()


func _process(delta: float) -> void:
	if main == null or main.ship == null:
		return
	var s := main.ship
	var want := 1.0 if mode == F.FOLD else 0.0
	_amt = move_toward(_amt, want, delta * (1.2 if want > _amt else 0.6))
	visible = _amt > 0.001
	if mode == F.FOLD:
		global_position = s.position
		rotation = Vector3(0.0, s.heading, 0.0)
	var k := smoothstep(0.0, 1.0, _amt) * wake_strength # eases in over the first second, so the jump isn't a white-out
	_tunnel_mat.set_shader_parameter("strength", k * 0.09)
	_ribbon_mat.set_shader_parameter("strength", k * 0.5)
	_streak_mat.set_shader_parameter("strength", k * 0.55)
	var v := s.speed if mode == F.FOLD else 0.0
	_streak_mat.set_shader_parameter("streak_speed", v * 1.6)
	_streak_mat.set_shader_parameter("stretch", 8.0 + v * 0.12)
	_ribbons.rotation.z += delta * (1.2 if mode == F.FOLD else 0.3)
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
		var dim := not on and not available()
		var ic: Icon = button.get_meta("icon")
		var tint := Icon.AMBER
		if on:
			tint = Color(0.7, 0.6, 1.0).lerp(Color(0.5, 0.95, 1.0), 0.5 + 0.5 * sin(_t * 8.0))
		if ic.tint != tint:
			ic.set_kind("fold", tint)
		button.modulate.a = 0.4 if dim else 1.0
