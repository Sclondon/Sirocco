extends SceneTree
## Frames of a lane ship landing on a planet and one lifting off (Lanes._entry). Parks the player beside a capital,
## puts a lone trader on a route into it (and later one out of it) and takes a frame every 15 frames, whole screen.
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 390x844 -s res://tools/entry_shots.gd -- --out=<dir>

var main
var out := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	main.start_run()
	main.undock()
	for i in 10:
		await process_frame
	main.leave_orbit()
	for i in 120:
		await process_frame
	main.traffic.enabled = false
	main.traffic.clear()
	var lanes: Lanes = main.lanes
	var cap: int = lanes._capital(Data.planet_system(0))
	var c := Data.planet_pos(cap)
	var big := Data.planet_radius(cap)
	# a lone trader on a route from the capital: one coming in, then one going out
	for leg in ["land", "lift"]:
		var g: Dictionary = {}
		for gg in lanes.groups:
			var r: Dictionary = lanes.routes[gg["route"]]
			if gg["kind"] == "trader" and not r["loop"] and r.has("ends") and cap in r["ends"]:
				g = gg
				break
		if g.is_empty():
			for gg in lanes.groups:
				var r: Dictionary = lanes.routes[gg["route"]]
				var pts: Array[Vector3] = r["pts"]
				if gg["kind"] == "trader" and not r["loop"] and (pts[0].distance_to(c) < 1.0 or pts[pts.size() - 1].distance_to(c) < 1.0):
					g = gg
					break
		var r: Dictionary = lanes.routes[g["route"]]
		var pts: Array[Vector3] = r["pts"]
		var at_end := pts[pts.size() - 1].distance_to(c) < 1.0
		var into := 1.0 if at_end else -1.0 # the way along that goes into the capital
		var edge := (float(r["len"]) - (big + 260.0)) if at_end else big + 260.0 # 260 m out from the surface
		g["d"] = edge if leg == "land" else (float(r["len"]) - big * 0.2 if at_end else big * 0.2)
		g["dir"] = into if leg == "land" else -into
		g["speed"] = 34.0
		var spot: Vector3 = lanes._at(r, edge)[0]
		var side: Vector3 = (spot - c).normalized()
		var tang: Vector3 = Vector3(-side.z, 0, side.x)
		# the player 200 m off to the side of the way in, looking at the planet's edge
		main.ship.position = c + side * (big + 50.0) + tang * 70.0
		var look: Vector3 = c + side * big - main.ship.position
		main.ship.heading = atan2(-look.x, -look.z) + 0.3
		main.ship.rotation.y = main.ship.heading
		main.ship.speed = 0.0
		main.hud.stick.value = Vector2.ZERO
		main._follow_cam(1.0, true)
		var m: Dictionary = g["members"][0]
		if main.ship.model != null:
			main.ship.model.visible = false # (the carrier would hide the view)
		for k in 34:
			for f in 15:
				await process_frame
			main.ship.speed = 0.0
			var to: Vector3 = (m.get("dp", m["pos"]) as Vector3) - main.ship.position
			main.ship.heading = atan2(-to.x, -to.z)
			main.ship.rotation.y = main.ship.heading
			main._follow_cam(1.0, true)
			await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			var dp: Vector3 = m.get("dp", m["pos"])
			var cam := root.get_camera_3d()
			var sp := cam.unproject_position(dp) if not cam.is_position_behind(dp) else Vector2(195, 300)
			sp *= Vector2(img.get_size()) / root.get_visible_rect().size # (the window is the canvas scaled)
			var box := Rect2i(Vector2i(sp) - Vector2i(60, 60), Vector2i(120, 120))
			box.position = box.position.clamp(Vector2i.ZERO, img.get_size() - box.size)
			var crop := img.get_region(box)
			crop.resize(320, 320, Image.INTERPOLATE_NEAREST)
			crop.save_png("%s/%s_%02d.png" % [out, leg, k])
			if k == 24:
				img.save_png("%s/%s_full.png" % [out, leg])
			print(leg, k, " sp ", sp, " node ", m["node"], " dp-ship ", dp.distance_to(main.ship.position), " cam ", cam, " main.cam ", main.cam)
			print("%s %02d dock %.2f heat %.2f d %.0f" % [leg, k, float(m.get("dock", 1.0)), float(m.get("heat", 0.0)),
				(m["pos"] as Vector3).distance_to(c) - big])
	quit()
