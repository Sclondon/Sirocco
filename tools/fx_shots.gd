extends SceneTree
## Pictures of the ship effects at the window's size: engine glow in flight, a laser fight, the fold drive
## (charging, folding, dropping out). With --gif, also saves frames of a few seconds of the fold (join with ffmpeg).
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/fx_shots.gd -- --out=<dir> [--gif] [--hull=N]

var out := "user://fx_shots"
var gif := false
var hull := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--gif":
			gif = true
		elif a.begins_with("--hull="):
			hull = int(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	img.save_png("%s/%dx%d_%s.png" % [out, s.x, s.y, name])
	print("SHOT ", name)


func _place(main, pos: Vector3, toward: Vector3) -> void:
	var to: Vector3 = toward - pos
	main.orbit_planet = -1 # out in open space, off any planet's sphere
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = pos
	main.ship.heading = atan2(-to.x, -to.z)
	main.ship.rotation.y = main.ship.heading
	main._follow_cam(1.0, true)


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	if hull > 0:
		main.run.gold += main.run.hull_cost(hull)
		main.buy_hull(hull)
	main.undock()
	main.hud.lever.set_lever(1.0)
	# inside the home system: the drive starts anyway (no rules), and a second tap drops out
	await _frames(2)
	main.fold.toggle()
	await _frames(2)
	var m1: int = main.fold.mode
	main.fold.toggle()
	print("inside a system: started mode=%d, after a second tap mode=%d" % [m1, main.fold.mode])
	# open space between the home system and Haboob, pointed at Haboob, course to Kesh
	var start := Vector3(-520, 0, 830)
	main.course = 2
	_place(main, start, Data.planet_pos(2))
	main.traffic.enabled = false
	main.traffic.clear()
	await _frames(60)
	await _shot("engines")
	# a laser fight: one pirate close ahead
	main.dev_encounter(0)
	await _frames(2)
	main.hud.popup.choose(1)
	for p in main.pirates:
		p.position = main.ship.position + main.ship.forward() * 85.0 + main.ship.right() * 6.0
		p.heading = main.ship.heading + PI
		p.cooldown = 0.0
		p.hp = 9999.0
	main.hud.fire_btn.held = true
	for k in 12:
		await _frames(3)
		print("bolts ", main.bullets.size())
		await _shot("fight_%02d" % k)
	main.hud.fire_btn.held = false
	for p in main.pirates:
		p.queue_free()
	main.pirates.clear()
	main.traffic.enabled = false
	await _frames(20)
	_place(main, start, Data.planet_pos(2))
	main.ship.speed = main.ship.max_speed
	await _frames(10)
	print("fold available=", main.fold.available())
	main.fold.toggle()
	await _frames(int(main.fold.charge_time * 30.0 * 0.7))
	await _shot("fold_charge")
	var day0: float = main.run.day
	var t0: Vector3 = main.ship.position
	if gif:
		for i in 90:
			await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			img.resize(img.get_width() / 2, img.get_height() / 2)
			img.save_png("%s/gif_%03d.png" % [out, i])
			await process_frame
	else:
		await _frames(20)
		await _shot("fold_a")
		print("wake trail %d places, galaxy top %.1f" % [main.galaxy._trail.size(), main.galaxy.global_position.y])
		await _frames(25)
		await _shot("fold_b")
	var waited := 0
	while main.fold.mode != 0 and waited < 600:
		await process_frame
		waited += 1
	print("fold done after %d more frames: moved %.0f, days %.2f, now %.0f from Haboob, state %d" % [waited,
		t0.distance_to(main.ship.position), main.run.day - day0, main.ship.position.distance_to(Data.system_pos(1)), main.state])
	await _frames(8)
	await _shot("fold_drop")
	# no course, pointed straight at a planet: it must drop out short of it
	main.course = -1
	var kp: Vector3 = Data.planet_pos(4)
	var out_dir: Vector3 = (kp - Data.system_pos(int(Data.PLANETS[4]["system"]))).normalized()
	_place(main, kp + Vector3(-out_dir.z, 0.0, out_dir.x) * 900.0, kp)
	main.traffic.enabled = false
	main.fold.toggle()
	var w2 := 0
	while (main.fold.mode != 0 or w2 < 5) and w2 < 900:
		await process_frame
		w2 += 1
	await _frames(30)
	print("planet ahead: dropped out, %.0f from the surface of %s" % [main.ship.position.distance_to(kp) - Data.planet_radius(4), Data.planet_name(4)])
	await _shot("fold_short")
	await _frames(40)
	await _shot("fold_after")
	quit()
