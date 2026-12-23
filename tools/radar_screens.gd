extends SceneTree
## The radar glass's screens (ConsoleScreen: RADAR, DAYS, COURSE, WAR): fake taps on the glass through the cycle, a
## still of each at 3x, five quick taps from DAYS (the dev panel opens), no turn of the page while a box holds the
## game, a fight shows the radar, and in orbit a tap lands (the page stays). Prints SCREEN lines and FAILS n.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/radar_screens.gd -- --out=<dir>

var out := "user://radar_screens"
var main: Main
var c: Console
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _touch(i: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = at * root.get_final_transform().get_scale()
	e.pressed = down
	Input.parse_input_event(e)


func _tap(at: Vector2, wait := 3) -> void:
	_touch(0, at, true)
	await _frames(2)
	_touch(0, at, false)
	await _frames(wait)


func _check(what: String, ok: bool, note := "") -> void:
	print("SCREEN %-16s %s %s" % [what, "ok" if ok else "FAIL", note])
	if not ok:
		fails += 1


# Closes whatever box the run's start opened (an offer, a talk).
func _calm() -> void:
	if "offer" in main.run:
		main.run.set("offer", {})
	var tb = main._talk()
	if tb != null and tb.is_open():
		tb.choose(1, true)


# The glass and its collar, three times larger.
func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var k := root.get_final_transform().get_scale().x
	var r := c.glass_radius() * k * 1.35
	var at := c.glass_centre() * k
	var box := Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0).intersection(Rect2(Vector2.ZERO, img.get_size()))
	var crop := img.get_region(Rect2i(box))
	crop.resize(int(box.size.x) * 3, int(box.size.y) * 3, Image.INTERPOLATE_NEAREST)
	var s := DisplayServer.window_get_size()
	crop.save_png("%s/%dx%d_%s.png" % [out, s.x, s.y, name])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	main.traffic.enabled = false
	await _frames(5)
	main.undock()
	await _frames(150)
	c = main.hud.console
	main.ship.position = (Data.system_pos(0) + Data.system_pos(1)) * 0.5 # (open space: nothing to meet)
	main.run.day = 37.4
	for i in 3:
		_calm()
		await _frames(20)
	var g := c.glass_centre()
	var names := ["radar", "days", "course", "war"]
	_check("starts on radar", c.screen.page == ConsoleScreen.RADAR)
	print("SCREEN state %s fight %s projecting %s hailing %s mods %d glass %s r %.0f" % [main.state, c.screen.fight,
		c.projecting(), c.screen.hailing, c.screen._mod_at.size(), g, c.glass_radius()])
	await _shot("radar")
	for k in 4:
		await _tap(g, 45) # (past TAP_QUICK, so no run of quick taps)
		var want := (k + 1) % 4
		_check("tap -> " + names[want], c.screen.page == want, "page %d" % c.screen.page)
		if want != 0:
			await _frames(20)
			await _shot(names[want])
	# a course set: the course screen points at it
	main.set_course(Data.markets()[3])
	c.screen.page = ConsoleScreen.COURSE
	await _frames(30)
	await _shot("course_set")
	# five quick taps from DAYS: the dev panel
	c.screen.page = ConsoleScreen.DAYS
	await _frames(45)
	var was: bool = main.hud.dev != null and main.hud.dev.visible
	for i in 5:
		await _tap(g, 2)
	await _frames(5)
	_check("five taps: dev", main.hud.dev != null and main.hud.dev.visible != was and c.screen.page == ConsoleScreen.DAYS)
	main.hud.dev.toggle()
	await _frames(45)
	# a box holds the game: no turn
	c.screen.page = ConsoleScreen.WAR
	main.state = Main.S.POPUP
	await _tap(g, 45)
	_check("box: no turn", c.screen.page == ConsoleScreen.WAR)
	main.state = Main.S.FLY
	# a hail on the glass: its plates answer, the page stays
	c.screen.hail("trader", Color(1.0, 0.75, 0.35), [["coin", "120"]], [{"icon": "cross", "do": func() -> void: pass}])
	await _frames(5)
	await _tap(g + Vector2(0, -c.glass_radius() * 0.6), 45)
	_check("hail: no turn", c.screen.page == ConsoleScreen.WAR)
	c.screen.choose(0)
	# a fight: the radar shows, taps don't turn
	c.screen.fight = true
	_check("fight: radar", c.screen.shown_page() == ConsoleScreen.RADAR)
	_check("fight: no turn", not c.screen.tap())
	c.screen.fight = false
	_check("after fight", c.screen.shown_page() == ConsoleScreen.WAR)
	# a derelict made ahead (the dev spawn): its mark on the radar
	var wr = main.lanes.piracy.wrecks if main.lanes.piracy != null and "wrecks" in main.lanes.piracy else null
	if wr != null:
		wr.dev_spawn(220.0, 0, 60.0)
		c.screen.page = ConsoleScreen.RADAR
		await _frames(40)
		_check("derelict near", wr.nearby().size() > 0)
		await _shot("derelict")
		c.screen.page = ConsoleScreen.WAR
		await _frames(30)
	# in orbit: the glass is the land button, a tap lands and the page stays
	var p: int = Data.markets()[0]
	var pc: Vector3 = Data.planet_pos(p)
	var dir: Vector3 = main.ship.position - pc
	dir.y = 0.0
	dir = dir.normalized()
	main.ship.position = pc + dir * (Data.planet_radius(p) + main.orbit_reach + 60.0)
	main.ship.heading = atan2(dir.x, dir.z)
	main.ship.speed = 0.0
	c.stick.value = Vector2(0, 1)
	var n := 0
	while not c.dock_on and n < 600:
		n += 1
		await process_frame
	c.stick.value = Vector2.ZERO
	await _frames(120)
	await _tap(c.glass_centre(), 10)
	_check("orbit: lands", main.state != Main.S.FLY or main.docked_at >= 0, "state %s" % main.state)
	_check("orbit: page kept", c.screen.page == ConsoleScreen.WAR)
	print("FAILS %d" % fails)
	print("DONE")
	quit()
