extends SceneTree
## The fold wake as the play camera sees it, at a phone's uneven frame rate: about 24 fps with random hitches. Folds
## straight, then turns hard right while folding (every frame of the turn saved for a clip), then drops out.
## Stills: straight, mid_turn, after_fold. Frames: clip_###.png (half size).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/wake_check.gd -- --out=<dir>

var out := "user://wake_check"
var _n := 0
var turn := "turn_right" # --turn=left|right|none: which way the fold turns before dropping out
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--turn="):
			turn = {"left": "turn_left", "right": "turn_right"}.get(a.substr(7), "")
	DirAccess.make_dir_recursive_absolute(out)
	Engine.max_fps = 24
	_rng.seed = 3
	_run.call_deferred()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


## One frame, now and then a hitch (a slow phone frame); with clip, the frame is saved.
func _tick(clip := false, full := "") -> void:
	if _rng.randf() < 0.1:
		OS.delay_msec(_rng.randi_range(60, 140))
	await process_frame
	if full != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, full])
	if clip:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2)
		img.save_png("%s/clip_%03d.png" % [out, _n])
		_n += 1


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	var start := Vector3(2600, 0, 4600) # (dark: few stars and little haze under it)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--at="): # --at=x,z: another start, e.g. over bright haze
			var xz := a.substr(5).split(",")
			start = Vector3(float(xz[0]), 0, float(xz[1]))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hull="): # --hull=Barge: fly another hull (by name)
			for h in Data.HULLS.size():
				if String(Data.HULLS[h]["name"]) == a.substr(7):
					main.run.kind = h
					main.refit_ship()
	var to := Vector3(1, 0, 0.3)
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = start
	main.ship.heading = atan2(-to.x, -to.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed
	main.hud.lever.set_lever(1.0)
	main.course = -1
	main._follow_cam(1.0, true)
	if "--noribbon" in OS.get_cmdline_user_args():
		main.galaxy._ribbon.layers = 0
	main.galaxy.calm()
	if "--time" in OS.get_cmdline_user_args():
		await _time(main)
		return
	if "--twinkle" in OS.get_cmdline_user_args():
		await _twinkle(main)
		return
	if "--clip" in OS.get_cmdline_user_args():
		await _clip(main)
		return
	for i in 10:
		await _tick()
	main.fold.toggle()
	for i in 40:
		await _tick(false, "start_%02d" % i if i < 24 else "")
	await _shot("straight")
	if turn != "":
		Input.action_press(turn)
	for i in 70:
		await _tick(true)
		if i == 35:
			await _shot("mid_turn")
	if turn != "":
		Input.action_release(turn)
	for i in 10:
		await _tick(true)
	if main.fold.mode != FoldDrive.F.IDLE:
		main.fold.toggle() # drop out
	for i in 30:
		await _tick(true, "end_%02d" % i)
	await _shot("after_fold")
	print("clip frames ", _n, " fold mode ", main.fold.mode)
	quit()


## --clip: about 6 s of game time, every frame saved (seq_####.png, full size): folding straight 2 s, turning 2 s,
## dropping out 2 s. Run with --fixed-fps N on Godot's own command line and --fps=N here, so each frame is a true step
## however long saving takes; make the film at that rate.
func _clip(main) -> void:
	Engine.max_fps = 0
	var fps := 60 # --fps=N: the same number as --fixed-fps (Godot keeps its own arguments to itself)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fps="):
			fps = int(a.substr(6))
	# --case=: the fold's end and the bow wave let go, rolling on and settling (galaxy.gd's free waves):
	# straight (a stop), turn (a stop out of a turn), refold (folding again at once), arrive (dropping out short of a
	# planet ahead); with no case, the old clip (straight, turning, dropping out)
	var case := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="):
			case = a.substr(7)
	if case == "arrive":
		var pl := -1
		for i in Data.PLANETS.size():
			if Data.planet_on_layer(i) and Data.PLANETS[i].get("parent", -1) == -1:
				pl = i
				break
		var pc := Data.planet_pos(pl)
		var from := pc + Vector3(-0.8, 0, 0.6).normalized() * 1400.0
		var to := (pc - from).normalized()
		main.ship.position = from
		main.ship.heading = atan2(-to.x, -to.z)
		main.ship.rotation.y = main.ship.heading
		main._follow_cam(1.0, true)
		main.galaxy.calm()
		print("ARRIVE at ", Data.PLANETS[pl]["name"])
	main.fold.toggle()
	for i in 90: # (the drive charges and the ribbon grows before the clip starts)
		await process_frame
	var n := 0
	var steps := [["", 2.0], [turn, 2.0], ["drop", 2.0]]
	match case:
		"straight": steps = [["", 1.0], ["drop", 7.0]]
		"turn": steps = [[turn, 1.5], ["drop+" + turn, 0.6], ["", 6.0]]
		"refold": steps = [["", 1.0], ["drop", 1.0], ["fold", 3.0], ["drop", 6.0]]
		"arrive": steps = [["", 6.0]]
	var shots := "--noframes" not in OS.get_cmdline_user_args()
	for s in steps:
		var key: String = s[0]
		if key.begins_with("drop"):
			if main.fold.mode != FoldDrive.F.IDLE:
				main.fold.toggle()
			key = key.substr(5) if key.begins_with("drop+") else ""
		elif key == "fold":
			main.fold.toggle()
			key = ""
		if key != "":
			Input.action_press(key)
		for i in int(s[1] * fps):
			await process_frame
			if n % 15 == 0:
				_wave_line(main, n, fps)
			if shots:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/seq_%04d.png" % [out, n])
				if n % 30 == 0 and main.galaxy.lens != null: # the lens's slope picture, to see the bends themselves
					main.galaxy.lens._vp.get_texture().get_image().save_png("%s/slope_%04d.png" % [out, n])
			n += 1
		if key != "":
			Input.action_release(key)
	print("CLIP frames ", n, " at ", fps)
	quit()


## One line on the wakes: the ship's speed, its own wave's strength, and each free wave's age, strength, speed and
## how far its head is ahead of the ship (along the way it was let go).
func _wave_line(main, n: int, fps: int) -> void:
	var g = main.galaxy
	var t := "WAVE t %.2f fold %d ship v %.0f own w %.2f lens %s" % [float(n) / fps, main.fold.mode, main.ship.speed,
		g._wave.front_w, g.lens != null and g.lens._vp.render_target_update_mode != SubViewport.UPDATE_DISABLED]
	for f in g._free:
		var ahead: float = (f.pos - Vector3(main.ship.position.x, 0, main.ship.position.z)).dot(f.dir)
		t += " | free age %.2f w %.2f gain %.2f v %.0f ahead %.0f secs %d" % [f.age, f.front_w, f.gain,
			f.speed * exp(-f.age / f.tau), ahead, f.p.size()]
	print(t)


## --twinkle: the galaxy's stars twinkling with the ship still, 48 frames at 24 fps (tw_##), then from the star chart's
## top view (map_##), every frame saved full size, to step through.
func _twinkle(main) -> void:
	main.ship.speed = 0.0
	main.hud.lever.set_lever(0.0)
	for i in 24:
		await process_frame
	for i in 48:
		await _tick(false, "tw_%02d" % i)
	if main.has_method("open_map"):
		main.open_map()
		for i in 90:
			await process_frame
		for i in 48:
			await _tick(false, "map_%02d" % i)
	quit()


## --time: GPU and CPU frame time cruising (no wake) against folding (the wake drawn and bending the galaxy) and just
## after dropping out (the let-go wave settling), same place, no frame cap or hitches. Prints the two averages in ms.
func _time(main) -> void:
	Engine.max_fps = 0
	if "--nolens" in OS.get_cmdline_user_args() and main.galaxy.lens != null:
		main.galaxy.lens.queue_free() # the baseline: the wake without its lens pass
		main.galaxy.lens = null
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for phase in ["cruise", "fold", "settle"]:
		if phase == "fold":
			main.fold.toggle()
			for i in 60:
				await process_frame
		if phase == "settle": # (dropped out: the bow wave let go, rolling on and settling)
			main.fold.toggle()
		var gpu := 0.0
		var cpu := 0.0
		var lens_gpu := 0.0
		var lvp := RID()
		if main.galaxy.lens != null:
			lvp = main.galaxy.lens._vp.get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(lvp, true)
		var t0 := Time.get_ticks_usec()
		for i in 240:
			await process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
			if lvp.is_valid():
				lens_gpu += RenderingServer.viewport_get_measured_render_time_gpu(lvp)
		var wall := (Time.get_ticks_usec() - t0) / 240000.0
		print("TIME %s gpu %.3f ms (lens picture %.3f) cpu %.3f ms, frame %.2f ms, ribbon %s" % [phase, gpu / 240.0,
			lens_gpu / 240.0, cpu / 240.0, wall, main.galaxy._ribbon.visible])
	quit()
