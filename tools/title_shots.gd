extends SceneTree
## The title screen: the time from start to its first picture, a still after it settles, and with --play a short run
## of frames from pressing Play into the game (every 3rd frame saved, for a clip).
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/title_shots.gd -- --out=<dir> [--tag=x] [--play]

var out := "user://title_shots"
var tag := "title"
var play := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--tag="):
			tag = a.substr(6)
		elif a == "--play":
			play = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await RenderingServer.frame_post_draw
	print("FIRST PICTURE ", Time.get_ticks_msec(), " ms since start (scene ", Time.get_ticks_msec() - t0, " ms)")
	for i in 90:
		await process_frame
	await _shot("%s_a" % tag)
	for i in 120:
		await process_frame
	await _shot("%s_b" % tag)
	print("TEXTURE MEM ", snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1), " MB, VIDEO MEM ", snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1), " MB")
	if play:
		var btn: BaseButton = null if main.get("hud") == null else main.hud.find_child("Play", true, false) as BaseButton
		if btn == null:
			print("NO PLAY BUTTON")
			quit(1)
			return
		btn.pressed.emit()
		for i in 90:
			await process_frame
			if i % 3 == 0:
				await _shot("%s_play_%03d" % [tag, i])
		print("AFTER PLAY TEXTURE MEM ", snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1), " MB")
	quit()
