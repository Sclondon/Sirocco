extends SceneTree
## Stills of the flight console v4 model (assets/models/console_v4.glb, tools/build_console_v4.py) at true phone size,
## before it is hooked up: flies as console_shots does, then hides the present console's picture (its touches and
## screen still run) and draws v4 instead along the bottom, in its own SubViewport through the glb's own camera
## (ConsoleEye, looking down on the desk), painted by the console shader with the v4 atlas and the live screen picture
## on the round glass. At rest, then in use (stick over, fire pressed, the fold lever up with its lamps lit, a rocker
## tipped, gauges lit).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/console_v4_look.gd -- --out=<dir>

const V4 := "res://assets/models/console_v4.glb"
const ATLAS := "res://assets/console/console_v4_atlas.png"
const SHINE := {"ceramic": 0.12, "bronze": 0.6}
const ASPECT := 390.0 / 205.0 # the strip's width over its height (CAM_ASPECT in the builder)

var out := "user://console_v4_look"
var main
var v4: Node3D
var view: SubViewport
var rect: TextureRect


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
	var path := "%s/%dx%d_%s.png" % [out, s.x, s.y, name]
	img.save_png(path)
	print("SHOT ", path)


func _paint(node: Node) -> void:
	var shader: Shader = load("res://shaders/console.gdshader")
	var atlas: Texture2D = load(ATLAS)
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.name == "Screen":
			continue
		for s in mesh.mesh.get_surface_count():
			var named := mesh.mesh.surface_get_material(s).resource_name
			var m := ShaderMaterial.new()
			m.shader = shader
			m.set_shader_parameter(&"atlas", atlas)
			m.set_shader_parameter(&"shine", SHINE.get(named, 0.3))
			mesh.set_surface_override_material(s, m)


func _glow(named: String, c: Color) -> void:
	for mesh: MeshInstance3D in v4.find_children(named, "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			(mesh.get_surface_override_material(s) as ShaderMaterial).set_shader_parameter(&"glow", c)


func _node(named: String) -> Node3D:
	return v4.find_child(named, true, false) as Node3D


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	main.traffic.enabled = false
	await _frames(5)
	main.undock()
	await _frames(90)
	var c: Console = main.hud.console
	await _shot("v2")
	var win := root.get_visible_rect().size # canvas units (the game stretches a base size)
	var px := Vector2(DisplayServer.window_get_size())
	var w := win.x
	var h := roundf(w / ASPECT)
	view = SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.size = Vector2i(int(px.x * 2), int(px.x * 2 / ASPECT))
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	v4 = (load(V4) as PackedScene).instantiate()
	view.add_child(v4)
	var cam := v4.find_children("*", "Camera3D", true, false)[0] as Camera3D
	cam.keep_aspect = Camera3D.KEEP_HEIGHT # glTF carries the vertical field of view
	cam.current = true
	print("CAM ", cam.name, " fov ", cam.fov, " at ", cam.global_position)
	_paint(v4)
	var scr := _node("Screen") as MeshInstance3D
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/console.gdshader")
	sm.set_shader_parameter(&"atlas", c.screen.get_texture())
	scr.set_surface_override_material(0, sm)
	_node("FoldLever").position = _node("FoldLo").position
	var layer := CanvasLayer.new()
	layer.layer = 5
	root.add_child(layer)
	rect = TextureRect.new()
	rect.texture = view.get_texture()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.position = Vector2(0, win.y - h)
	rect.size = Vector2(w, h)
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	layer.add_child(rect)
	c.self_modulate = Color(1, 1, 1, 0)
	print("STRIP %dx%d = %.1f%% of the screen's height" % [w, h, 100.0 * h / win.y])
	await _frames(6)
	await _shot("v4")
	# in use
	_node("Stick").rotation = Vector3(-0.3, 0.0, -0.35)
	var fire := _node("Fire")
	fire.rotation.x = -0.18
	_node("FoldLever").position = _node("FoldHi").position
	_node("LayerUp").rotation.x = 0.25
	_glow("FireGlow", Color(1.0, 0.2, 0.05) * 1.2)
	for k in 5:
		_glow("FoldLamp%dGlow" % (k + 1), Color(0.55, 0.35, 1.0) * 1.4)
	for g in [["Hull", 3, Color(0.9, 0.55, 0.15)], ["Fuel", 2, Color(0.9, 0.55, 0.15)], ["Fold", 4, Color(0.55, 0.35, 1.0)]]:
		for k in g[1]:
			_glow("Gauge%s%d" % [g[0], k + 1], g[2] * 1.3)
	_glow("HullLampGlow", Color(1.0, 0.12, 0.05) * 1.5)
	for n in ["LayerUpPlate1", "LayerUpSign", "LayerDownSign", "ChartGlow", "ViewGlow", "LaunchGlow"]:
		_glow(n, Color(0.1, 0.45, 0.42))
	_glow("LayerUpPlate0", Color(0.2, 0.9, 0.84))
	await _frames(6)
	await _shot("v4_use")
	quit()
