extends SceneTree
## Pictures of the world traffic (scripts/traffic.gd) at the window's size: a pirate group seen from afar, a trader
## on its route, and a meeting starting (pirates notice the ship, come over, the card opens). Prints what happened.
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/traffic_shots.gd -- --out=<dir>

var out := "user://traffic_shots"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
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
	main.undock()
	var tr: Traffic = main.traffic
	# meetings on, but nothing new made by chance: only the ships placed here
	tr.clear()
	tr._t_pirate = 9999.0
	tr._t_trader = 9999.0
	tr._t_wreck = 9999.0
	main.hud.lever.set_lever(0.0)
	# open space on the lane from the home system to Haboob
	var start := Vector3(-300, 0, 900)
	var ahead := Data.system_pos(1)
	_place(main, start, ahead)
	main.ship.speed = 0.0
	var fwd: Vector3 = main.ship.forward()
	var right: Vector3 = main.ship.right()
	# a pirate patrol far ahead, going about its business
	var pp: Vector3 = start + fwd * 600.0 + right * 60.0
	tr._add_group(pp, 2, [pp, pp + right * 300.0] as Array[Vector3], false)
	print("danger here %.2f, at home %.2f" % [tr.danger(start), tr.danger(Data.planet_pos(0))])
	await _frames(30)
	await _shot("pirate_far")
	tr.clear()
	# a trader on its route, crossing ahead
	# a trader on its way to the home planet, coming toward the ship from ahead and to one side
	var tp: Vector3 = start + fwd * 330.0 - right * 40.0
	tr._add_trader(tp, 0)
	var t: Node3D = tr.traders[0]["node"]
	await _frames(40)
	print("trader at %s, %.0f away, on screen %s, visible %s" % [t.position, t.position.distance_to(main.ship.position), main.cam.unproject_position(t.position), t.is_visible_in_tree()])
	await _shot("trader_route")
	# fly up to it: it hails
	main.hud.lever.set_lever(0.8)
	var w := 0
	while main.state == main.S.FLY and w < 600:
		var to: Vector3 = t.position - main.ship.position
		main.ship.heading = atan2(-to.x, -to.z)
		await process_frame
		w += 1
		if w % 30 == 0:
			print("  t%d trader %.0f away, near %d orbit %d hidden %s" % [w, t.position.distance_to(main.ship.position), main.near_planet, main.orbit_planet, not t.visible])
	print("trader hailed after %d frames, state %d" % [w, main.state])
	await _frames(5)
	await _shot("trader_hail")
	main.hud.popup.choose(1)
	tr.clear()
	await _frames(5)
	# a meeting: a lurking group 300 ahead sees the ship and comes over
	_place(main, start, ahead)
	main.hud.lever.set_lever(0.6)
	var mp: Vector3 = main.ship.position + main.ship.forward() * 300.0
	mp.y = 0.0
	tr._add_group(mp, 2, [mp] as Array[Vector3], false)
	w = 0
	var saw := -1
	while main.state == main.S.FLY and w < 900:
		if saw < 0 and tr.groups.size() > 0 and tr.groups[0]["hunting"]:
			saw = w
		await process_frame
		w += 1
		if w % 60 == 0 and tr.groups.size() > 0:
			var g0: Pirate = tr.groups[0]["ships"][0]
			print("  f%d dist %.0f near %d orbit %d fold %s ship %s spd %.0f pir %s" % [w, g0.position.distance_to(main.ship.position), main.near_planet, main.orbit_planet, main.fold.busy(), main.ship.position, main.ship.speed, g0.position])
		if saw >= 0 and w == saw + 25:
			await _shot("pirates_coming")
	print("pirates noticed at frame %d, card after %d, state %d, pirates %d" % [saw, w, main.state, main.pirates.size()])
	await _frames(5)
	await _shot("pirate_meet")
	quit()
