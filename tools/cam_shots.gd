extends SceneTree
## The cruise chase camera (Main.cam_pitch): stills cruising in open space, by a busy lane, flying at a planet, in a
## fold, plus the horizon's height on screen and whether the ship stands clear of the console. --pitch=23.4 gives
## the view before the user's "a tad more top down" (2026-12-23).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/cam_shots.gd -- --out=<dir> [--pitch=33] [--tag=after]

var out := "user://cam_shots"
var pitch := -1.0
var tag := ""
var main: Main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--pitch="):
			pitch = float(a.substr(8))
		elif a.begins_with("--tag="):
			tag = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var s := DisplayServer.window_get_size()
	root.get_texture().get_image().save_png("%s/%dx%d_%s%s.png" % [out, s.x, s.y, name, ("_" + tag) if tag != "" else ""])
	# the horizon (where the plane far ahead meets the sky) and the ship's lowest point, as shares of the height
	var cam := main.cam
	var far := main.ship.position + main.ship.forward() * 20000.0
	var hz := cam.unproject_position(far).y / float(s.y) if not cam.is_position_behind(far) else -1.0
	var top := main.hud.console.top() / maxf(main.hud.console.size.y, 1.0) if main.hud.console.is_visible_in_tree() else 1.0
	print("SHOT %s horizon %.2f  ship at %.2f  console top %.2f" % [name, hz,
		cam.unproject_position(main.ship.position).y / float(s.y), top])


func _place(p: Vector3, f: Vector3, speed := 0.6) -> void:
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = p
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed * speed
	main.hud.lever.set_lever(speed)
	main._follow_cam(1.0, true)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	if pitch >= 0.0:
		main.cam_pitch = pitch
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	await _frames(90)
	# open space: well out from the home system, heading away from its star
	var home := Data.planet_system(main.run.port if main.run.get("port") != null else 0)
	var sp := Data.system_pos(maxi(home, 0))
	var away := Vector3(1, 0, 0.4).normalized()
	_place(sp + away * 900.0, away)
	await _frames(60)
	await _shot("open")
	# by a busy lane: behind a convoy, a little to one side
	for g in main.lanes.groups:
		if g["kind"] == "convoy" and main.lanes.routes[g["route"]]["kind"] == "lane":
			var fr: Array = main.lanes._group_frame(g)
			var p: Vector3 = fr[0]
			var f: Vector3 = fr[1]
			_place(p - f * 120.0 + Vector3(-f.z, 0.0, f.x) * 35.0, f, 0.5)
			break
	await _frames(40)
	await _shot("lane")
	# flying at a planet: 220 off its surface, nose at it
	var pi := 0
	var pp := Data.planet_pos(pi)
	var from := pp + Vector3(0.6, 0, 0.8).normalized() * (Data.planet_radius(pi) + 220.0)
	_place(from, (pp - from).normalized(), 0.5)
	await _frames(40)
	await _shot("planet")
	# in a fold, open space
	_place(sp + away * 1500.0, away, 1.0)
	await _frames(10)
	main.fold.toggle()
	for i in 150:
		await process_frame
	await _shot("fold")
	main.fold.stop()
	quit()
