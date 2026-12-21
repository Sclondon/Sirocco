extends SceneTree
## The fold's wake in the galaxy soup (scripts/fx/wake.gdshader, Galaxy.stir): a fold of a couple of seconds over
## open space, a drop-out, then the ship turns round to look back along the lane it left as it settles. Stills, and
## with --gif frames for a short GIF (join with ffmpeg; every second frame of 30 fps, half size).
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/wake_shots.gd -- --out=<dir> [--gif]

var out := "user://wake_shots"
var gif := false
var _n := 0
var _frame := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--gif":
			gif = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	img.save_png("%s/%dx%d_%s.png" % [out, s.x, s.y, name])
	print("SHOT ", name)


## One frame; with --gif, every second one is saved.
func _tick() -> void:
	if gif and _frame % 2 == 0:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2)
		img.save_png("%s/gif_%03d.png" % [out, _n])
		_n += 1
	await process_frame
	_frame += 1


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	# open space on the lane from the home system toward Haboob
	var start := Vector3(-700, 0, 700)
	var to: Vector3 = Data.system_pos(1) - start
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
	main.galaxy.calm()
	for i in 20:
		await process_frame
	main.fold.toggle()
	for i in 75:
		await _tick()
		if i == 45:
			await _shot("wake_fold")
	main.fold.toggle() # drop out
	main.hud.lever.set_lever(0.3)
	for i in 12:
		await _tick()
	await _shot("wake_drop")
	# turn round and look back along the lane
	for i in 60:
		main.ship.steer = 1.0
		main.hud.stick.value.x = 1.0
		await _tick()
	main.hud.stick.value.x = 0.0
	for i in 20:
		await _tick()
	await _shot("wake_back")
	for i in 60:
		await _tick()
	await _shot("wake_settled")
	print("gif frames ", _n)
	quit()
