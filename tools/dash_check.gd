extends SceneTree
## The swipe dash (scripts/dash.gd): fake fingers at the window's size, the stick held by one while the other swipes;
## taps, slow drags and steering must not dash; cooldown and charges; refused while folding; keys (double tap, Shift);
## a dash at a planet's edge never goes inside it; the distance at the frame rate given (run with --fixed-fps N).
## Prints DASH lines and "DASH fails N". --clip saves frames of a left dodge, a right dodge and a dash ahead.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 [--fixed-fps 30] -s res://tools/dash_check.gd -- --out=<dir> [--clip]

var out := "user://dash_check"
var clip := false
var main: Main
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--clip":
			clip = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(secs: float) -> void:
	var t := 0.0
	while t < secs:
		await process_frame
		t += main.get_process_delta_time()


func _check(what: String, ok: bool, note := "") -> void:
	print("DASH %-28s %s %s" % [what, "ok" if ok else "FAIL", note])
	if not ok:
		fails += 1


func _ev(e: InputEvent, at: Vector2) -> void:
	e.position = root.get_final_transform() * at
	Input.parse_input_event(e)


func _down(i: int, at: Vector2) -> void:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.pressed = true
	_ev(t, at)


func _up(i: int, at: Vector2) -> void:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.pressed = false
	_ev(t, at)


func _move(i: int, at: Vector2) -> void:
	var d := InputEventScreenDrag.new()
	d.index = i
	_ev(d, at)


# A finger stroke from `a` by `by` (canvas units) over `secs`.
func _stroke(i: int, a: Vector2, by: Vector2, secs: float) -> void:
	_down(i, a)
	await process_frame
	var t0 := Time.get_ticks_msec()
	var n := maxi(3, int(secs * 30.0))
	for k in n:
		var target := t0 + int(secs * 1000.0 * (k + 1) / n)
		while Time.get_ticks_msec() < target:
			await process_frame
		_move(i, a + by * float(k + 1) / n)
	await process_frame
	_up(i, a + by)
	await process_frame


func _place(p: Vector3, f: Vector3, speed := 0.5) -> void:
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = p
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed * speed
	main.hud.lever.set_lever(speed)
	main.dash.stop()
	main._follow_cam(1.0, true)


func _view() -> Vector2:
	var vp := root.get_visible_rect().size
	var top: float = main.hud.console.top()
	return Vector2(vp.x * 0.5, top * 0.55)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var s := DisplayServer.window_get_size()
	root.get_texture().get_image().save_png("%s/%dx%d_%s.png" % [out, s.x, s.y, name])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	await _frames(60)
	var sp := Data.system_pos(0)
	var away := Vector3(1, 0, 0.4).normalized()
	var vp := root.get_visible_rect().size
	var unit := minf(vp.x, vp.y)
	var v := _view()
	var stick: Vector2 = main.hud.console.point("Stick")
	if clip:
		await _clip(sp, away, v, unit)
		quit()
		return

	# a swipe left with the stick held by the other thumb
	_place(sp + away * 900.0, away)
	await _frames(5)
	# the distance at this frame rate, from a standstill, first (later checks use real-time strokes, which a low
	# fixed frame rate stretches)
	_place(sp + away * 900.0, away, 0.0)
	await _frames(3)
	var q0 := main.ship.position
	var qr := main.ship.right()
	main.dash.go(Vector2(-1, 0))
	await _wait(1.0)
	print("DASH first: a dodge goes %.2f across at %.4f s a frame" % [(main.ship.position - q0).dot(qr), main.get_process_delta_time()])
	_place(sp + away * 900.0, away)
	await _frames(3)
	_down(0, stick)
	_move(0, stick + Vector2(0, -40))
	await _frames(3)
	var c0 := main.dash.count
	var p0 := main.ship.position
	var r := main.ship.right()
	await _stroke(1, v, Vector2(-unit * 0.2, 0), 0.08)
	await _frames(20)
	var side := (main.ship.position - p0).dot(r)
	_check("swipe left, stick held", main.dash.count == c0 + 1 and side < -5.0, "moved %.1f across" % side)
	_check("stick still held", main.hud.console._stick_touch == 0 and main.hud.stick.value.length() > 0.05)
	_up(0, stick)
	await _frames(70)
	# a swipe high up, where the top strip was (gone since 2026-12-23)
	_place(sp + away * 900.0, away)
	await _frames(3)
	c0 = main.dash.count
	await _stroke(1, Vector2(vp.x * 0.5, vp.y * 0.05), Vector2(unit * 0.2, 0), 0.08)
	await _frames(20)
	_check("swipe right at the top of the screen", main.dash.count == c0 + 1, "y %.0f" % (vp.y * 0.05))
	await _frames(70)
	# right, up, down
	for d in [[Vector2(1, 0), "swipe right"], [Vector2(0, -1), "swipe up (ahead)"], [Vector2(0, 1), "swipe down (back)"]]:
		_place(sp + away * 900.0, away, 0.0 if d[0].y > 0 else 0.5)
		await _frames(3)
		c0 = main.dash.count
		p0 = main.ship.position
		var f := main.ship.forward()
		r = main.ship.right()
		var sp0 := main.ship.speed
		await _stroke(1, v, (d[0] as Vector2) * unit * 0.2, 0.08)
		await _frames(20)
		var mv := main.ship.position - p0
		var ok: bool = main.dash.count == c0 + 1
		if d[0].x > 0:
			ok = ok and mv.dot(r) > 5.0
		elif d[0].y < 0:
			ok = ok and mv.dot(f) > sp0 * 20.0 / 60.0 + 5.0
		else:
			ok = ok and mv.dot(f) < -5.0
		_check(d[1], ok, "across %.1f along %.1f" % [mv.dot(r), mv.dot(f)])
		await _frames(100)
	# taps, slow drags and steering do nothing
	_place(sp + away * 900.0, away)
	await _frames(3)
	c0 = main.dash.count
	_down(1, v)
	await _frames(2)
	_up(1, v)
	_check("tap", main.dash.count == c0)
	await _stroke(1, v, Vector2(-unit * 0.25, 0), 1.0)
	_check("slow drag", main.dash.count == c0)
	await _stroke(1, v, Vector2(-unit * 0.03, 0), 0.05)
	_check("tiny flick", main.dash.count == c0)
	await _stroke(0, stick, Vector2(-unit * 0.2, 0), 0.08) # (a quick flick of the stick)
	_check("flick on the stick", main.dash.count == c0)
	# charges and the cooldown
	_place(sp + away * 900.0, away)
	await _frames(3)
	c0 = main.dash.count
	var n := main.dash.charges_max()
	for k in n + 1:
		await _stroke(1, v, Vector2(unit * 0.2, 0), 0.08)
		await _wait(main.dash._len + 0.05)
	_check("charges", main.dash.count == c0 + n, "%d of %d (max %d)" % [main.dash.count - c0, n + 1, n])
	await _wait(Dash.COOLDOWN * main.dash.charges_max() + 0.2)
	c0 = main.dash.count
	await _stroke(1, v, Vector2(unit * 0.2, 0), 0.08)
	_check("back after cooldown", main.dash.count == c0 + 1)
	await _frames(100)
	# keys: double tap and Shift
	_place(sp + away * 900.0, away)
	await _frames(3)
	c0 = main.dash.count
	for k in 2:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_A
		e.pressed = true
		Input.parse_input_event(e)
		await _frames(2)
		var e2 := e.duplicate()
		e2.pressed = false
		Input.parse_input_event(e2)
		await _frames(4)
	_check("double tap A", main.dash.count == c0 + 1)
	await _frames(110)
	var s := InputEventKey.new()
	s.physical_keycode = KEY_D
	s.shift_pressed = true
	s.pressed = true
	Input.parse_input_event(s)
	await _frames(2)
	var s2 := s.duplicate()
	s2.pressed = false
	Input.parse_input_event(s2)
	await _frames(4)
	_check("shift D", main.dash.count == c0 + 2)
	await _frames(110)
	# refused while folding
	_place(sp + away * 1500.0, away, 1.0)
	main.fold.toggle()
	await _frames(60)
	c0 = main.dash.count
	await _stroke(1, v, Vector2(unit * 0.2, 0), 0.08)
	_check("fold: a sideways slip", main.dash.count == c0 + 1 and main.dash._roll == 0.0, "fold mode %d" % main.fold.mode)
	await _frames(40)
	c0 = main.dash.count
	await _stroke(1, v, Vector2(0, unit * 0.2), 0.08)
	_check("fold: no dash ahead", main.dash.count == c0 or not main.fold.busy(), "fold mode %d" % main.fold.mode)
	main.fold.stop()
	await _frames(60)
	# never into a planet: beside one, dodging toward it, again and again
	var pi := 0
	var pp := Data.planet_pos(pi)
	var rad := Data.planet_radius(pi)
	var out_dir := Vector3(0.6, 0, 0.8).normalized()
	var tang := Vector3(-out_dir.z, 0, out_dir.x)
	var deepest := INF
	for k in 3:
		_place(pp + out_dir * (rad + main.orbit_reach + 6.0), tang, 0.2)
		await _frames(2)
		var toward := -signf((pp - main.ship.position).dot(main.ship.right()))
		await _stroke(1, v, Vector2(-toward * unit * 0.2, 0), 0.08)
		for f2 in 40:
			await process_frame
			deepest = minf(deepest, main.ship.position.distance_to(pp) - rad)
	_check("planet edge", deepest > 0.0, "closest %.1f over the surface" % deepest)
	# the distance at this frame rate, from a standstill
	_place(sp + away * 900.0, away, 0.0)
	await _frames(3)
	p0 = main.ship.position
	r = main.ship.right()
	var dt := 0.0
	var went := main.dash.go(Vector2(-1, 0))
	await _wait(1.0)
	dt = main.get_process_delta_time()
	if not went:
		print("DASH refused: can ", main.dash.can(), " tube ", main.gates.near_tube(main.ship.position), " state ", main.state, " fold ", main.fold.mode)
	print("DASH frame %.4f s: a dodge goes %.2f across, roll back to %.3f" % [dt, (main.ship.position - p0).dot(r), main.ship.model.rotation.z])
	print("DASH fails ", fails)
	quit()


func _clip(sp: Vector3, away: Vector3, v: Vector2, unit: float) -> void:
	var dir := out + "/clip"
	DirAccess.make_dir_recursive_absolute(dir)
	_place(sp + away * 900.0, away)
	await _frames(30)
	var n := 0
	for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1)]:
		_down(1, v)
		await process_frame
		_move(1, v + d * unit * 0.2)
		for k in 36:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/f%04d.png" % [dir, n])
			n += 1
			await process_frame
		_up(1, v)
		for k in 60:
			await process_frame
	print("CLIP ", n, " frames in ", dir)
