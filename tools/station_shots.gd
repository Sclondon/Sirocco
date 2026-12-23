extends SceneTree
## The capital station in the game's own light: three capitals' stations (each in its house palette) from the chase
## camera, from three sides each, plus what material the lanes gave them (the detail layer must survive).
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 430x900 -s res://tools/station_shots.gd -- --out=<dir>

var out := "user://station_shots"
var houses: Array = [] # --houses=ossuren,vael: only these palettes (all four seats need 4 picks)
var views := 3


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--houses="):
			houses = a.substr(9).split(",")
		elif a.begins_with("--views="):
			views = int(a.substr(8))
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


func _place(main, p: Vector3, f: Vector3) -> void:
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = p
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = 0.0
	main.hud.lever.set_lever(0.0)
	main._follow_cam(1.0, true)


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	var lanes: Lanes = main.lanes
	var picks: Array = []
	var seen := {}
	for o in lanes.outposts:
		if o["kind"] != "station":
			continue
		var mi := (o["node"] as Node3D).find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var mat := mi.material_override as StandardMaterial3D
		var key := mat.albedo_texture.resource_path
		if seen.has(key) or (not houses.is_empty() and not houses.has(key.get_file().get_basename())):
			continue
		seen[key] = true
		picks.append(o)
		print("STATION ", key.get_file(), " detail ", mat.detail_enabled, " ", mat.detail_albedo.resource_path if mat.detail_albedo else "none",
			" uv2 ", mi.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2 != 0)
		if picks.size() >= (3 if houses.is_empty() else houses.size()):
			break
	for k in picks.size():
		var o: Dictionary = picks[k]
		var sp: Vector3 = o["pos"]
		Data.current_layer = int(o["layer"])
		var tag: String = ((o["node"] as Node3D).find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).material_override.albedo_texture.resource_path.get_file().get_basename()
		for v in views:
			var dir := Vector3(0, 0, 1).rotated(Vector3.UP, v * TAU / 3.0 + 0.4)
			var from := sp + dir * 175.0
			_place(main, from, (sp - from).normalized())
			for i in 30:
				await process_frame
			await _shot("%d_%s_%d" % [k, tag, v])
	quit()
