extends SceneTree
## The event box's second pass (speaker on top, rune typing, choices coming in): stills of one pirate box as it runs
## (half opened, mid typing with runes, text done, choices coming in, all in) and a trader's; `--clip` saves every
## frame of a pirate box's whole opening (run with --fixed-fps 30 for true speed).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 --fixed-fps 30 -s res://tools/holo_talk_v2.gd -- --out=<dir> [--clip]

var out := "user://holo_talk_v2"
var clip := false
var main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--clip":
			clip = true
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


func _until(f: Callable, cap := 300) -> void:
	for i in cap:
		if f.call():
			return
		await process_frame


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	await _frames(200)
	await _fly()
	var tb: TalkBox
	if clip:
		main.meet_pirates([])
		tb = main.talk
		for i in 120:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/f%03d.png" % [out, i])
		print("CLIP done")
		quit()
		return
	main.meet_pirates([])
	tb = main.talk
	await _until(func() -> bool: return tb._k >= 0.5)
	tb._dir = 0
	tb._k = 0.55
	tb._pose()
	await _frames(2)
	await _shot("1_half")
	tb._dir = 1
	await _until(func() -> bool: return tb._text.shown >= 34.0)
	await _shot("2_typing")
	await _until(func() -> bool: return tb._opt_t >= 0.0)
	await _shot("3_done")
	await _until(func() -> bool: return tb._opt_t >= 0.16)
	await _shot("4_coming")
	await _until(func() -> bool: return tb._opt_t >= 0.8)
	await _shot("5_all")
	print("BEAM ", tb._beam.get_parent().name, " vis ", tb._beam.is_visible_in_tree(), " rect ", tb._beam.get_global_rect(), " radar ", tb.radar(), " idx ", tb._beam.get_index(), " z ", tb._beam.z_index)
	if "--plainbeam" in OS.get_cmdline_user_args():
		tb._beam.material = null
		await _frames(2)
		await _shot("plainbeam")
	print("BOX frame ", tb._frame.get_global_rect(), " stage ", tb.stage.get_global_rect(), " screen ", tb.size)
	tb.choose(1, true)
	await _fly()
	main.run.cargo[2] = 5
	var t := Node3D.new()
	main.add_child(t)
	t.position = main.ship.position + main.ship.forward() * 120.0
	main.meet_trader(t)
	await _frames(1)
	tb.finish_text()
	await _until(func() -> bool: return tb._opt_t >= 0.8)
	await _shot("6_trader")
	quit()
