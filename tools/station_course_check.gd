extends SceneTree
## A course to a station port (an id past the planets: c9b1ac9 made stations ports, the chart's station card sets a
## course to one) through a normal flight: cruise up to a capital's station and a waystation, fold, dock, undock,
## robbed and towed with the course still set, the Course page with no course. Run with the window (the glass and the
## markers draw only with a renderer) and read the log: every SCRIPT ERROR is a reader that takes a port id for a
## planet. Prints PHASE lines.
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 390x844 -s res://tools/station_course_check.gd

var main


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _phase(s: String) -> void:
	print("PHASE ", s)


## Fly at the station for n frames (heading kept on it), answering any box with its first choice.
func _fly_at(p: int, n: int) -> void:
	for f in n:
		if main.state == Main.S.POPUP and main.talk != null and main.talk.is_open():
			main.talk.choose(0, true)
		if main.state == Main.S.FLY and not main.ship.sphere:
			var d: Vector3 = Data.planet_pos(p) - main.ship.position
			d.y = 0.0
			if d.length() > 1.0:
				main.ship.heading = atan2(-d.x, -d.z)
				main.ship.rotation.y = main.ship.heading
			main.hud.lever.set_lever(0.9)
		await process_frame


func _visit(p: int, label: String) -> void:
	var st: Dictionary = Data.station(p)
	_phase("%s %s (%s, id %d)" % [label, Data.planet_name(p), String(st["kind"]), p])
	# 1500 out, a course to it as the chart's station card sets it
	var at: Vector3 = Data.planet_pos(p)
	var out := Vector3(1, 0, 0.3).normalized()
	main.ship.position = at + out * 1500.0
	main.ship.speed = 0.0
	main.set_route(p, at, [] as Array[Dictionary])
	await _frames(5)
	main.hud.console.screen.page = ConsoleScreen.COURSE
	await _fly_at(p, 120)
	main.hud.console.screen.page = ConsoleScreen.RADAR
	_phase("fold toward it")
	if main.fold != null and not main.fold.busy():
		main.fold.toggle()
	await _fly_at(p, 90)
	if main.fold != null and main.fold.busy():
		main.fold.toggle()
	await _fly_at(p, 300)
	# then put by its rim, as after the rest of the approach
	main.hud.lever.set_lever(0.0)
	main.ship.speed = 0.0
	main.ship.position = at + out * (float(st["rim"]) + 40.0)
	main.ship.heading = atan2(out.x, out.z)
	main.ship.rotation.y = main.ship.heading
	await _frames(30)
	_phase("near: %.0f from its rim, near_planet %d" % [main.ship.position.distance_to(at) - float(st["rim"]), main.near_planet])
	main.dock_near()
	for f in 400:
		await process_frame
		if main.state == Main.S.PORT:
			break
	_phase("docked state %d" % main.state)
	await _frames(30)
	main.undock()
	await _frames(240)
	_phase("left")


func _run() -> void:
	create_timer(240.0).timeout.connect(func() -> void:
		print("PHASE timed out")
		quit(1))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	await _frames(30)
	var cap := -1
	var way := -1
	for p in Data.stations():
		var k := String(Data.station(p)["kind"])
		if k == "station" and cap < 0:
			cap = p
		elif k == "waystation" and way < 0:
			way = p
	await _visit(cap, "capital station")
	await _visit(way, "waystation")
	# robbed and towed with a course to a station still set
	_phase("robbed with a station course")
	main.set_route(cap, Data.planet_pos(cap), [] as Array[Dictionary])
	main._wrecked()
	await _frames(40)
	if main.talk != null and main.talk.is_open():
		main.talk.choose(0, true)
	await _frames(240)
	_phase("towed: state %d" % main.state)
	if main.state == Main.S.PORT:
		main.undock()
	await _frames(120)
	# no course: the Course page names the nearest port (a station when it is nearest)
	_phase("no course, by a station")
	main.course = -1
	main.course_goal = Vector3.INF
	main.course_via.clear()
	main.ship.position = Data.planet_pos(cap) + Vector3(0, 0, float(Data.station(cap)["rim"]) + 80.0)
	main.hud.console.screen.page = ConsoleScreen.COURSE
	await _frames(90)
	print("PHASE nearest port %d (station %s)" % [main.nearest_port(), str(Data.is_station(main.nearest_port()))])
	main.hud.console.screen.page = ConsoleScreen.RADAR
	await _frames(10)
	_phase("done")
	quit()
