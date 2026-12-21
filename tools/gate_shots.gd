extends SceneTree
## A Wheel gate fly-through (scripts/gates.gd): the ship starts off the first gate's mouth, a little off the axis
## and turned a little (the aim assist should line it up), flies in, through the portal and out of the partner's far
## end, then turns round to look back at the mouth it came out of. Stills, the GPU time with the portal drawn and
## without (same view), and a line when the ship and the camera each go across.
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 430x900 -s res://tools/gate_shots.gd -- --out=<dir>

var out := "user://gate_shots"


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


## Mean GPU ms of the window (and of the portal's own viewport) over n frames.
func _gpu(main, n: int) -> Vector2:
	var rid := root.get_viewport_rid()
	var prid: RID = main.gates._vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	RenderingServer.viewport_set_measure_render_time(prid, true)
	var t := Vector2.ZERO
	for i in n:
		await process_frame
		t += Vector2(RenderingServer.viewport_get_measured_render_time_gpu(rid),
			RenderingServer.viewport_get_measured_render_time_gpu(prid))
	return t / n


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	var gates: Gates = main.gates
	for gi in gates.gates.size():
		print("GATE ", gi, " at ", gates.gates[gi]["pos"], " to ", gates.gates[gi]["to"], " leads to ", Data.system_name(gates.gates[gi]["sys"]))
	var g: Dictionary = gates.gates[0]
	var ax: Vector3 = -(g["axis"] as Vector3) # flying in from the open side, back toward the system
	var side := Vector3(-ax.z, 0.0, ax.x)
	print("GATES ", gates.gates.size(), " first at ", g["pos"], " leads to ", Data.system_name(g["sys"]),
		" partner at ", gates.gates[g["to"]]["pos"])
	var start: Vector3 = g["pos"] - ax * (Gates.HALF + 420.0) + side * 22.0
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = start
	var f := ax.rotated(Vector3.UP, deg_to_rad(6.0))
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed
	main.hud.lever.set_lever(1.0)
	main.course = -1
	main._follow_cam(1.0, true)
	main.galaxy.calm()
	var day0: float = main.run.day
	var shot_at := {"approach": 260.0, "mouth": 120.0, "plane": 18.0}
	var crossed := false
	var cam_crossed := false
	var last_ship: Vector3 = main.ship.position
	var last_cam: Vector3 = main.cam.position
	for i in 900:
		await process_frame
		var s: Vector3 = main.ship.position
		if i % 60 == 0:
			print("F ", i, " pos ", s, " to_mid ", -(s - (g["pos"] as Vector3)).dot(ax), " speed ", main.ship.speed, " state ", main.state)
		if s.distance_to(last_ship) > 500.0 and not crossed:
			crossed = true
			print("SHIP ACROSS frame ", i, " lateral off axis ", snappedf(((last_ship - g["pos"]) - ax * (last_ship - g["pos"]).dot(ax)).length(), 0.1),
				" days +", snappedf(main.run.day - day0, 0.01))
		if main.cam.position.distance_to(last_cam) > 500.0 and not cam_crossed:
			cam_crossed = true
			print("CAMERA ACROSS frame ", i)
			await _shot("after")
		last_ship = s
		last_cam = main.cam.position
		if not crossed:
			var to_mid := -(s - (g["pos"] as Vector3)).dot(ax)
			for k in shot_at.keys():
				if to_mid < shot_at[k]:
					if k == "approach":
						var on: Vector2 = await _gpu(main, 30)
						var keep: float = gates.portal_range
						gates.portal_range = -1000.0
						var off: Vector2 = await _gpu(main, 30)
						gates.portal_range = keep
						print("GPU ms with portal ", snappedf(on.x, 0.01), " (+ its view ", snappedf(on.y, 0.01), "), without ",
							snappedf(off.x, 0.01), "  portal size ", gates._vp.size)
					await _shot(k)
					gates._vp.get_texture().get_image().save_png("%s/portal_view_%s.png" % [out, k])
					shot_at.erase(k)
					break
		if cam_crossed and i > 0:
			break
	for i in 120:
		await process_frame
	await _shot("out")
	# turn round to look back at the mouth it came out of
	main.hud.lever.set_lever(0.25)
	for i in 70:
		main.hud.stick.value.x = 1.0
		await process_frame
	main.hud.stick.value.x = 0.0
	for i in 40:
		await process_frame
	await _shot("back")
	print("LIVE ", gates.live, " cam_shift ", gates.cam_shift)
	quit()
