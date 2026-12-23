extends SceneTree
## The fold wake as the play camera sees it, at a phone's uneven frame rate: about 24 fps with random hitches. Folds
## straight, then turns hard right while folding (every frame of the turn saved for a clip), then drops out.
## Stills: straight, mid_turn, after_fold. Frames: clip_###.png (half size).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/wake_check.gd -- --out=<dir>

var out := "user://wake_check"
var _n := 0
var turn := "turn_right" # --turn=left|right|none: which way the fold turns before dropping out
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--turn="):
			turn = {"left": "turn_left", "right": "turn_right"}.get(a.substr(7), "")
	DirAccess.make_dir_recursive_absolute(out)
	Engine.max_fps = 24
	_rng.seed = 3
	_run.call_deferred()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


## One frame, now and then a hitch (a slow phone frame); with clip, the frame is saved.
func _tick(clip := false, full := "") -> void:
	if _rng.randf() < 0.1:
		OS.delay_msec(_rng.randi_range(60, 140))
	await process_frame
	if full != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, full])
	if clip:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2)
		img.save_png("%s/clip_%03d.png" % [out, _n])
		_n += 1


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	var start := Vector3(2600, 0, 4600)
	var to := Vector3(1, 0, 0.3)
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = start
	main.ship.heading = atan2(-to.x, -to.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed
	main.hud.lever.set_lever(1.0)
	main.course = -1
	main._follow_cam(1.0, true)
	if "--noribbon" in OS.get_cmdline_user_args():
		main.galaxy._ribbon.layers = 0
	main.galaxy.calm()
	for i in 10:
		await _tick()
	main.fold.toggle()
	for i in 40:
		await _tick(false, "start_%02d" % i if i < 24 else "")
	await _shot("straight")
	if turn != "":
		Input.action_press(turn)
	for i in 70:
		await _tick(true)
		if i == 35:
			await _shot("mid_turn")
	if turn != "":
		Input.action_release(turn)
	for i in 10:
		await _tick(true)
	if main.fold.mode != FoldDrive.F.IDLE:
		main.fold.toggle() # drop out
	for i in 30:
		await _tick(true, "end_%02d" % i)
	await _shot("after_fold")
	print("clip frames ", _n, " fold mode ", main.fold.mode)
	quit()
