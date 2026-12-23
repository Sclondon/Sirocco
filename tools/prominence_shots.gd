extends SceneTree
## Prominences (scripts/fx/prominences.gd): stills of four stars, a red one (Thessa), a yellow one (Sol), a blue one
## (Vael) and a giant (Karst, a red supergiant), each from a normal flying distance and while riding it (orbit), at
## a few moments apart so different loops are up. Prints PROM lines (the star's tune: size, colour).
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/prominence_shots.gd -- --out=<dir> [--stars=16,13,1,2]

var out := "user://prominence_shots"
var stars := [16, 13, 1, 2]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--stars="):
			stars = []
			for s in a.substr(8).split(","):
				stars.append(int(s))
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _frames(n: int) -> void:
	for f in n:
		await process_frame


func _place(main, at: Vector3, to: Vector3, speed: float) -> void:
	main.orbit_planet = -1
	main.orbit_body = -1
	main.orbit_star = -1
	main.set("_orbit_t", 0.0)
	main.set("_leaving", -1)
	main.set("_ride", -1)
	main.set("_just_left", -1)
	main.set("_since_leave", 100.0)
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = at
	main.ship.heading = atan2(-(to.x - at.x), -(to.z - at.z))
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = speed
	main.hud.lever.set_lever(speed / main.ship.max_speed)
	main.hud.show_flight()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	await _frames(20)
	main.traffic.enabled = false
	for s in stars:
		var name := Data.system_name(s)
		var c: Vector3 = Data.system_pos(s)
		var r := Data.star_radius(s)
		# the side farthest from any of its planets, so no orbit catches the ship
		var dir := Vector3(0, 0, 1)
		var far := -1.0
		for k in 24:
			var dd := Vector3(0, 0, 1).rotated(Vector3.UP, TAU * k / 24.0)
			var near := INF
			for i in Data.PLANETS.size():
				if Data.planet_system(i) == s:
					near = minf(near, (c + dd * (r * 1.25 + 160.0)).distance_to(Data.planet_pos(i)) - Data.planet_radius(i))
			if near > far:
				far = near
				dir = dd
		# a normal flying distance: between the star and its inner planets
		_place(main, c + dir * (r * 1.25 + 160.0), c, 0.0)
		await _frames(150)
		var m: ShaderMaterial = null
		for n in main.find_children("Prominences", "", true, false):
			if n.is_visible_in_tree():
				m = n.material_override
		if m != null:
			print("PROM %s r %.0f hot %s cool %s" % [name, r, m.get_shader_parameter("hot"), m.get_shader_parameter("cool")])
		await _shot("%s_fly_a" % name)
		await _frames(240)
		await _shot("%s_fly_b" % name)
		# ride it: aim at it from just past its catch and let the orbit take the ship
		_place(main, c + dir * (r * 1.25 + 12.0), c, 10.0)
		var caught := false
		for f in 450:
			await process_frame
			if main.orbit_star == s and float(main.get("_orbit_t")) >= 0.99:
				caught = true
				break
		print("PROM %s riding %s" % [name, caught])
		main.ship.speed = main.ship.max_speed * 0.5
		main.hud.lever.set_lever(0.5)
		await _frames(120)
		await _shot("%s_ride_a" % name)
		await _frames(240)
		await _shot("%s_ride_b" % name)
	quit()
