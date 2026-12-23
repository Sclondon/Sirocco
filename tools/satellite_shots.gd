extends SceneTree
## The new satellites (assets/models/satellites, tools/build_satellites.py) in the game's own light: the three set
## in front of the chase camera by the home capital, at their sizes in play, far and near. Stills only.
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 430x900 -s res://tools/satellite_shots.gd -- --out=<dir>

var out := "user://satellite_shots"
const KINDS := {"survey": 4.5, "relay": 4.0, "beacon": 1.6} # the half widths asked for (Lanes.SAT_R)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	img.save_png("%s/%dx%d_%s.png" % [out, s.x, s.y, name])
	print("SHOT ", name)


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	var st: Dictionary = main.lanes.outposts[0]
	var sp: Vector3 = st["pos"]
	var from := sp + Vector3(260.0, 0.0, 200.0)
	var f := (sp - from).normalized()
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = from
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = 0.0
	main._follow_cam(1.0, true)
	for i in 20:
		await process_frame
	var cam := root.get_viewport().get_camera_3d()
	var nodes := []
	for dist in [70.0, 28.0]:
		for n in nodes:
			n.queue_free()
		nodes.clear()
		var side := cam.global_basis.x
		var fwd := -cam.global_basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var k := 0
		for kind in KINDS:
			var m := (load("res://assets/models/satellites/%s.glb" % kind) as PackedScene).instantiate() as Node3D
			var box := Main._model_box(m)
			m.scale = Vector3.ONE * KINDS[kind] / maxf(maxf(box.size.x, box.size.z) * 0.5, 0.01)
			main.add_child(m)
			m.global_position = cam.global_position + fwd * dist + side * (k - 1) * dist * 0.42 + Vector3.UP * (-dist * 0.12)
			m.look_at(Vector3(cam.global_position.x, m.global_position.y, cam.global_position.z)) # its cameras (-Z) toward the view
			m.rotate_y(0.45)
			nodes.append(m)
			k += 1
		for i in 10:
			await process_frame
		await _shot("sats_%d" % int(dist))
	main.queue_free()
	quit()
