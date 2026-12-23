extends SceneTree
## The small wake in turns (the user, 2026-12-23: "The wake disappears when you turn"): short clips of the Drifter
## towing seven cards in open space at cruise, every 2nd frame (15 fps at --fixed-fps 30): a steady cruise, gentle
## turns both ways, full lock both ways (the steering keys), a slalom, a dash in a turn, and a fold with a turn.
## Frames <out>/<clip>_###.png; join with ffmpeg. --at=x,z another start (default open space, over black).
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/wake_turn_clip.gd -- --out=<dir>

var out := "user://wake_turn_clip"
var start := Vector3(2600, 0, 5500)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--at="):
			var p := a.substr(5).split(",")
			start = Vector3(float(p[0]), 0, float(p[1]))
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _fly(main, at: Vector3, to: Vector3) -> void:
	main.orbit_planet = -1
	main.orbit_body = -1
	main.orbit_star = -1
	main.set("_orbit_t", 0.0)
	main.set("_leaving", -1)
	main.set("_ride", -1)
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = at
	main.ship.heading = atan2(-to.x, -to.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed
	main.hud.lever.set_lever(1.0)
	main.hud.show_flight()


func _keys(left: bool, right: bool) -> void:
	for pair in [["turn_left", left], ["turn_right", right]]:
		if pair[1]:
			Input.action_press(pair[0])
		else:
			Input.action_release(pair[0])


## n frames; steer(f) gives -1 (full lock left), 1 (right), 0, or a gentle rate in rad/s as a Vector2(rate, 0).
func _film(main, name: String, n: int, steer: Callable, event := Callable()) -> void:
	for f in n:
		var s = steer.call(f)
		if s is Vector2:
			_keys(false, false)
			main.ship.heading -= s.x / 30.0
		else:
			_keys(s < 0, s > 0)
		if event.is_valid():
			event.call(f)
		await process_frame
		if f % 2 == 0:
			await _shot("%s_%03d" % [name, f / 2])
	_keys(false, false)


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	for i in 20:
		await process_frame
	main.traffic.enabled = false
	var r := RandomNumberGenerator.new()
	r.seed = 12
	main.run.hand.clear()
	main.run.hand_from.clear()
	for i in 7:
		main.run.hand.append(r.randi_range(0, 51))
		main.run.hand_from.append([-1, 1.0, 0])
	_fly(main, start, Vector3(1, 0, 0.3))
	for f in 90:
		await process_frame
	await _film(main, "cruise", 60, func(_f): return 0)
	await _film(main, "gentle", 150, func(f): return Vector2(0.45 if f < 75 else -0.45, 0))
	await _film(main, "lock", 180, func(f): return -1 if f < 90 else 1)
	await _film(main, "slalom", 150, func(f): return -1 if (f / 25) % 2 == 0 else 1)
	await _film(main, "dash", 90, func(f): return 1 if f < 60 else 0, func(f):
		if f == 20:
			main.dash.go(Vector2(-1, 0)))
	await _film(main, "fold", 210, func(f): return 0 if f < 60 or f > 150 else -1, func(f):
		if f == 10 or f == 170:
			main.fold.toggle())
	quit()
