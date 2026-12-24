extends SceneTree
## A ship with moving parts (scripts/ship_rig.gd; --hull=Lancer, the Drifter without): run it again with `--old-ships`
## for the model it replaced. Stills in the chase camera at true size and in the ship viewer; `--clip=turn|fold|dash|bay|land` saves every
## frame of a few seconds (with --fixed-fps 30), `--near` from a camera close behind the ship instead of the game's.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 [--fixed-fps 30] -s res://tools/rig_shots.gd -- --out=<dir> [--hull=Name] [--old-ships] [--clip=turn] [--near]

var out := "user://rig_shots"
var clip := ""
var hull := "Drifter"
var near := false
var main: Main
var n := 0
var eye: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--clip="):
			clip = a.substr(7)
		elif a.begins_with("--hull="):
			hull = a.substr(7)
		elif a == "--near":
			near = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _save(path: String) -> void:
	if near and eye == null:
		_look()
		RenderingServer.frame_pre_draw.connect(_look) # (after everything has moved, or it trails a frame behind)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


## A camera of the tool's own, close behind and above the ship, riding with it.
func _look() -> void:
	if eye == null:
		eye = Camera3D.new()
		root.add_child(eye)
		eye.fov = 38
		eye.far = main.cam.far
		eye.cull_mask = main.cam.cull_mask
		main.hud.visible = false
	# the wake and its lens are made for the chase camera: out of this one
	main.galaxy._ribbon.position.y = -90000.0
	main.galaxy.lens._layer.visible = false
	main.lanes.tow.visible = false # (the towed cards cross in front of it)
	# (landing, the ship rolls over inside its node: ride with the model itself)
	var b := (main.ship.global_transform if clip != "land" else main.ship.model.global_transform).orthonormalized()
	var k := main.ship.model.scale.x * float(Data.HULLS[main.run.kind]["size"]) / 6.0 # (framed for the Drifter's 6 m)
	eye.near = 0.05 * k
	var at: Vector3 = {"land": Vector3(5.6, -1.6, 8.0), "fold": Vector3(7.8, 3.4, 3.4), "bay": Vector3(6.4, -0.6, 7.0)}.get(clip, Vector3(3.4, 4.6, 8.6))
	eye.global_position = b * (at * k)
	eye.look_at(b * (Vector3(0, -0.1, 0.4) * k), b.basis.y)
	eye.force_update_transform()
	eye.make_current()


func _place(p: Vector3, f: Vector3, speed := 0.6) -> void:
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = p
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed * speed
	main.hud.lever.set_lever(speed)
	main._follow_cam(1.0, true)


## The stick held over (and ahead), as a thumb would.
func _stick(x: float) -> void:
	main.hud.stick.value = Vector2(x * 0.8, 0.6)


func _film(secs: float) -> void:
	for i in int(secs * 30.0):
		await process_frame
		await _save("%s/f%04d.png" % [out, n])
		n += 1


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.run.kind = Data.hull_index(hull)
	main.refit_ship()
	main.undock()
	main.traffic.enabled = false
	await _frames(110)
	print("HALF ", main.ship_half(), " rig ", main.ship.model.has_node("Rig"))
	var home := Data.planet_system(main.run.port if main.run.get("port") != null else 0)
	var sp := Data.system_pos(maxi(home, 0))
	var away := Vector3(1, 0, 0.4).normalized()
	_place(sp + away * 900.0, away, 0.9)
	await _frames(60)
	match clip:
		"":
			await _stills()
		"turn":
			for st in [[1.0, 1.1], [-1.0, 1.7], [0.0, 0.8]]:
				_stick(st[0])
				await _film(st[1])
		"fold":
			await _film(0.4)
			main.fold.toggle()
			await _film(2.2)
			main.fold.stop()
			await _film(1.6)
		"dash":
			await _film(0.3)
			main.dash.go(Vector2(1, 0))
			await _film(1.1)
			main.dash.go(Vector2(-1, 0))
			await _film(1.2)
		"bay":
			await _film(0.3)
			main.run.wing = Data.hull_bay(main.run.kind)
			main.wing.launch()
			await _film(1.8)
			main.wing.recall()
			await _film(2.2)
		"fire":
			main.hud.fire_btn.held = true
			await _film(1.6)
			main.hud.fire_btn.held = false
			await _film(0.7)
		"land":
			var p := 0
			main.ship.position = Data.planet_pos(p) + Vector3(0, 0, 1) * (Data.planet_radius(p) + 30.0)
			main.near_planet = p
			main._into_orbit(p)
			await _frames(90)
			main._start_land(p, 1)
			await _film(main.land_time * 0.95)
	print("CLIP ", clip, " ", n, " frames")
	quit()


func _stills() -> void:
	await _save(out + "/chase.png")
	_stick(-1.0)
	await _frames(25)
	await _save(out + "/chase_turn.png")
	_stick(0.0)
	await _frames(40)
	print("DRAWS ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		" tex ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
		" buf ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0)
	main.hud.open_viewer()
	await _frames(40)
	await _save(out + "/viewer.png")
	for y in [["back", PI], ["side", PI / 2.0], ["front", 0.35]]:
		main.hud.viewer._want_yaw = y[1]
		main.hud.viewer._want_pitch = -0.3
		await _frames(30)
		await _save(out + "/viewer_%s.png" % y[0])
	main.hud.viewer.close()
