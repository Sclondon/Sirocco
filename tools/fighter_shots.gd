extends SceneTree
## The four fighters (Models.fighter, Data.FIGHTER_KINDS) with their engines lit, in the game's light, held in open space
## beside your ship: all four from before, behind and above, then each close; `--old-ships` for the models before them.
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 1000x700 -s res://tools/fighter_shots.gd -- --out=<dir> [--old-ships]

var out := "user://fighter_shots"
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
	from = a
	to = b
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.rng.seed = 7
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	for i in 110:
		await process_frame
	var sp := Data.system_pos(0) + Vector3(900, 0, 360)
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = sp
	main._follow_cam(1.0, true)
	main.hud.visible = false
	main.lanes.tow.visible = false
	main.galaxy.lens._layer.visible = false
	eye = Camera3D.new()
	root.add_child(eye)
	eye.fov = 40
	eye.near = 0.05
	eye.far = main.cam.far
	eye.cull_mask = main.cam.cull_mask
	RenderingServer.frame_pre_draw.connect(_look)
	var c := sp + Vector3(0, 40, 0)
	var k := 0
	for kind: String in Data.FIGHTER_KINDS:
		var n := Models.fighter(kind)
		var g := EngineGlow.new()
		n.add_child(g)
		g.setup(Data.FIGHTER_KINDS[kind]["engine"])
		g.power = 0.8
		main.add_child(n)
		n.position = c + Vector3((k - 1.5) * 6.0, 0, 0)
		var tris := 0
		var meshes := 0
		for mi: MeshInstance3D in n.get_child(0).find_children("*", "MeshInstance3D", true, false) + ([n.get_child(0)] if n.get_child(0) is MeshInstance3D else []):
			tris += mi.mesh.get_faces().size() / 3
			meshes += 1
		print("FIGHTER ", kind, " meshes ", meshes, " tris ", tris)
		k += 1
	await _shot("front", c + Vector3(-9, 7, -20), c)
	await _shot("back", c + Vector3(7, 9, 21), c)
	await _shot("top", c + Vector3(0, 26, 2), c)
	await _shot("below", c + Vector3(-4, -17, -14), c)
	k = 0
	for kind: String in Data.FIGHTER_KINDS:
		var p := c + Vector3((k - 1.5) * 6.0, 0, 0)
		await _shot("close_" + kind, p + Vector3(-3.6, 2.5, -4.6) * (0.75 if kind == "drone" else 1.0), p)
		k += 1
	quit()
