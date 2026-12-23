extends SceneTree
## The speaker busts (BustView, shown by the event box on its stage) at phone size: a still of each box, frames of a
## few seconds of it talking as the text types and then the reaction to a choice (for a clip), timings and memory, and
## the bust alone turned to four sides.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 --fixed-fps 30 -s res://tools/bust_shots.gd -- --out=<dir> [--clip] [--only=pirate,karst] [--time] [--turn]

var out := "user://bust_shots"
var clip := false
var timing := false
var turn := false
var only: Array = []
var main
const HOUSE := {"karst": "Karst", "ossuren": "Ossuren"} # the trader busts shown (a v2 bust: ossuren)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--clip":
			clip = true
		elif a == "--time":
			timing = true
		elif a == "--turn":
			turn = true
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String, region := Rect2()) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if region.has_area():
		# (controls are laid out in the window's content units; the picture is in pixels)
		region = (root.get_final_transform() * region).intersection(Rect2(Vector2.ZERO, Vector2(im.get_size())))
		im = im.get_region(Rect2i(region))
	im.save_png("%s/%s.png" % [out, name])


func _times(label: String) -> void:
	var vp: RID = root.get_viewport_rid()
	var n := 0
	var cpu := 0.0
	var gpu := 0.0
	var wall := 0.0
	var last := Time.get_ticks_usec()
	for i in 150:
		await process_frame
		var now := Time.get_ticks_usec()
		if i >= 30:
			wall += (now - last) / 1000.0
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			n += 1
		last = now
	print("TIME %s: frame %.2f ms, render cpu %.2f, gpu %.2f (mean of %d); video memory %.1f MB" % [label, wall / n, cpu / n,
		gpu / n, n, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])


func _open(kind: String) -> void:
	var tb: TalkBox = main._talk()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	if kind == "pirate":
		main.meet_pirates([])
	else:
		var v: String = HOUSE[kind]
		tb.open({"bust": "trader", "voice": v, "color": main._voice_color(v), "name": "Trader", "who": v,
			"text": EncounterLines.line("trader_buys", v, rng, {"q": 4, "good": "Ore", "total": 312}),
			"choices": [{"text": "Sell 4 Ore", "note": "+312", "reply": "Logged.", "do": func(): pass},
				{"text": "Keep it", "reply": "Logged.", "do": func(): pass}]})


func _settle() -> void:
	var tb: TalkBox = main._talk()
	await _frames(1)
	tb._k = 1.0
	tb._dir = 0
	tb._pose()
	if tb.has_method("finish_text"):
		tb.call("finish_text")
	else:
		tb._text.visible_characters = -1
	await _frames(40)


func _region() -> Rect2:
	var tb: TalkBox = main._talk()
	var st: Rect2 = tb.stage.get_global_transform() * Rect2(Vector2.ZERO, tb.stage.size)
	var f: Rect2 = tb._frame.get_global_transform() * Rect2(Vector2.ZERO, tb._frame.size)
	return Rect2(0, maxf(0.0, st.position.y - 6), tb.size.x, f.end.y - st.position.y + 12)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	await _frames(200)
	if timing:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for kind in ["pirate", "karst", "ossuren"]:
		if not only.is_empty() and not kind in only:
			continue
		if main.state != Main.S.FLY:
			main._resume()
		await _frames(3)
		var mem0: float = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
		var t0 := Time.get_ticks_usec()
		await _open(kind)
		print("BUST %s box opened in %.1f ms" % [kind, (Time.get_ticks_usec() - t0) / 1000.0])
		var tb: TalkBox = main._talk()
		var bv = tb._bust_view
		if clip:
			DirAccess.make_dir_recursive_absolute("%s/%s_clip" % [out, kind])
			var reg := Rect2()
			for i in 120:
				await process_frame
				if i == 12:
					reg = _region()
				if i >= 12 and i % 2 == 0:
					await _shot("%s_clip/f%03d" % [kind, (i - 12) / 2], reg)
			tb.choose(0)
			for i in 40:
				await process_frame
				if i % 2 == 0:
					await _shot("%s_clip/f%03d" % [kind, 54 + i / 2], reg)
			tb.choose(0, true)
			await _frames(5)
			if main.state != Main.S.FLY:
				main._resume()
			await _frames(3)
			await _open(kind)
		await _settle()
		print("BUST %s has model %s, view %s, video memory +%.2f MB" % [kind, str(bv != null and bv.has_model()),
			bv.vp.size if bv != null else Vector2i(), (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) - mem0) / 1048576.0])
		await _shot(kind)
		await _shot(kind + "_crop", _region())
		if timing:
			await _times("%s box with bust" % kind)
			bv.visible = false
			await _times("%s box, bust hidden" % kind)
			bv.visible = true
		tb.choose(1, true)
		await _frames(5)
	if turn:
		var top := CanvasLayer.new()
		top.layer = 20
		root.add_child(top)
		var back := ColorRect.new()
		back.color = Color(0.02, 0.03, 0.05)
		back.position = Vector2(0, 200)
		back.size = Vector2(390, 352)
		top.add_child(back)
		var bv := BustView.new()
		bv.position = back.position
		bv.size = back.size
		top.add_child(bv)
		for kind in ["pirate", "karst", "ossuren"]:
			if not only.is_empty() and not kind in only:
				continue
			bv.show_speaker("pirate" if kind == "pirate" else HOUSE[kind], Color(1.0, 0.4, 0.3) if kind == "pirate" else main._voice_color(HOUSE[kind]))
			bv._anim.pause()
			if "--solid" in OS.get_cmdline_user_args(): # (an opaque lit check of the shape and its facing)
				var sm := StandardMaterial3D.new()
				sm.vertex_color_use_as_albedo = true
				for m in bv._model.find_children("*", "MeshInstance3D", true, false):
					m.material_override = sm
				var l := DirectionalLight3D.new()
				l.rotation_degrees = Vector3(-35, -30, 0)
				bv.vp.add_child(l)
			for yaw in [-14.0, 60.0, 180.0, -90.0]:
				bv._model.rotation_degrees.y = yaw
				await _frames(3)
				await _shot("%s_turn_%d" % [kind, int(yaw)], Rect2(back.position, back.size))
			bv.clear()
	quit()
