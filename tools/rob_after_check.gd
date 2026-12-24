extends SceneTree
## After a robbery: a band met the natural way (Traffic's group, the encounter box, "fight") downs you near a port; the
## box tows you there; then you undock and fly on, away from the thieves. The band that robbed you must be gone for good
## (off to sell your cards: Piracy.stolen), and no band may come in Traffic's calm after a tow. Then you turn and hunt
## the thieves: they must be met. Prints AFTER lines.
## "$G" --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tools/rob_after_check.gd

func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for f in n:
		await process_frame


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	await _frames(20)
	var run = main.run
	run.day = 20.0
	while (run.hand as Array).size() < 5:
		run.hand.append(4)
		run.hand_from.append([-1, 1.0, 0])
	# open space some 700 past the surface of a market planet of home: robbed near a port
	var port: int = run.home
	var pp: Vector3 = Data.planet_pos(port)
	var out := pp - Data.system_pos(Data.planet_system(port))
	out.y = 0.0
	out = out.normalized()
	main.ship.position = pp + out * (Data.planet_radius(port) + 700.0)
	main.ship.position.y = 0.0
	main.ship.heading = atan2(-out.x, -out.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = 0.0
	await _frames(10)
	main.traffic.dev_spawn(0) # a band met the natural way: Traffic's group, then the box
	await _frames(30)
	var band: Array = main.pirates.duplicate()
	print("AFTER met: state %d pirates %d" % [main.state, band.size()])
	main.talk.choose(1, true) # fight
	await _frames(30)
	var robbed := false
	for f in 60 * 40:
		run.shield = 0.0
		await process_frame
		if main.state == Main.S.POPUP and main.talk != null and main.talk.is_open() \
				and String(main.talk._spec.get("icon", "")) == "pirate" and main.lanes.piracy._down.is_empty():
			robbed = true
			break
	print("AFTER robbed %s, stolen %s, day %.1f, band left %d" % [robbed, str(not main.lanes.piracy.stolen.is_empty()), run.day,
		band.filter(func(p): return is_instance_valid(p)).size()])
	main.talk.choose(0, true) # go on: towed to the port
	for f in 240:
		await process_frame
		if main.state == Main.S.PORT:
			break
	var thief: Vector3 = main.lanes.piracy.stolen_at()
	print("AFTER towed: state %d, thieves %.0f from the ship, calm %s" % [main.state,
		thief.distance_to(main.ship.position) if thief != Vector3.INF else -1.0, str(main.traffic.after_tow_calm())])
	main.undock()
	await _frames(10)
	var fails := 0
	var first := -1.0
	var band_back := false
	var home: Vector3 = main.ship.position
	# 1: fly away from the thieves for 6 s: they stay away (they were by the port: the old bug)
	for f in 60 * 6:
		_away(main, thief)
		await process_frame
		if main.lanes.piracy.stolen.get("ship") != null:
			band_back = true
	print("AFTER flying away: thieves back %s" % str(band_back))
	# 2: hunt them: placed 700 short of where they are, nose on them; then they are dealt with
	var met := false
	thief = main.lanes.piracy.stolen_at()
	if thief != Vector3.INF:
		var dir: Vector3 = (thief - main.ship.position)
		dir.y = 0.0
		dir = dir.normalized()
		main.ship.position = thief - dir * 700.0
		main.ship.heading = atan2(-dir.x, -dir.z)
		main.ship.rotation.y = main.ship.heading
		for f in 120:
			var tw: Vector3 = main.lanes.piracy.stolen_at() - main.ship.position
			main.ship.heading = atan2(-tw.x, -tw.z) # (steering at them)
			main.ship.rotation.y = main.ship.heading
			await process_frame
			if f % 30 == 0:
				var sa: Vector3 = main.lanes.piracy.stolen_at()
				print("AFTER hunt f%d dist %.0f hunting %s day %.2f until %.2f" % [f, sa.distance_to(main.ship.position), str(main.lanes.piracy._hunting(sa)), run.day, float(main.lanes.piracy.stolen.get("until", -1))])
			var sp = main.lanes.piracy.stolen.get("ship")
			if sp != null:
				met = true
				sp.hp = 0.0 # (killed the game's own way: the hunt is over)
				break
	print("AFTER hunted: thieves met %s (state %d orbit %d sphere %s stolen %s)" % [str(met), main.state, main.orbit_body, str(main.ship.sphere), str(main.lanes.piracy.stolen.keys())])
	await _frames(30)
	# 3: back by the port, flying on for 100 s: no band in the calm
	main.ship.position = home
	for f in 60 * 100:
		_away(main, Vector3.INF)
		await process_frame
		for p in main.pirates:
			if is_instance_valid(p) and (p as Node3D).position.distance_to(main.ship.position) < 1200.0:
				var calm: bool = main.traffic.after_tow_calm()
				if first < 0.0:
					first = f / 60.0
					print("AFTER pirate at %.1f s, %.0f m off, day %.1f, calm %s" % [first,
						(p as Node3D).position.distance_to(main.ship.position), run.day, str(calm)])
				if calm or band.has(p):
					fails += 1
	print("AFTER_CHECK thieves back unhunted %s, hunt %s, first pirate %.1f s, fails %d %s" % [str(band_back), str(met), first, fails,
		"ok" if fails == 0 and robbed and met and not band_back else "FAIL"])
	quit()


func _away(main, from: Vector3) -> void:
	if main.state == Main.S.POPUP and main.talk != null and main.talk.is_open():
		main.talk.choose(0, true)
	main.ship.throttle = 0.6
	if from != Vector3.INF:
		var away: Vector3 = main.ship.position - from
		away.y = 0.0
		main.ship.heading = atan2(-away.x, -away.z)
		main.ship.rotation.y = main.ship.heading
