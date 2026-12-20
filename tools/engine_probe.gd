extends SceneTree
## Looks at each fleet model from behind (and above, three-quarter) to place its engine glows on the real nozzles.
## Rear view is orthographic over a 0.5 m grid (brighter every 1 m, centre lines red/green), so nozzle places can
## be read off in metres. With --glow, each model wears its engine glow (Data engine rows) at full throttle.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 800x800 -s res://tools/engine_probe.gd -- --out=<dir> [--glow] [--only=name]

var out := "user://engine_probe"
var glow := false
var only := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--glow":
			glow = true
		elif a.begins_with("--only="):
			only = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _aabb(n: Node, acc: Array) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var bx := mi.global_transform * mi.get_aabb()
		acc[0] = bx if acc[0] == null else (acc[0] as AABB).merge(bx)
	for c in n.get_children():
		_aabb(c, acc)


func _grid(z: float, half: float) -> MeshInstance3D:
	var im := ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	im.surface_begin(Mesh.PRIMITIVE_LINES, m)
	var steps := int(ceil(half / 0.5))
	for i in range(-steps, steps + 1):
		var v := i * 0.5
		var c := Color(0.35, 0.35, 0.4) if i % 2 == 0 else Color(0.18, 0.18, 0.2)
		if i == 0:
			c = Color(0.9, 0.2, 0.2)
		im.surface_set_color(c)
		im.surface_add_vertex(Vector3(v, -half, z))
		im.surface_add_vertex(Vector3(v, half, z))
		if i == 0:
			im.surface_set_color(Color(0.2, 0.9, 0.2))
		im.surface_add_vertex(Vector3(-half, v, z))
		im.surface_add_vertex(Vector3(half, v, z))
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	return mi


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


func _run() -> void:
	var models: Array[String] = []
	for h in Data.HULLS:
		models.append(String(h["model"]))
	models.append(Data.PIRATE_MODEL)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.04, 0.04, 0.06)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.7, 0.75)
	e.ambient_light_energy = 0.8
	e.glow_enabled = true
	e.glow_intensity = 0.5
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 40, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	for name in models:
		if only != "" and name != only:
			continue
		var holder := Node3D.new()
		root.add_child(holder)
		var m := Models.fleet(name)
		holder.add_child(m)
		await process_frame
		var acc := [null]
		_aabb(m, acc)
		var bx: AABB = acc[0]
		print("MODEL %s aabb pos=%s size=%s" % [name, bx.position, bx.size])
		if glow:
			var g := EngineGlow.new()
			m.add_child(g)
			g.setup(Data.engine_for(name))
			g.power = 1.0
		var half := maxf(bx.size.x, bx.size.y) * 0.6 + 0.5
		var grid := _grid(bx.position.z - 0.5, half)
		holder.add_child(grid)
		# rear, orthographic, looking toward the nose (-Z)
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = half * 2.0
		cam.position = Vector3(0, 0, bx.end.z + 20.0)
		cam.look_at(Vector3(0, 0, 0))
		await process_frame
		await process_frame
		await _shot("%s_rear%s" % [name, "_glow" if glow else ""])
		grid.hide()
		# top, orthographic
		cam.size = maxf(bx.size.x, bx.size.z) * 1.2
		cam.position = Vector3(0, bx.end.y + 20.0, 0)
		cam.look_at(Vector3.ZERO, Vector3(0, 0, -1))
		await process_frame
		await _shot("%s_top%s" % [name, "_glow" if glow else ""])
		# three-quarter from behind and above, like the chase camera
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 50.0
		var r := bx.size.length()
		cam.position = Vector3(r * 0.5, r * 0.55, r * 1.1)
		cam.look_at(Vector3(0, 0, bx.size.z * 0.15))
		await process_frame
		await _shot("%s_chase%s" % [name, "_glow" if glow else ""])
		holder.queue_free()
		await process_frame
	quit()
