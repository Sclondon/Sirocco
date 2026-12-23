extends SceneTree
## The trade screen's entrance (TradeExchange.enter), the deal's payoff and leaving, at Zahra after a landing.
## --time: the worst frame through the entrance and the deal at 60 and at 30 fps (Engine.max_fps), with sound cues.
## --clip: frames of a landing into the shop, a deal and leaving into <out>/clip/ (every frame at --fps, default 30;
## run Godot with --fixed-fps <fps> so it is true speed), then a short film with the trailer's ffmpeg.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/entrance_shots.gd -- --out=<dir> --time

var out := "user://entrance_shots"
var timing := false
var clip := false
var fps := 30
var main: Main
var _rec := false
var _n := 0
var _cues: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--time":
			timing = true
		elif a == "--clip":
			clip = true
		elif a.begins_with("--fps="):
			fps = int(a.substr(6))
	DirAccess.make_dir_recursive_absolute(out + "/clip")
	_run()


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


func _record() -> void:
	while _rec:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
		img.save_png("%s/clip/f%04d.png" % [out, _n])
		_n += 1


## The worst frame (ms between frames) and the worst script time over `sec`, while `act` runs at the start.
func _worst(sec: float) -> String:
	var last := Time.get_ticks_usec()
	var worst := 0.0
	var proc := 0.0
	var n := 0
	var sum := 0.0
	var t0 := last
	while Time.get_ticks_usec() - t0 < sec * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		var d := (now - last) / 1000.0
		last = now
		worst = maxf(worst, d)
		sum += d
		n += 1
		proc = maxf(proc, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	return "worst %.1f ms, mean %.1f ms, worst process %.2f ms (%d frames)" % [worst, sum / maxi(n, 1), proc, n]


func _land_at(p: int) -> void:
	if main.state == Main.S.PORT:
		main.undock()
		await _wait(0.3)
	var c := Data.planet_pos(p)
	var r := Data.planet_radius(p)
	main.ship.position = c + Vector3(0, 0, 1) * (r + 30.0)
	main.near_planet = p
	main.state = Main.S.FLY
	main._into_orbit(p)
	await _wait(2.5)
	main._start_land(p, 1)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	main.run.cargo[2] = 6
	main.run.cargo[Data.SPICE] = 3
	await _wait(3.0)
	var port: PortUI = main.hud.port
	var ex: TradeExchange = port._exchange
	ex.cue.connect(func(w: String) -> void: _cues.append(w))
	var zahra := Data.PLANETS.find(Data.PLANETS.filter(func(r: Dictionary) -> bool: return r["name"] == "Zahra")[0])
	if timing:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		for cap in [60, 30, 0]: # (0: uncapped, the true cost)
			Engine.max_fps = cap
			await _land_at(zahra)
			while main.state != Main.S.PORT:
				await process_frame
			_cues.clear()
			print("TIME %d fps entrance %s" % [cap, await _worst(TradeExchange.ENTER_TIME + 0.3)])
			print("CUES ", _cues)
			for g in Data.stock(zahra):
				if not Data.is_spice(g) and g != 2:
					ex.move(1, g)
					break
			ex.move(0, 2)
			ex.refresh()
			await _frames(3)
			ex.approve()
			print("TIME %d fps deal %s" % [cap, await _worst(0.8)])
			ex.enter(TradeExchange.ENTER_TAB)
			print("TIME %d fps tab %s" % [cap, await _worst(0.4)])
			port._launch.pressed.emit()
			print("TIME %d fps leave %s" % [cap, await _worst(TradeExchange.LEAVE_TIME + 0.5)])
			print("LEFT ", main.state == Main.S.FLY)
		Engine.max_fps = 0
	if clip:
		await _land_at(zahra)
		_rec = true
		_record()
		while main.state != Main.S.PORT:
			await process_frame
		await _wait(TradeExchange.ENTER_TIME + 0.6)
		for g in Data.stock(zahra):
			if not Data.is_spice(g) and g != 2:
				ex.move(1, g)
				ex.move(1, g)
				break
		ex.move(0, 2)
		ex.refresh()
		await _wait(0.6)
		ex.approve()
		await _wait(1.2)
		port._launch.pressed.emit()
		await _wait(TradeExchange.LEAVE_TIME + 1.2)
		_rec = false
		await _frames(2)
		print("CLIP frames ", _n)
	# stills at moments of the entrance
	if not timing and not clip:
		await _land_at(zahra)
		while main.state != Main.S.PORT:
			await process_frame
		await _wait(TradeExchange.ENTER_TIME + 0.5)
		for k in [0.3, 0.45, 0.6, 0.75, 1.0]: # (held still at that point of the entrance)
			ex._u = k
			ex._u_rate = 0.0
			ex._anim()
			port._step_entrance(0.0)
			await _frames(2)
			await _shot("at_%03d" % int(k * 100))
	print("DONE")
	quit()
