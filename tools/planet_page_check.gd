extends SceneTree
## The lore page: every world has a text and it fits the screen, a real tap on a planet on the chart opens it, the
## cross brings the chart back running, and its key sets the course. Stills of --only=<names> (default a few) in --out.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/planet_page_check.gd -- --out=<dir> [--only=Ochre,Saturn]

var out := "user://planet_page"
var only: Array[String] = ["Ochre", "Saturn", "Callisto", "Regalia"]
var main: Main
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only.assign(a.substr(7).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ok(what: String, good: bool) -> void:
	print("%s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		fails += 1


func _tap(at: Vector2) -> void: # (in the canvas's units, sent as the window's pixels)
	var p := root.get_final_transform() * at
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = p
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(3)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var s := DisplayServer.window_get_size()
	var path := "%s/%dx%d_%s.png" % [out, s.x, s.y, name]
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(40)
	main.start_run()
	main.traffic.enabled = false
	await _frames(150)
	main.undock()
	await _frames(150)
	main.open_map()
	await _frames(120)
	var map: MapUI = main.hud.map
	for i in Data.PLANETS.size():
		if Lore.of(i) == "":
			_ok("%s has lore" % Data.planet_name(i), false)
	_ok("no lore for a world that is not there", Lore.TEXT.size() == Data.PLANETS.size())
	# a real tap on a planet, zoomed into the home system
	var home := Data.planet_system(main.docked_at) if main.docked_at >= 0 else maxi(main.active_system, 0)
	map.zoom(home, true)
	await _frames(20)
	var hit := []
	for h: Array in map._hits:
		if String(h[2]["kind"]) == "planet" and Data.planet_system(int(h[2]["i"])) == home:
			hit = h
	_ok("a planet on the chart", not hit.is_empty())
	if not hit.is_empty():
		await _tap(map.get_global_transform_with_canvas() * (hit[0] as Vector2))
		await _frames(20)
		var page: PlanetPage = main.hud.planet_page
		_ok("a tap opens its page", is_instance_valid(page) and page.planet == int(hit[2]["i"]))
		if is_instance_valid(page) and page.worlds.size() > 1: # another world of the system, from the list
			var rows := page._rows()
			var k := 0 if rows[0] != page.planet else 1
			await _tap(page.get_global_transform_with_canvas() * page.spot(page._row_at(k)))
			for n in 240:
				if page.planet == rows[k]:
					break
				await process_frame
			_ok("the list opens another world, picked on the chart", page.planet == rows[k] and int(map.sel["i"]) == rows[k])
		if is_instance_valid(page):
			await _tap(page.get_global_transform_with_canvas() * page.spot(page._close_r.get_center()))
			await _frames(10)
			_ok("the cross closes it, chart back and running", not is_instance_valid(main.hud.planet_page) and map.visible and map.modulate.a > 0.9 and not paused)
	# every page fits
	for i in Data.PLANETS.size():
		var nm := Data.planet_name(i)
		map._pick(map._sel_planet(i), true)
		main.hud.open_planet(i)
		await _frames(6)
		var pg: PlanetPage = main.hud.planet_page
		if pg._r < 200.0 or pg._log.end.y > pg._go_r.position.y or pg._go_r.end.y > pg._page.y or pg._log.position.y < pg._name_y + 90.0 or (not pg._wide and pg._c.y + pg._r + 90.0 > pg._log.position.y):
			_ok("%s fits: world %d, log %s, page %s" % [nm, int(pg._r), pg._log, pg._page], false)
		if nm in only:
			pg.p = 0.45
			await _shot(nm + "_script")
			pg.p = 1.95
			await _shot(nm + "_scan")
			pg.p = 4.5
			await _frames(3)
			await _shot(nm)
		pg.close()
		await _frames(2)
	# the key
	var to := 0 if main.course != 0 else 1
	map._pick(map._sel_planet(to), true)
	main.hud.open_planet(to)
	await _frames(20)
	var pg2: PlanetPage = main.hud.planet_page
	await _tap(pg2.get_global_transform_with_canvas() * pg2.spot(pg2._go_r.get_center()))
	await _frames(120)
	_ok("its key sets the course and leaves the chart", main.course == to and not map.visible and not paused)
	print("PASSED" if fails == 0 else "FAILED %d" % fails)
	quit(fails)
