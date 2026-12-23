extends SceneTree
## Hails on a flight to Earth (Traffic.may_hail): the bot flies from open space to Earth from three sides, with the
## shared pause already run out, and every encounter is counted. Wants at most one hail a flight.
## "$G" --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tools/hail_check.gd

var meets := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	main.bot = true
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	var earth := -1
	for i in Data.PLANETS.size():
		if Data.planet_name(i) == "Earth":
			earth = i
	var worst := 0
	for side in 3:
		main.undock()
		for i in 10:
			await process_frame
		var ep := Data.planet_pos(earth)
		var dir := Vector3(0, 0, 1).rotated(Vector3.UP, side * TAU / 3.0 + 0.3)
		main.ship.position = ep + dir * (Data.planet_radius(earth) + 1400.0)
		main.ship.position.y = 0.0
		main.set_route(earth, Vector3.INF, [] as Array[Dictionary])
		main.traffic._flown = 1000.0 # the pause after the last encounter already over
		main.traffic._met_day = -1000.0
		var hails := 0
		var was_popup := false
		var t := 0
		while t < 60 * 150:
			await process_frame
			t += 1
			var pop: bool = main.state == Main.S.POPUP
			if pop and not was_popup:
				hails += 1
				var d: float = main.ship.position.distance_to(ep) - Data.planet_radius(earth)
				print("HAIL side %d t=%.1f s, %.0f m from Earth's surface, pirates %d" % [side, t / 60.0, d, main.pirates.size()])
			was_popup = pop
			if main.state == Main.S.PORT:
				break
		print("FLIGHT side %d: %d encounters, %s after %.1f s" % [side, hails, "docked" if main.state == Main.S.PORT else "not docked", t / 60.0])
		worst = maxi(worst, hails)
	# on purpose: flown up to a lane trader in open space, it should hail (once)
	if main.state == Main.S.PORT:
		main.undock()
		for i in 10:
			await process_frame
	main.bot = false
	var near_hails := 0
	var lanes: Lanes = main.lanes
	for g in lanes.groups:
		# a run trader (only they hail: plain lane traders are lights that never do), out flying, not met yet
		if g["kind"] != "trader" or not g.has("lt") or g.get("away", false) or g.get("met", false) \
				or g["members"][0].get("efwd") != null:
			continue
		var p: Vector3 = g["p"] # (a far group's members are not placed: their pos is stale)
		var clear := true
		for i in Data.PLANETS.size():
			if p.distance_to(Data.planet_pos(i)) < Data.planet_radius(i) + 400.0:
				clear = false
		for gt in main.gates.gates: # (a gate would carry the ship away)
			if p.distance_to(gt["pos"]) < 600.0:
				clear = false
		for o in lanes.outposts:
			if String(o["kind"]) in ["station", "waystation"] and p.distance_to(o["pos"]) < 300.0:
				clear = false
		for gt in main.gates.gates: # (a gate would carry the ship away)
			if p.distance_to(gt["pos"]) < 600.0:
				clear = false
		for o in lanes.outposts:
			if String(o["kind"]) in ["station", "waystation"] and p.distance_to(o["pos"]) < 300.0:
				clear = false
		if not clear:
			continue
		main.traffic._flown = 1000.0
		main.traffic._met_day = -1000.0
		var was_popup := false
		for t in 60 * 8:
			var q: Vector3 = g["members"][0]["pos"] if g["near"] else g["p"]
			# kept 25 m behind it, nose on it: flown up to on purpose
			var way: Vector3 = g["members"][0].get("fwd", Vector3.FORWARD)
			main.ship.position = q - way.normalized() * 25.0
			main.ship.position.y = 0.0
			var to: Vector3 = q - main.ship.position
			main.ship.heading = atan2(-to.x, -to.z)
			main.ship.rotation.y = main.ship.heading
			main.ship.speed = 5.0
			await process_frame
			var pop: bool = main.state == Main.S.POPUP
			if pop and not was_popup:
				near_hails += 1
			was_popup = pop
		break
	print("ON PURPOSE: %d hail(s) flying up to a trader in open space (want 1)" % near_hails)
	print("HAIL_CHECK worst %d %s" % [worst, "ok" if worst <= 1 and near_hails == 1 else "FAIL"])
	quit()
