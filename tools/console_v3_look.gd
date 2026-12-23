extends SceneTree
## Stills of the flight console v3 model (assets/models/console_v3.glb, tools/build_console_v3.py) in the game's own
## console view, before it is hooked up: flies as console_shots does, takes the present console, then hides the
## present model inside ConsoleModel and shows v3 in its place (same housings' layout, painted by the console shader
## with the v3 atlas, the live screen picture on its glass), at rest and posed (stick over, fire held with the guard
## tipped back, the fold lever up with its lamps lit, a rocker pressed and its plates lit).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/console_v3_look.gd -- --out=<dir>

const V3 := "res://assets/models/console_v3.glb"
const ATLAS := "res://assets/console/console_v3_atlas.png"
const SHINE := {"ceramic": 0.12, "bronze": 0.6}

var out := "user://console_v3_look"
var main
var v3: Node3D
var cm: ConsoleModel


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		_follow()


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
	for mesh: MeshInstance3D in v3.find_children(named, "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			(mesh.get_surface_override_material(s) as ShaderMaterial).set_shader_parameter(&"glow", c)


# v3's housings stand where ConsoleModel.lay_out put the present ones; fitted modules and blank covers as they are.
func _follow() -> void:
	if v3 == null:
		return
	for h in ["Helm", "Centre", "Rack"]:
		var a := cm.find_child(h, true, false) as Node3D
		var b := v3.find_child(h, true, false) as Node3D
		b.position = a.position
		b.scale = a.scale
	for n in ["ModFire", "ModFold", "ModLaunch", "BlankFireSocket", "BlankLeverSocket", "BlankKeySocket1"]:
		var a := cm._model.find_child(n, true, false) as Node3D
		var b := v3.find_child(n, true, false) as Node3D
		if a and b:
			b.visible = a.visible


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
	cm = c.model
	await _shot("v2")
	v3 = (load(V3) as PackedScene).instantiate()
	cm.add_child(v3)
	cm._model.visible = false
	_paint(v3)
	var scr := v3.find_child("Screen", true, false) as MeshInstance3D
	scr.set_surface_override_material(0, cm._screen.get_surface_override_material(0))
	# at rest the fold lever is down
	(v3.find_child("FoldLever", true, false) as Node3D).position = (v3.find_child("FoldLo", true, false) as Node3D).position
	await _frames(4)
	await _shot("v3")
	# posed
	var stick := v3.find_child("Stick", true, false) as Node3D
	stick.rotation = Vector3(-0.5 * 0.6, 0.5 * 0.7, 0.0)
	var fire := v3.find_child("Fire", true, false) as Node3D
	fire.position.z -= 0.12
	(v3.find_child("FireGuard", true, false) as Node3D).rotation.x = -0.9
	var lever := v3.find_child("FoldLever", true, false) as Node3D
	lever.position = (v3.find_child("FoldHi", true, false) as Node3D).position
	var up := v3.find_child("LayerUp", true, false) as Node3D
	up.rotation.x = 0.28
	_glow("FireGlow", Color(0.6, 0.18, 0.04))
	_glow("FireSign", Color(0.5, 0.2, 0.05))
	for k in 5:
		_glow("FoldLamp%dGlow" % (k + 1), Color(0.55, 0.35, 1.0) * 1.4)
	_glow("HullLampGlow", Color(1.0, 0.12, 0.05) * 1.5)
	for n in ["LayerUpPlate1", "LayerUpSign", "LayerDownSign", "ChartGlow", "ViewGlow", "LaunchGlow"]:
		_glow(n, Color(0.1, 0.45, 0.42))
	_glow("LayerUpPlate0", Color(0.2, 0.9, 0.84))
	await _frames(4)
	await _shot("v3_posed")
	quit()
