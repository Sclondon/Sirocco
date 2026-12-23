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
	await _frames(100) # the swoop up and the opening view
	var run: RunState = main.run
	var n := 0
	while not run.over():
		run.advance(1.0)
		run.news.clear()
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
