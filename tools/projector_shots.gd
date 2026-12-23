extends SceneTree
## The notice projector (scripts/ui/notice_projector.gd): stills in open space with the top strip hidden: idle,
## one notice open, and four frames of a notice opening (lens, beam, card unfolding, open).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/projector_shots.gd -- --out=<dir>

var out := "user://projector_shots"
var main: Main
var pj: NoticeProjector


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
	var s := DisplayServer.window_get_size()
	root.get_texture().get_image().save_png("%s/%dx%d_%s.png" % [out, s.x, s.y, name])
	print("SHOT ", name)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	await _frames(90)
	var home := Data.planet_system(main.run.port if main.run.get("port") != null else 0)
	var away := Vector3(1, 0, 0.4).normalized()
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = Data.system_pos(maxi(home, 0)) + away * 900.0
	main.ship.heading = atan2(-away.x, -away.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed * 0.6
	main._follow_cam(1.0, true)
	pj = main.hud.overlay._pj() # (the game's own, so the look-at label moves off an open card)
	await _frames(60)
	await _shot("idle")
	pj.set_process(false)
	var f := 1 # a side taking a system: emblem, arrow, name, the loser dimmed
	var parts: Array = main.hud.overlay._projector_parts({"kind": "taken", "s": 3, "to": f, "from": 2})[0]
	var c := FlightOverlay._metal(f)
	var times := {"open_1_lens": 0.08, "open_2_beam": 0.24, "open_3_unfold": 0.46, "open_4_open": 0.75}
	for n: String in times:
		pj.show_at(parts, c, times[n])
		await _frames(3)
		await _shot(n)
	pj.show_at([["icon", "warn", Color(1, 0.35, 0.25)], ["text", "Patrol: hold for inspection", Color(1, 0.35, 0.25)]],
		Color(1, 0.35, 0.25), 1.2)
	await _frames(3)
	await _shot("open_warn")
	pj.show_at([["icon", "coin", Icon.GOLD], ["text", "+65", Icon.GOLD]], Icon.GOLD, 1.2)
	await _frames(3)
	await _shot("open_gold")
	# the distress notice: a signal ahead and to starboard of the ship
	var sh: Node3D = main.ship
	var fw: Vector3 = main.ship.forward()
	var at := sh.global_position + fw * 1500.0 + Vector3(-fw.z, 0.0, fw.x) * 900.0
	var dc := MapUI.DISTRESS
	pj.show_at([["beacon"], ["text", "Distress signal", dc], ["toward", at, dc]], dc, 1.2)
	await _frames(3)
	await _shot("open_distress")
	quit()
