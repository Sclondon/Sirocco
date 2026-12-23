extends SceneTree
## The shield band in the whole screen: over a bright planet (in orbit after undocking) and over black space, full.
## --clip: frames every 2nd frame of 3.5 s at rest over space, then a hit and 1 s after (out/clip/%04d).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 -s res://tools/band_screen.gd -- --out=<dir> [--clip]

var out := "user://band_screen"
var main: Main
var c: Console
var clip := false
var _n := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--clip":
			clip = true
	DirAccess.make_dir_recursive_absolute(out + "/clip")
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _calm() -> void:
	if "offer" in main.run:
		main.run.set("offer", {})
	var tb = main._talk()
	if tb != null and tb.is_open():
		tb.choose(1, true)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _hold(level: float, n: int) -> void:
	c.band.force = level
	for i in n:
		await process_frame
		if _n % 2 == 0:
			await _shot("clip/%04d" % (_n / 2))
		_n += 1


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	main.traffic.enabled = false
	await _frames(5)
	main.undock()
	for i in 3:
		await _frames(40)
		_calm()
	await _frames(150)
	c = main.hud.console
	c.band.force = 1.0
	if not clip:
		await _frames(30)
		await _shot("planet")
	main.ship.position = (Data.system_pos(0) + Data.system_pos(1)) * 0.5
	for i in 2:
		await _frames(40)
		_calm()
	await _frames(60)
	if clip:
		await _hold(1.0, 210)
		await _hold(0.62, 60)
		print("CLIP %d frames" % (_n / 2))
	else:
		await _shot("space")
	print("DONE")
	quit()
