extends SceneTree
## The faction fleets on the lanes (Lanes.fleet_for): one patrol of each faction (its seat's design in the lead, its
## sworn houses' as wings) and Corith's, lined up in front of the camera in the game's own light, plus checks: every
## group's side, designs in use, stood-down patrols in neutral space, station palettes, and a forced re-dress.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 1200x900 -s res://tools/faction_sheet.gd -- --out=<dir>

var out := "user://faction_sheet"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	var lanes: Lanes = main.lanes
	# checks
	var designs := {}
	var by_fac := {}
	var stood := 0
	var fails := 0
	for g in lanes.groups:
		if g["duty"] == "patrol" and g["kind"] == "trader":
			stood += 1
		for m in g["members"]:
			if String(m["model"]).begins_with("house:"):
				designs[m["model"]] = true
		if g["kind"] == "patrol":
			var f: int = g["fac"]
			by_fac[f] = int(by_fac.get(f, 0)) + 1
			var want: Array = lanes.fleet_for(int(g["home"]))
			if want.is_empty() or not (g["members"][0]["col"] as Color).is_equal_approx(want[0]):
				fails += 1
				print("FAIL patrol of ", Data.system_name(int(g["home"])), " wrong colour")
	print("FACTIONS patrols by faction (-1 Corith) ", by_fac, "; patrols stood down in neutral space ", stood)
	print("FACTIONS house designs in use ", designs.size(), " ", designs.keys())
	if designs.size() < 13:
		fails += 1
		print("FAIL not every house design flies")
	for o in lanes.outposts:
		if o["kind"] == "station" and int(o["market"]) >= 0:
			var mi := (o["node"] as Node3D).find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
			var tex := String((mi.material_override as StandardMaterial3D).albedo_texture.resource_path).get_file()
			print("STATION ", Data.system_name(int(o["sys"])), " faction ", Data.faction_name(int(o["sys"])), " palette ", tex)
	# a change of hands: every home goes to the next side, and each patrol out of sight must fly that side's ships within
	# a few laps or trips (the home patrols too: they circle, and never did until 2026-12-29); then all goes back
	var held := Data.held.duplicate()
	for s in Data.SYSTEMS.size():
		if Data.system_faction(s) >= 0:
			Data.held[s] = (Data.system_faction(s) + 1) % Data.FACTIONS.size()
	main.ship.position = Vector3(0.0, 0.0, 60000.0) # (nobody watching: no ship is drawn as a model)
	main.cam.global_position = main.ship.position
	for i in 2400:
		lanes.step(0.25)
	var old := 0
	var seen := 0
	for g in lanes.groups:
		if g["kind"] == "patrol" and int(g["home"]) >= 0 and Data.system_faction(int(g["home"])) >= 0:
			seen += 1
			var want: Array = lanes.fleet_for(int(g["home"]))
			if not (g["members"][0]["col"] as Color).is_equal_approx(want[0]) or String(g["members"][0]["model"]) != String(want[1][0]):
				old += 1
	print("REDRESS ", "ok" if old == 0 and seen > 0 else "FAIL", " (%d patrols, %d still the old side's)" % [seen, old])
	if old > 0 or seen == 0:
		fails += 1
	Data.held = held
	for i in 2400:
		lanes.step(0.25)
	# the sheet: one patrol a row, in formation, seen three-quarters from the front
	var seats := []
	for f in Data.FACTIONS.size():
		seats.append(String(Data.FACTIONS[f]["systems"][0]))
	seats.append(Lanes.THRONE)
	var p := Data.system_pos(0) + Vector3(0, 0, 3000)
	main.ship.position = p
	main.ship.speed = 0.0
	main.hud.lever.set_lever(0.0)
	main.ship.visible = false
	main._follow_cam(1.0, true)
	for i in 30:
		await process_frame
	main._follow_cam(1.0, true)
	var cam: Camera3D = main.cam
	var t := cam.global_transform
	var placed: Array = []
	var layer := CanvasLayer.new()
	main.add_child(layer)
	for row in seats.size():
		var s := -1
		for k in Data.SYSTEMS.size():
			if Data.system_name(k) == seats[row]:
				s = k
		var fleet: Array = lanes.fleet_for(s)
		var designs_row: Array = fleet[1]
		for j in 3:
			var model: String = designs_row[j % designs_row.size()]
			var n := lanes._take(model, fleet[0])
			placed.append([n, Vector3((j - 1) * 30.0, (2 - row) * 15.0 + 3.0, -110.0)])
		var l := Label.new()
		l.text = String(seats[row])
		l.add_theme_font_size_override("font_size", 26)
		l.modulate = fleet[0]
		l.position = cam.unproject_position(t * Vector3(-55.0, (2 - row) * 15.0 + 3.0, -110.0)) - Vector2(80, 16)
		layer.add_child(l)
	# pirates under the four sides, in their own engines, so Karst's maroon can be told from the pirates' red
	var prow := seats.size()
	for j in 3:
		var pm := Models.fleet(Data.PIRATE_MODEL)
		var pg := EngineGlow.new()
		pm.get_child(0).add_child(pg)
		pg.setup(Data.PIRATE_ENGINE)
		pg.power = 0.8
		main.add_child(pm)
		placed.append([pm, Vector3((j - 1) * 30.0, (2 - prow) * 15.0 + 3.0, -110.0)])
	var pl := Label.new()
	pl.text = "Pirates"
	pl.add_theme_font_size_override("font_size", 26)
	pl.modulate = Data.PIRATE_ENGINE["col"]
	pl.position = cam.unproject_position(t * Vector3(-55.0, (2 - prow) * 15.0 + 3.0, -110.0)) - Vector2(80, 16)
	layer.add_child(pl)
	for i in 20:
		await process_frame
		t = cam.global_transform
		for e in placed:
			(e[0] as Node3D).global_transform = Transform3D(t.basis * Basis(Vector3.UP, 2.3), t * (e[1] as Vector3))
	var probe: Node3D = lanes.get_child(lanes.get_child_count() - 1)
	print("PROBE ", probe.name, " vis ", probe.is_visible_in_tree(), " at ", probe.global_position, " cam ", cam.global_position,
		" cam moved ", cam.global_position.distance_to(t.origin), " scale ", probe.scale, " in view ", cam.is_position_in_frustum(probe.global_position))
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out + "/faction_patrols.png")
	print("SHOT ", out + "/faction_patrols.png")
	print("FACTION_SHEET fails ", fails)
	quit()
