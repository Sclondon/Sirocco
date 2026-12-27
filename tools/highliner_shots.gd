extends SceneTree
## The highliner's model in the game's light (scripts/gates.gd, ShipRig row "spacing_guild"): stills of the first tube from
## a camera of its own: whole, each mouth, the wall close by, inside; then on its way (shutters shut, wheels and engines
## lit), and three of the shutters closing. `--old-ships` for the model before it. Prints draws, triangles and memory.
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 900x700 -s res://tools/highliner_shots.gd -- --out=<dir> [--old-ships]

var out := "user://highliner_shots"
var main: Main
var eye: Camera3D
var from := Vector3.ZERO
var to := Vector3.ZERO


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _look() -> void:
	eye.global_position = from
	eye.look_at(to, Vector3.UP)
	eye.make_current()


func _shot(name: String, a: Vector3, b: Vector3) -> void:
	var n: Node3D = main.gates.gates[0]["node"]
	var t := Transform3D(n.global_basis.orthonormalized(), n.global_position)
	from = t * a
	to = t * b
	for i in 25:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT %s draws %d tris %d tex %.1f MB buf %.1f MB" % [name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.rng.seed = 7 # (the same places, so the same light, every time)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	for i in 110:
		await process_frame
	var g: Dictionary = main.gates.gates[0]
	for sh: Dictionary in main.gates.ships:
		sh["until"] = 9999.0
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = (g["pos"] as Vector3) + (g["axis"] as Vector3).cross(Vector3.UP) * 190.0
	main.ship.speed = 0.0
	main._follow_cam(1.0, true)
	main.ship.visible = true
	main.hud.visible = false
	main.lanes.tow.visible = false
	eye = Camera3D.new()
	root.add_child(eye)
	eye.fov = 50
	eye.near = 0.5
	eye.far = main.cam.far
	eye.cull_mask = main.cam.cull_mask
	main.galaxy.lens._layer.visible = false
	RenderingServer.frame_pre_draw.connect(_look)
	var h := Gates.HALF
	await _shot("whole", Vector3(-330, 130, -330), Vector3(0, 0, 0))
	await _shot("bow", Vector3(-70, 40, -h - 110), Vector3(0, 0, -h + 20))
	await _shot("stern", Vector3(-70, 40, h + 110), Vector3(0, 0, h - 20))
	await _shot("wall", Vector3(-85, 35, 25), Vector3(-30, 5, -45))
	await _shot("inside", Vector3(3, 6, -h + 30), Vector3(0, 0, 0))
	for k in [0.35, 0.65, 1.0]:
		ShipRig.show = {"open": 1.0 - k, "way": k}
		await _shot("shut_%d" % int(k * 100), Vector3(-45, 25, -h - 85), Vector3(0, 0, -h + 10))
	ShipRig.show = {"open": 0.0, "way": 1.0, "burn_b": 1.0}
	await _shot("way", Vector3(-120, 60, h + 90), Vector3(0, 0, h - 90))
	# what one tube costs: draws with it and without, parked and on its way, near and far
	for far in [false, true]:
		main.ship.position = (g["pos"] as Vector3) + (g["axis"] as Vector3).cross(Vector3.UP) * (1100.0 if far else 190.0)
		for way in [false, true]:
			ShipRig.show = {"open": 0.0, "way": 1.0, "burn_b": 1.0} if way else {}
			await _shot("cost_%s_%s" % ["far" if far else "near", "way" if way else "parked"], Vector3(-330, 130, -330) * (3.0 if far else 1.0), Vector3(0, 0, 0))
			var n := 0
			var tris := 0
			for mi: MeshInstance3D in (g["spin"] as Node3D).find_children("*", "MeshInstance3D", true, false):
				if mi.is_visible_in_tree():
					n += 1
					tris += mi.mesh.get_faces().size() / 3
			print("COST %s %s draws %d tris %d" % ["far" if far else "near", "on its way" if way else "parked", n, tris])
	quit()
