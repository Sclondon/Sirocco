extends SceneTree
## The lane traffic (scripts/lanes.gd): a still by the home capital's station, one on a trade lane, the counts, and
## what the lanes cost a frame (CPU: their step and drawing, timed directly; GPU: the window with and without them).
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 430x900 -s res://tools/lanes_shots.gd -- --out=<dir>

var out := "user://lanes_shots"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	img.save_png("%s/%dx%d_%s.png" % [out, s.x, s.y, name])
	print("SHOT ", name)


func _gpu(n: int) -> float:
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var t := 0.0
	for i in n:
		await process_frame
		t += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	return t / n


func _place(main, p: Vector3, f: Vector3) -> void:
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = p
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed * 0.5
	main.hud.lever.set_lever(0.5)
	main._follow_cam(1.0, true)


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	var lanes: Lanes = main.lanes
	var c := lanes.counts()
	print("LANES routes ", lanes.routes.size(), " groups ", c.x, " ships ", c.y, " outposts ", lanes.outposts.size())
	# by the home capital's station, looking at it
	var st: Dictionary = lanes.outposts[0]
	var sp: Vector3 = st["pos"]
	var from := sp + Vector3(160.0, 0.0, 120.0)
	_place(main, from, (sp - from).normalized())
	for i in 40:
		await process_frame
	await _shot("station")
	# CPU of the lanes, timed directly
	var t0 := Time.get_ticks_usec()
	for i in 60:
		lanes.step(1.0 / 30.0)
		lanes._process(1.0 / 30.0)
	var cpu := (Time.get_ticks_usec() - t0) / 60.0 / 1000.0
	var on := await _gpu(30)
	lanes.visible = false
	var off := await _gpu(30)
	lanes.visible = true
	print("COST lanes CPU ", snappedf(cpu, 0.01), " ms a frame; window GPU ", snappedf(on, 0.01), " ms with, ",
		snappedf(off, 0.01), " without; full models now ", lanes.counts().z)
	# on a trade lane, by a convoy, looking along it
	for g in lanes.groups:
		if g["kind"] == "convoy" and lanes.routes[g["route"]]["kind"] == "lane":
			var fr := lanes._group_frame(g)
			var p: Vector3 = fr[0]
			var f: Vector3 = fr[1]
			_place(main, p - f * 140.0 + Vector3(-f.z, 0.0, f.x) * 40.0, f)
			break
	for i in 30:
		await process_frame
	await _shot("lane")
	print("full models now ", lanes.counts().z)
	# a pirate band beside a patrol: the patrol should go after it
	main.traffic.enabled = true
	for g in lanes.groups:
		if g["kind"] == "patrol" and lanes.routes[g["route"]]["kind"] == "loop":
			var gp: Vector3 = lanes._group_frame(g)[0]
			_place(main, gp + Vector3(0, 0, 300.0), Vector3(0, 0, -1))
			main.ship.speed = 0.0
			main.hud.lever.set_lever(0.0)
			main.traffic._add_group(gp + Vector3(250.0, 0.0, 0.0), 2, [gp + Vector3(250.0, 0.0, 0.0)] as Array[Vector3], false)
			main.traffic.notice = 0.0 # (they leave the player be, for this check)
			var band: Array = main.traffic.groups[-1]["ships"]
			for i in 240:
				await process_frame
				if i == 120:
					await _shot("patrol")
			var alive := 0
			for p in band:
				if is_instance_valid(p) and not p.is_queued_for_deletion():
					alive += 1
			print("PATROL chased ", g["chase"] != null or alive < 2, ", pirates left ", alive, " of 2")
			break
	quit()
