extends SceneTree
## Towed hands (scripts/card_tow.gd): stills of the player's ship towing made-up hands (Drifter 2 and 7, Barge 10;
## cruising, turning, folding, in orbit) and of a trader towing its hand (near, mid, turning), and a short clip of each
## (--clip: every 2nd frame for 3 s). Prints TOW lines (cards drawn, instances, frame time).
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/tow_shots.gd -- --out=<dir> [--clip]

var out := "user://tow_shots"
var clip := false
var spin := false # (--spin: only the turning cards: 6 s straight and 3 s turning, every 3rd frame)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a == "--spin":
			spin = true
		if a == "--clip":
			clip = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _hull(main, name: String) -> void:
	for h in Data.HULLS.size():
		if String(Data.HULLS[h]["name"]) == name:
			main.run.kind = h
			main.refit_ship()


func _hand(main, n: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5 + n
	main.run.hand.clear()
	main.run.hand_from.clear()
	for i in n:
		main.run.hand.append(Cards.JOKER if i == 3 else r.randi_range(0, 51))
		main.run.hand_from.append([-1, 1.0, 0])


## Open flight from `at`, heading along `to`, at top speed.
func _fly(main, at: Vector3, to: Vector3) -> void:
	main.orbit_planet = -1
	main.orbit_body = -1
	main.orbit_star = -1
	main.set("_orbit_t", 0.0)
	main.set("_leaving", -1)
	main.set("_ride", -1)
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = at
	main.ship.heading = atan2(-to.x, -to.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed
	main.hud.lever.set_lever(1.0)
	main.hud.show_flight()


func _frames(main, n: int, turn: float, film: String) -> void:
	for f in n:
		if turn != 0.0:
			main.ship.heading += turn / 30.0
		await process_frame
		if film != "" and clip and f % 2 == 0:
			await _shot("%s_%03d" % [film, f / 2])


## A clip of n frames (every 3rd shot): turning at turn rad/s for the first 70; at frame 20 a dash to the right or the fold drive on (and off at 150).
func _film(main, name: String, n: int, turn: float, what: String) -> void:
	for f in n:
		if turn != 0.0 and f < 70:
			main.ship.heading += turn / 30.0
		if f == 20 and what == "dash":
			print("TOW dash ", main.dash.go(Vector2(1, 0)))
		if what == "fold" and (f == 20 or f == 150):
			main.fold.toggle()
		await process_frame
		if f % 3 == 0:
			await _shot("%s_%03d" % [name, f / 3])


func _report(main, name: String) -> void:
	var t: CardTow = main.lanes.tow
	print("TOW %s: traders' cards %d, mine %d, instances %d, process %.2f ms" % [name, t.counts[0], t.counts[1],
		t.multimesh.visible_instance_count, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	for i in 20:
		await process_frame
	main.traffic.enabled = false
	_hand(main, 7)
	# in orbit, just after undocking
	await _frames(main, 60, 0.0, "")
	await _shot("orbit_drifter7")
	_report(main, "orbit")
	var start := Vector3(2600, 0, 5500)
	if spin: # the cards turning: four short clips, straight, a hard turn, a dash, a fold (every 3rd frame)
		_hand(main, 7)
		_fly(main, start, Vector3(1, 0, 0.3))
		for f in 30:
			await process_frame
		await _film(main, "spin_straight", 150, 0.0, "")
		await _film(main, "spin_turn", 120, 1.8, "")
		await _film(main, "spin_dash", 90, 0.0, "dash")
		await _film(main, "spin_fold", 210, 0.0, "fold")
		quit()
		return
	# the Drifter with 2 and 7
	for n in [2, 7]:
		_hand(main, n)
		_fly(main, start, Vector3(1, 0, 0.3))
		await _frames(main, 90, 0.0, "")
		await _shot("drifter%d" % n)
		_report(main, "drifter %d" % n)
	await _frames(main, 45, 1.2, "turn" if clip else "")
	await _shot("drifter7_turn")
	# the Barge with 10: cruising, then folding
	_hull(main, "Barge")
	_hand(main, 10)
	_fly(main, start + Vector3(0, 0, 900), Vector3(1, 0, 0.3))
	await _frames(main, 90, 0.0, "")
	await _shot("barge10")
	_report(main, "barge 10")
	main.ship.speed = 0.0
	main.hud.lever.set_lever(0.0)
	await _frames(main, 90, 0.0, "")
	await _shot("barge10_stopped")
	main.hud.lever.set_lever(1.0)
	main.fold.toggle()
	await _frames(main, 120, 0.0, "fold" if clip else "")
	await _shot("barge10_fold")
	_report(main, "fold")
	main.fold.toggle()
	await _frames(main, 60, 0.0, "")
	# a trader: near, mid, turning
	_hull(main, "Drifter")
	_hand(main, 0)
	for k in 6: # (the traders set out with real hands)
		main.run.day += 1.0
		main.run.traders.tick()
	main.run.day += 0.5
	await _frames(main, 2, 0.0, "")
	var g: Dictionary = {}
	for gg in main.lanes.groups:
		if gg["kind"] == "trader" and float(gg["members"][0].get("dock", 1.0)) > 0.0 and gg.has("lt") \
				and not gg.get("away", false) and (gg.get("hand", []) as Array).size() >= 3:
			g = gg
			var p: Vector3 = main.lanes._group_frame(gg)[0]
			var clear := true
			for i in Data.PLANETS.size():
				if p.distance_to(Data.planet_pos(i)) < Data.planet_radius(i) + 300.0:
					clear = false
			if clear:
				break
	for d in [[Vector2(100, 0), "trader_near"], [Vector2(220, 40), "trader_mid"]]:
		for f in 60:
			var fr: Array = main.lanes._group_frame(g)
			var q: Vector3 = fr[0]
			var fw: Vector3 = fr[1]
			main.ship.position = q - fw * (d[0] as Vector2).x + Vector3(-fw.z, 0, fw.x) * (d[0] as Vector2).y
			main.ship.heading = atan2(-fw.x, -fw.z)
			main.ship.rotation.y = main.ship.heading
			main.ship.speed = float(g["speed"])
			main.hud.lever.set_lever(0.0)
			await process_frame
			if clip and d[1] == "trader_near" and f % 2 == 0:
				await _shot("trader_%03d" % (f / 2))
		await _shot(String(d[1]))
		_report(main, String(d[1]))
	print("TOW done")
	quit()
