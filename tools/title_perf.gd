extends SceneTree
## What the title costs: the first picture, then frame times, draw calls and memory over 20 s with vsync off, then a run started
## from it (its ships freed, its world's sisters back). Runs on older trees too, for before and after.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 --disable-vsync -s res://tools/title_perf.gd [-- --world=37]


func _initialize() -> void:
	_run()


func _mem() -> String:
	return "texture %.1f MB, video %.1f MB, static %.1f MB" % [Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0]


func _run() -> void:
	var t0 := Time.get_ticks_usec()
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await RenderingServer.frame_post_draw
	print("FIRST PICTURE %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var t = main.title_view
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--world=") and "world" in t:
			t.world = int(a.substr(8))
			t.set_home(t.world)
	var ms: Array[float] = []
	var draws := 0.0
	var last := Time.get_ticks_usec()
	var end := last + 20_000_000
	while last < end:
		await process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		last = now
	var worst := ms.duplicate()
	worst.sort()
	worst.reverse()
	ms.sort()
	print("TITLE over %s: median %.2f ms, 99%% %.2f, longest %s, draws %.0f, %s" % [Data.PLANETS[t.home]["name"], ms[ms.size() / 2],
		ms[int(ms.size() * 0.99)], str(worst.slice(0, 6).map(func(x: float) -> float: return snappedf(x, 0.1))), draws / ms.size(), _mem()])
	main.start_run()
	for i in 240:
		await process_frame
	var s := Data.planet_system(main.run.home)
	var lone := 0
	for i in main.planets.size():
		if Data.planet_system(i) == s and not main.planets[i].visible:
			lone += 1
	print("RUN: ship shown %s, title ships left %s, sisters missing %d, %s" % [main.ship.visible, str(t.ships.get_child_count()) if "ships" in t else "-", lone, _mem()])
	quit()
