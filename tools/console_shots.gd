extends SceneTree
## Stills of the flight console driven by fake touches (several fingers at once), at the window's size, for a loadout.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/console_shots.gd -- --out=<dir> [--kit=basic|carrier] [--extra] [--phone]
##   basic: the first hull as it starts; carrier: the hull with the biggest fighter bay, every upgrade at the top;
##   --extra: a made-up extra component ("shields", no 3D part) to show a control going onto the screen.

var out := "user://console_shots"
var kit := "basic"
var extra := false
var main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--kit="):
			kit = a.substr(6)
		elif a == "--extra":
			extra = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	var path := "%s/%dx%d_%s_%s.png" % [out, s.x, s.y, kit, name]
	img.save_png(path)
	print("SHOT ", path)


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = root.get_final_transform() * at
	e.pressed = pressed
	Input.parse_input_event(e)


func _drag(index: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = root.get_final_transform() * at
	Input.parse_input_event(e)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	main.traffic.enabled = false
	if kit == "carrier":
		var best := 0
		for h in Data.HULLS.size():
			if Data.hull_bay(h) > Data.hull_bay(best):
				best = h
		main.run.kind = best
		for k in main.run.levels:
			main.run.levels[k] = (Data.UPGRADE_COSTS[k] as Array).size()
		main.run.wing = Data.hull_bay(best)
		main.refit_ship()
	if extra:
		ShipModules.register({"id": "shields", "needs": "shields", "socket": "key", "part": "", "icon": "hull", "rank": 3})
		ShipModules.test_components = ["shields"]
	await _frames(5)
	main.undock()
	await _frames(90)
	var c: Console = main.hud.console
	print("KIT ", kit, " comps=", ShipModules.components(main.run), " slots=", c.slots.keys(), " strip=", c.strip(), " screen=", c.housing("Screen"))
	await _shot("orbit")
	var px := c.model.px_per_metre()
	# leave orbit, then fly: the stick pushed up and right, fire held
	_touch(3, c.point("Leave"), true)
	_touch(3, c.point("Leave"), false)
	await _frames(300)
	print("SPHERE ", main.ship.sphere, " speed=", main.ship.speed)
	var home := c.point("Stick")
	_touch(0, home, true)
	await _frames(1)
	_drag(0, home + Vector2(0.25, -0.5) * px)
	if c.fitted("guns"):
		_touch(2, c.point("Fire"), true)
	await _frames(60)
	print("PUSHED stick=", main.hud.stick.value, " speed=", main.ship.speed, " steer=", main.ship.steer, " fire=", main.hud.fire_btn.held)
	await _shot("flying")
	_touch(0, home, false)
	_touch(2, c.point("Fire"), false)
	await _frames(45)
	print("LET GO 0.75s speed=", main.ship.speed)
	await _frames(60)
	print("LET GO 1.75s speed=", main.ship.speed)
	# the fold lever: flipped up its channel to engage, brought back down to drop out
	if c.fitted("fold"):
		# (nosed away from the planet just left, so the fold has room to run)
		var away: Vector3 = main.ship.position - Data.planet_pos(main.docked_at)
		main.ship.heading = atan2(-away.x, -away.z)
		print("FUEL ", main.run.fuel, " dry=", main.run.dry(), " available=", main.fold.available())
		var rest := c.point("FoldLo")
		var up := c.point("FoldHi")
		_touch(4, rest, true)
		for k in 8:
			await _frames(1)
			_drag(4, rest.lerp(up, (k + 1) / 8.0))
		_touch(4, up, false)
		await _frames(20)
		print("PULLED fold mode=", main.fold.mode, " lever=", c.fold_pos)
		await _shot("fold_pulled")
		await _frames(90)
		print("FOLD mode=", main.fold.mode, " speed=", main.ship.speed)
		await _shot("folding")
		_touch(5, up, true)
		for k in 8:
			await _frames(1)
			_drag(5, up.lerp(rest, (k + 1) / 8.0))
		_touch(5, rest, false)
		await _frames(20)
		print("PUSHED BACK fold mode=", main.fold.mode, " lever=", c.fold_pos)
	if c.fitted("launch"):
		_touch(6, c.point("Launch"), true)
		_touch(6, c.point("Launch"), false)
		await _frames(30)
		print("LAUNCH out=", main.wing.out.size())
	# a hail on the screen, answered by a tap on its last plate
	main.run.cargo[0] = 5
	main.meet_trader(null)
	await _frames(10)
	print("HAIL state=", main.state, " hailing=", c.screen.hailing)
	await _shot("hail")
	var glass := c.housing("Screen")
	var k_px := glass.size / Vector2(ConsoleScreen.SIZE)
	_touch(7, glass.position + Vector2(ConsoleScreen.SIZE.x - 60, 336) * k_px, true)
	_touch(7, glass.position + Vector2(ConsoleScreen.SIZE.x - 60, 336) * k_px, false)
	await _frames(10)
	print("ANSWERED state=", main.state, " hailing=", c.screen.hailing)
	main.meet_pirates([])
	await _frames(10)
	await _shot("pirate_hail")
	main.hud.popup.choose(1)
	await _frames(10)
	print("PIRATE answered state=", main.state)
	quit()
