extends SceneTree
## The house designs as player hulls (Data.HULLS rows "class": "house", Models.hull_ship / hull_fit / hull_engine):
## for each, the fit, the hull's half extents and beam as drawn, ship_size, and where its nozzles sit against its box
## (they should be on the stern, +Z, inside the outline); a still flying with a hand of 5 beside a patrol of its own
## house's design (Lanes' tinted copy with its banner), and the ship viewer. Prints HOUSE_HULL fails N.
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/house_hull_check.gd -- --out=<dir> [--only=Vael,Karst] [--no-shots]

var out := "user://house_hull_check"
var only: Array = []
var shots := true
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
		if a == "--no-shots":
			shots = false
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	if not shots:
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _fail(t: String) -> void:
	fails += 1
	print("FAIL " + t)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	await _frames(20)
	main.traffic.enabled = false
	var r := RandomNumberGenerator.new()
	r.seed = 9
	main.run.hand.clear()
	main.run.hand_from.clear()
	for i in 5:
		main.run.hand.append(r.randi_range(0, 51))
		main.run.hand_from.append([-1, 1.0, 0])
	var drifter_half: Vector3 = Vector3.ZERO
	var start := Vector3(2600, 0, 5500)
	for h in Data.HULLS.size():
		var row: Dictionary = Data.HULLS[h]
		if String(row.get("class", "")) != "house" and String(row["name"]) != "Drifter":
			continue
		if not only.is_empty() and not only.has(String(row["name"])) and String(row["name"]) != "Drifter":
			continue
		main.run.kind = h
		main.refit_ship()
		var half: Vector3 = main.ship_half()
		if String(row["name"]) == "Drifter":
			drifter_half = half
		var e := Models.hull_engine(h)
		var box: AABB = main.get("_hull_box")
		var worst := 0.0
		var front := 0
		for v: Vector3 in e.get("nozzles", []):
			# how far outside the hull's box (grown 1 m) a nozzle is, in model metres
			var d := Vector3(maxf(0.0, maxf(box.position.x - v.x, v.x - box.end.x)), maxf(0.0, maxf(box.position.y - v.y, v.y - box.end.y)),
				maxf(0.0, maxf(box.position.z - v.z, v.z - box.end.z)))
			worst = maxf(worst, d.length())
			if v.z < box.get_center().z:
				front += 1
		print("HOUSE_HULL %s: fit %.3f, drawn %.1f x %.1f x %.1f m (w h l), beam %.1f, ship_size %.2f, nozzles %d (outside box by %.2f m, ahead of middle %d), engine %s" % [
			row["name"], Models.hull_fit(h), half.x * 2.0, half.y * 2.0, half.z * 2.0, main.ship_beam(), main.ship_size(),
			(e.get("nozzles", []) as Array).size(), worst, front, e.get("col")])
		if worst > 0.5:
			_fail("%s: a nozzle %.2f m off its hull" % [row["name"], worst])
		if front > 0:
			_fail("%s: %d nozzles ahead of the hull's middle" % [row["name"], front])
		if String(row["name"]) != "Drifter" and drifter_half != Vector3.ZERO:
			var big: float = maxf(half.x, maxf(half.y, half.z)) / maxf(drifter_half.x, maxf(drifter_half.y, drifter_half.z))
			if big > 1.4 or big < 0.7:
				_fail("%s: %.2fx the Drifter's largest size" % [row["name"], big])
		if not shots or String(row["name"]) == "Drifter":
			continue
		# flying beside a patrol of its own house
		main.orbit_planet = -1
		main.orbit_body = -1
		main.orbit_star = -1
		main.set("_orbit_t", 0.0)
		main.set("_leaving", -1)
		main.set("_ride", -1)
		main.ship.sphere = false
		main.ship.basis = Basis()
		main.ship.position = start
		main.ship.heading = atan2(-1.0, -0.3)
		main.ship.rotation.y = main.ship.heading
		main.ship.speed = main.ship.max_speed * 0.5
		main.hud.lever.set_lever(0.5)
		main.hud.show_flight()
		var house := String(row.get("house", row["name"]))
		var w: Node3D = null
		var si := -1
		for s in Data.SYSTEMS.size():
			if String(Data.SYSTEMS[s]["name"]) == house:
				si = s
		var f := Data.system_faction(si) if si >= 0 else -1
		if f >= 0:
			w = main.lanes.warship(Data.navy_model(house), Data.FACTIONS[f]["col"])
			main.add_child(w)
			w.set_process(false)
			w.heading = main.ship.heading
			w.rotation.y = w.heading
		await _frames(30)
		if w != null:
			w.position = main.ship.position + main.ship.forward() * 40.0 + Vector3(-main.ship.forward().z, 0, main.ship.forward().x) * 30.0
		await _frames(30)
		await _shot("fly_%s" % row["name"])
		if w != null:
			w.queue_free()
	# the ship viewer for a few
	for name in (["Vael", "Karst", "Nacre", "Ossuren"] if only.is_empty() else only):
		var h := Data.hull_index(String(name))
		if h < 0 or not shots:
			continue
		main.run.kind = h
		main.refit_ship()
		main.hud.open_viewer()
		await _frames(40)
		await _shot("viewer_%s" % name)
		main.hud.viewer.close()
		await _frames(5)
	print("HOUSE_HULL fails %d" % fails)
	quit()
