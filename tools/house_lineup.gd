extends SceneTree
## Patrols of several houses side by side in the game's own light, one still from a camera close by: does a new ship belong
## with its side? Three-quarters from ahead, then from behind.
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/house_lineup.gd -- --out=<dir> --houses=Nacre,Verdane,Aurelline  [--side=Vael: all in that side's colours]

var out := "user://house_lineup"
var houses: Array = ["Nacre", "Verdane", "Aurelline"]
var side := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--houses="):
			houses = a.substr(9).split(",")
		if a.begins_with("--side="):
			side = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _run() -> void:
	var main: Main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	for i in 90:
		await process_frame
	var at := Data.system_pos(0) + Vector3(900, 0, 360)
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = at + Vector3(0, 0, 60)
	main.ship.speed = 0.0
	main.hud.lever.set_lever(0.0)
	var row: Array = []
	for i in houses.size():
		var f := -1
		for s in Data.SYSTEMS.size():
			if String(Data.SYSTEMS[s]["name"]) == (side if side != "" else String(houses[i])):
				f = Data.system_faction(s)
		var w: Node3D = main.lanes.warship(Data.navy_model(houses[i]), Data.FACTIONS[f]["col"] if f >= 0 else Color.WHITE)
		main.add_child(w)
		w.set_process(false)
		row.append(w)
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.fov = 34
	eye.far = main.cam.far
	eye.cull_mask = main.cam.cull_mask
	main.hud.visible = false
	for view in [["ahead", 2.45], ["behind", 0.6]]:
		for i in 30:
			await process_frame
			var c: Vector3 = main.ship.position + Vector3(0, 0, -60)
			for k in row.size():
				row[k].position = c + Vector3(0, (1.0 - k) * 9.5, 0)
				row[k].rotation = Vector3(0, view[1], 0)
				row[k].scale = Vector3.ONE
			eye.position = c + Vector3(0, 16, 52)
			eye.look_at(c, Vector3.UP)
			eye.make_current()
			main.galaxy._ribbon.position.y = -90000.0
			main.galaxy.lens._layer.visible = false
			main.lanes.tow.visible = false
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [out, "_".join(houses).to_lower(), view[0]])
	print("LINEUP done")
	quit()
