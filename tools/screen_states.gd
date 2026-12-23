extends SceneTree
## The radar glass against odd real states (a158's black glass, 2026-12-23): every page drawn under each state, then
## the log is read for SCRIPT ERRORs (run it with the window: the glass's picture is drawn only with a renderer).
## Prints STATE lines and the glass's land key in orbit; errors show in the log between them.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/screen_states.gd

var main


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _pages(name: String) -> void:
	var scr: ConsoleScreen = main.hud.console.screen
	for p in ConsoleScreen.PAGES:
		scr.page = p
		await _frames(4)
	scr.page = ConsoleScreen.RADAR
	await _frames(2)
	await RenderingServer.frame_post_draw
	scr.get_texture().get_image().save_png("user://screen_states_%s.png" % name.replace(" ", "_").left(24))
	print("STATE %s done (dock_on %s)" % [name, str(main.hud.console.dock_on)])


func _run() -> void:
	create_timer(150.0).timeout.connect(func() -> void:
		print("STATES timed out")
		quit(1))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	await _frames(30)
	var run = main.run
	await _pages("plain")
	run.hand.clear()
	run.hand_from.clear()
	await _pages("empty hand")
	main.set_course(3)
	await _pages("course to a planet")
	main.course = Data.PLANETS.size() + 2 # (an id past the planets: a station's port, say)
	await _pages("course id past the planets")
	main.course = -1
	main.course_goal = main.ship.position + Vector3(900, 0, -400)
	await _pages("course to a point")
	main.course_goal = Vector3.INF
	var pz = main.lanes.piracy
	var gone := Node3D.new()
	root.add_child(gone)
	gone.free()
	pz.stolen = {"ship": gone, "from": main.ship.position, "to": main.ship.position + Vector3(500, 0, 0), "day": run.day,
		"book": -99, "until": run.day + 4.0}
	await _pages("stolen by a freed ship")
	pz.stolen = {}
	for g: Dictionary in main.lanes.groups:
		if String(g["kind"]) == "patrol":
			var keep: Array = g["members"]
			g["members"] = []
			await _pages("patrol with no members")
			g["members"] = keep
			break
	main.ship.position = Vector3(0, 0, 60000)
	await _pages("no system near")
	run.day = float(RunState.days_total) + 40.0
	await _pages("day past the end")
	run.day = 20.0
	# in orbit over the home port: the land key must show
	var home: int = run.home
	var pp: Vector3 = Data.planet_pos(home)
	main.ship.position = pp + Vector3(Data.planet_radius(home) + 12.0, 0, 0)
	main.ship.speed = 0.0
	await _frames(120)
	await _pages("orbit at home (body %d)" % main.orbit_body)
	quit()
