extends SceneTree
## Downed and towed to a port: stills of the port page (a leftover marker over the planet? the trade screen's fuel
## bubble filled?) and the frame times from "go on" to the port, with the docking call timed on its own. --plain
## docks the ordinary way for the comparison still.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/downed_port_check.gd -- --out=<dir> [--plain]

var out := "user://downed_port_check"
var plain := false
var main: Main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--plain":
			plain = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


## Stamps the start and end of the frame's process step (lowest and highest priority), so a slow frame can be split
## into process and the rest (physics, drawing).
class _Stamp extends Node:
	var at := 0
	func _process(_d: float) -> void:
		at = Time.get_ticks_usec()

var _st0: _Stamp
var _st1: _Stamp
var _marks: Array = []


## A stamp after each child of n (same priority, so in tree order): the stamp named "after_X" ends X's share.
func _mark_tree(n: Node) -> void:
	var kids := n.get_children()
	for c in kids:
		if c is _Stamp:
			continue
		var s := _Stamp.new()
		var sc: Script = c.get_script()
		s.name = "after_%s_%s_%s" % [n.name, c.name, sc.resource_path.get_file().get_basename() if sc != null else c.get_class()]
		n.add_child(s)
		n.move_child(s, c.get_index() + 1)
		_marks.append(s)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_st0 = _Stamp.new()
	_st0.process_priority = -1000000
	root.add_child(_st0)
	_st1 = _Stamp.new()
	_st1.process_priority = 1000000
	root.add_child(_st1)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	await _frames(60)
	main.undock()
	await _frames(240) # (the lift-off, then flying)
	main.ship.position += Vector3(600, 0, 600)
	await _frames(60)
	var near := main.nearest_port()
	var t0 := Time.get_ticks_usec()
	if "--tow" in OS.get_cmdline_user_args(): # the dry tank's tow instead
		main.run.fuel = 0.0
		await _frames(10)
		if main.talk == null or not main.talk.is_open():
			main._offer_tow()
		await _frames(30)
		await _shot("box")
		main.talk.choose(0, true)
	elif plain:
		main.run.hand = [2, 9, 11] # (a changed hand, as a robbery leaves it)
		main._dock(near, false)
		print("GO plain dock %.1f ms" % [(Time.get_ticks_usec() - t0) / 1000.0])
	else:
		# a real robbery: two raiders, the shield gone, the thief takes the hand (Piracy), then the box
		while (main.run.hand as Array).size() < 5:
			main.run.hand.append(4)
		for j in 2:
			var pr := Pirate.new()
			pr.setup(Models.fleet(Data.PIRATE_MODEL))
			pr.position = main.ship.position + main.ship.forward() * 150.0 + main.ship.right() * (j * 2 - 1) * 40.0
			main.add_child(pr)
			main.pirates.append(pr)
		main.dash._hinted = false # (a player who has never dashed: the swipe hint shows in the first fight)
		await _frames(30)
		main.run.shield = 0.0
		main.lanes.piracy.player_downed("pirate")
		for k in 600:
			if main.talk != null and main.talk.is_open():
				break
			await process_frame
		await _frames(40)
		await _shot("box")
		print("GO hand ", main.run.hand, " table ", main.run.table(near))
		if "--warm" in OS.get_cmdline_user_args():
			var w0 := Time.get_ticks_usec()
			for f in DirAccess.get_files_at("res://assets/models/goods"):
				if f.ends_with(".glb"):
					load("res://assets/models/goods/" + f)
			print("GO warm loads %.1f ms" % [(Time.get_ticks_usec() - w0) / 1000.0])
		_mark_tree(main)
		_mark_tree(main.hud)
		t0 = Time.get_ticks_usec()
		main.talk.choose(0, true)
		print("GO first choose %.1f ms (state %d)" % [(Time.get_ticks_usec() - t0) / 1000.0, main.state])
		# the reply line, then the dock: tap through, timing every frame
		var lt := t0
		for k in 60:
			if main.state == Main.S.PORT:
				break
			if main.talk.is_open() and k % 5 == 4:
				var c0 := Time.get_ticks_usec()
				main.talk.choose(0, true)
				print("GO choose %.1f ms (state %d)" % [(Time.get_ticks_usec() - c0) / 1000.0, main.state])
			await process_frame
			var nw := Time.get_ticks_usec()
			print("GO frame %d: %.1f ms state %d" % [k, (nw - lt) / 1000.0, main.state])
			lt = nw
	var worst := 0
	var worst_at := 0
	var last := Time.get_ticks_usec()
	var n := 0
	while Time.get_ticks_usec() - t0 < 4000000:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := now - last
		if dt > worst:
			worst = dt
			worst_at = n
		if dt > 40000 or n < 4:
			print("PORT frame %d: %.0f ms (state %d) process %.1f ms, render cpu %.1f gpu %.1f, objects %d, draws %d, compiles %d" % [n, dt / 1000.0, main.state,
					(_st1.at - _st0.at) / 1000.0, RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()),
					RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()), Performance.get_monitor(Performance.OBJECT_COUNT),
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
					Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)])
		if dt > 40000:
			var prev := _st0.at
			for s: _Stamp in _marks:
				if s.at - prev > 5000:
					print("   slow before %s: %.1f ms" % [s.name, (s.at - prev) / 1000.0])
				prev = maxi(prev, s.at)
			if _st1.at - prev > 5000:
				print("   slow at the end: %.1f ms" % [(_st1.at - prev) / 1000.0])
		last = now
		n += 1
	print("PORT worst frame %.0f ms at frame %d of %d, state %d" % [worst / 1000.0, worst_at, n, main.state])
	var ex: TradeExchange = main.hud.port._exchange
	if ex != null:
		ex.show_sets(false) # (the list of sets opens by itself on the first port)
	await _frames(20)
	if "--settle" in OS.get_cmdline_user_args():
		# (the eased level lands exactly on the level after any frame of 0.2 s or more, as the docking hitch on the web
		# was: the weight is min(1, delta x 5); otherwise it stays a hair under it)
		main.hud.port.bubble._shown = main.hud.port.bubble.level
		await _frames(10)
	print("PORT bubble level %.2f shown %.2f visible %s fuel %.1f/%.1f" % [main.hud.port.bubble.level, main.hud.port.bubble._shown,
			str(main.hud.port.bubble.is_visible_in_tree()), main.run.fuel, main.run.fuel_max()])
	for p in main.gates.ships.size():
		var sh: Dictionary = main.gates.ships[p]
		print("GATES pair %d phase %d dep %.2f until %.2f day %.2f" % [p, int(sh["phase"]), float(sh.get("dep", -1.0)), float(sh.get("until", -1.0)), main.run.day])
	var r0 := Time.get_ticks_usec()
	main.gates._route_round(0, Data.system_pos(0), Data.system_pos(Data.SYSTEMS.size() - 1))
	print("GATES one route_round %.1f ms" % [(Time.get_ticks_usec() - r0) / 1000.0])
	await _shot("port_downed" if not plain else "port_plain")
	quit()
