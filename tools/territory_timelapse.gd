extends SceneTree
## The war as a time-lapse: a real run (no player trading, lane traders on) with the star chart pulled out, one
## frame a day for the whole run. Frames go to --out; make the film with ffmpeg at 10 fps (150 days in 15 s).
##   "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 540x960 -s res://tools/territory_timelapse.gd -- --out=<dir> [--seed=7] [--side=0]

var out := "user://timelapse"
var seed_ := 7
var side := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--seed="):
			seed_ = int(a.substr(7))
		elif a.begins_with("--side="):
			side = int(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	await _frames(5)
	main.open_map()
	for k in ["front", "order", "you", "ships"]: # the war alone: no player's fronts, letters or ship
		main.hud.map.hidden_kinds[k] = true
	await _frames(100) # the swoop up and the opening view
	main.ship.position = Vector3(1e6, 0.0, 1e6) # (the chart always draws "you": parked far off the film)
	var run: RunState = main.run
	run.demands.clear()
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	var lab := Label.new()
	lab.add_theme_font_size_override("font_size", 15)
	lab.add_theme_color_override("font_color", Color(1.0, 0.92, 0.75))
	lab.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	lab.add_theme_constant_override("outline_size", 5)
	lab.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	lab.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	lab.offset_top = -170
	lab.offset_left = 14
	lab.offset_bottom = -12
	layer.add_child(lab)
	var lines: Array = []
	var n := 0
	while not run.over():
		run.advance(1.0)
		run.demands.clear()
		for e: Dictionary in run.war_events:
			var sn := Data.system_name(int(e.s))
			var to := "nobody" if int(e.to) < 0 else String(Data.FACTIONS[int(e.to)].name)
			var fr := "" if int(e.from) < 0 else String(Data.FACTIONS[int(e.from)].name)
			match String(e.kind):
				"move":
					continue
				"taken":
					lines.append("Day %d  %s takes %s%s" % [int(e.day), to, sn, " from " + fr if fr != "" else ""])
				"held":
					lines.append("Day %d  %s holds %s against %s" % [int(e.day), to if int(e.to) >= 0 else sn, sn, fr])
				"broke":
					lines.append("Day %d  %s breaks from %s" % [int(e.day), sn, fr])
		run.war_events.clear()
		run.news.clear()
		while lines.size() > 6:
			lines.pop_front()
		var st := run.standing()
		lab.text = "\n".join(lines) + "\nDay %d   Ossuren %d  Vael %d  Karst %d  Nacre %d" % [int(run.day), st[0], st[1], st[2], st[3]]
		await _frames(3)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/f%04d.png" % [out, n])
		n += 1
	var hold := {}
	for s in run.territory:
		var f := int(run.territory[s].f)
		hold[f] = int(hold.get(f, 0)) + 1
	print("TIMELAPSE frames %d, throne %d, holdings %s" % [n, run.throne(), hold])
	quit()
