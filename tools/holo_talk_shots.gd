extends SceneTree
## The event box as a hologram from the radar (TalkBox): stills of a pirate box and a trader hail, four frames of a
## box opening (and one folding away), and frame times with the box open against closed.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/holo_talk_shots.gd -- --out=<dir> [--time]

var out := "user://holo_talk_shots"
var timing := false
var main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--time":
			timing = true
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _fly() -> void:
	if main.state != Main.S.FLY:
		if main.state == Main.S.PORT:
			main.undock()
		else:
			main._resume()
	await _frames(3)
	main.run.gold = 5000


func _settle() -> void:
	main.talk._k = 1.0
	main.talk._dir = 0
	main.talk._pose()
	main.talk._text.visible_characters = -1
	await _frames(40)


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
	print("TIME %s: frame %.2f ms, render cpu %.2f, gpu %.2f (mean of %d)" % [label, wall / n, cpu / n, gpu / n, n])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	await _frames(240)
	if timing:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		await _times("closed")
	# a pirate box
	await _fly()
	main.meet_pirates([])
	await _frames(1)
	await _settle()
	await _shot("pirate")
	if timing:
		await _times("pirate box open")
	main.talk.choose(1, true)
	# a trader's hail
	await _fly()
	main.run.cargo[2] = 5
	var t := Node3D.new()
	main.add_child(t)
	t.position = main.ship.position + main.ship.forward() * 120.0
	main.meet_trader(t)
	await _frames(1)
	await _settle()
	await _shot("trader")
	main.talk.choose(1, true)
	t.queue_free()
	# opening, frozen part way; then folding away
	await _fly()
	main.meet_pirates([])
	await _frames(1)
	var tb: TalkBox = main.talk
	var con = main.hud.console
	print("DESK strip ", con.strip(), " top ", con.top(), " bubble ", con.point("Bubble"), " rim ", con.point("BubbleRim"), " size ", tb.size)
	print("RADAR ", tb.radar()," beam visible ", tb._beam.visible, " frame ", tb._frame.get_global_rect())
	if "--plainbeam" in OS.get_cmdline_user_args():
		tb._beam.material = null
		tb._glow.modulate = Color(1, 0, 1, 1)
	var at := 0
	for k in [0.12, 0.3, 0.55, 0.8]:
		tb._dir = 0
		tb._k = k
		tb._pose()
		await _frames(2)
		await _shot("open_%d" % at)
		at += 1
	tb._k = 1.0
	tb._pose()
	await _frames(5)
	tb.choose(0) # (pay: a reply, then it folds)
	tb._reply_t = 0.0
	await _frames(3)
	tb._dir = 0
	tb._k = 0.45
	tb._pose()
	await _frames(2)
	await _shot("closing")
	tb._dir = -1
	await _frames(30)
	print("BOX open after folding: %s, state %d" % [str(tb.is_open()), main.state])
	quit()
