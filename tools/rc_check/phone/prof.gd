extends SceneTree
## scratch: --where=<port|orbit|chart|chartz|space|cruise|fold|fight|lore|title>; prints PROFILE START/STOP round 300 frames
var main
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()
func w(s: float) -> void:
	await create_timer(s).timeout
func _run() -> void:
	var where := "port"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--where="):
			where = a.substr(8)
	await w(2.0)
	main.traffic.enabled = false
	if where != "title":
		StartPick.save(StartPick.starts(0)[0], 0)
		main.start_run()
		await w(5.0)
	if where == "yard":
		main.hud.port.show_tab(1)
		await w(2.0)
	if where not in ["title", "port", "yard"]:
		main.hud.port.launch()
		while main.state != main.S.FLY:
			await process_frame
		await w(4.0)
	if where in ["chart", "chartz", "lore"]:
		main._exit_sphere(); main._ride = -1; main.orbit_body = -1; main.ship.sphere = false
		main.open_map()
		await w(4.0)
		if where != "chart":
			main.hud.map.zoom(maxi(main.active_system, 0))
			await w(3.0)
		if where == "lore":
			main.hud.open_planet(0)
			await w(3.0)
	if where in ["space", "cruise", "fold", "fight"]:
		main._exit_sphere(); main._ride = -1; main.orbit_body = -1; main.ship.sphere = false
		main.ship.position = Vector3(1800, 0, 1800)
		await w(3.0)
	if where == "late":
		main._exit_sphere(); main._ride = -1; main.orbit_body = -1; main.ship.sphere = false
		main.ship.position = Vector3(1800, 0, 1800)
		await w(72.0)
	if where == "lane":
		main._exit_sphere(); main._ride = -1; main.orbit_body = -1; main.ship.sphere = false
		var best := Vector3.ZERO
		var bn := -1
		for g in main.lanes.groups:
			var k := 0
			for h in main.lanes.groups:
				if (h["p"] as Vector3).distance_to(g["p"]) < 220.0:
					k += (h["members"] as Array).size()
			if k > bn:
				bn = k
				best = g["p"]
		main.ship.position = Vector3(best.x + 10, 0, best.z + 20)
		main.ship.speed = 0.0
		await w(3.0)
		if main.state == main.S.POPUP:
			main._talk().choose(9, true)
	if where in ["cruise", "fold"]:
		Input.action_press("throttle_up")
		await w(3.0)
	if where == "fold":
		main.run.fuel = 8.0
		main.fold.toggle()
		await w(2.0)
	if where == "fight":
		main.run.day = 5.0
		var s = main.ship
		var p: Vector3 = s.position + s.forward() * 120.0
		p.y = 0.0
		main.traffic._add_group(p, 3, [p, p, p] as Array[Vector3], true)
		var g: Dictionary = main.traffic.groups.pop_back()
		main.meet_pirates(g["ships"])
		await w(3.0)
		main._talk().choose(1, true)
		await w(2.0)
	print("PROFILE START ", where)
	var t0 := Time.get_ticks_usec()
	for i in 240:
		if where == "fight":
			main.run.shield = main.run.shield_max()
			for q in main.pirates:
				q.hp = 1000.0
		await process_frame
	print("PROFILE STOP %s %.2f ms a frame state %d" % [where, (Time.get_ticks_usec() - t0) / 240000.0, main.state])
	await w(0.3)
	quit()
