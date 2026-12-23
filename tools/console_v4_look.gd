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
const ASPECT := 390.0 / 219.0 # the strip's width over its height (CAM_ASPECT in the builder)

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
	# the present touch areas, drawn over the present console
	var old := _present_zones(c)
	var over := _overlay(old)
	await _frames(2)
	await _shot("v2_touch")
	over.queue_free()
	var win := root.get_visible_rect().size # canvas units (the game stretches a base size)
	var px := Vector2(DisplayServer.window_get_size())
	var w := win.x
	# upright: the strip is the screen's width at the camera's aspect; held sideways, a third of the height, the desk's
	# ends filling the width (the camera keeps its height)
	var wide := win.x > win.y
	# held sideways: the split. The upright view is drawn at 30% of the height and cut at the two seams: the helm goes
	# to the left corner, the rack to the right, the radar's shelf to the middle, and between them the view stays open.
	# Cutting one view (not moving the parts) keeps each part's perspective as it is upright.
	var h := roundf(w / ASPECT) if not wide else roundf(win.y * 0.3)
	view = SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	var vw := w if not wide else h * ASPECT # the view's width in canvas units
	view.size = Vector2i(int(px.x * 2 * vw / w), int(px.x * 2 * h / w))
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	v4 = (load(V4) as PackedScene).instantiate()
	view.add_child(v4)
	cam = v4.find_children("*", "Camera3D", true, false)[0] as Camera3D
	cam.keep_aspect = Camera3D.KEEP_HEIGHT # glTF carries the vertical field of view
	cam.current = true
	_paint(v4)
	_glow("FireGlow", Color(0.55, 0.07, 0.02))
	# the round glass: a stand-in for ConsoleScreen's round layout (tools/console_v4_glass.gd)
	var gv := SubViewport.new()
	gv.size = Vector2i(512, 512)
	gv.transparent_bg = false
	gv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	glass = Node2D.new()
	glass.set_script(load("res://tools/console_v4_glass.gd"))
	gv.add_child(glass)
	root.add_child(gv)
	var scr := _node("Screen") as MeshInstance3D
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/console.gdshader")
	sm.set_shader_parameter(&"atlas", gv.get_texture())
	scr.set_surface_override_material(0, sm)
	_node("FoldLever").position = _node("FoldLo").position
	var layer := CanvasLayer.new()
	layer.layer = 5
	root.add_child(layer)
	rect = TextureRect.new() # the strip as drawn upright (held sideways: not shown, its place for the sums)
	rect.texture = view.get_texture()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.position = Vector2(0, win.y - h)
	rect.size = Vector2(vw, h)
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	layer.add_child(rect)
	if wide:
		rect.visible = false
		await _frames(2)
		# the seams' places in the view (Godot: x, up, -y of Blender), at mid depth
		var k := Vector2(vw / view.size.x, h / view.size.y)
		cut_l = cam.unproject_position(Vector3(-1.5, 0.3, -0.3)).x * k.x
		cut_r = cam.unproject_position(Vector3(1.5, 0.3, -0.3)).x * k.x
		for piece in [[0.0, cut_l, 0.0], [cut_l, cut_r, w / 2 - (cut_r - cut_l) / 2], [cut_r, vw, w - (vw - cut_r)]]:
			var at := AtlasTexture.new()
			at.atlas = view.get_texture()
			at.region = Rect2(piece[0] / k.x, 0, (piece[1] - piece[0]) / k.x, view.size.y)
			var tr := TextureRect.new()
			tr.texture = at
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_SCALE
			tr.position = Vector2(piece[2], win.y - h)
			tr.size = Vector2(piece[1] - piece[0], h)
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			layer.add_child(tr)
		split_w = w
		print("SPLIT cuts %.0f %.0f of %.0f" % [cut_l, cut_r, vw])
	c.self_modulate = Color(1, 1, 1, 0)
	c.pops.visible = false
	print("STRIP %dx%d = %.1f%% of the screen's height" % [w, h, 100.0 * h / win.y])
	await _frames(6)
	await _shot("v4")
	var new := _v4_zones()
	for k in old:
		if new.has(k):
			print("TOUCH %-8s now %-26s v4 %s" % [k, _size(old[k]), _size(new[k])])
	over = _overlay(new)
	await _frames(2)
	await _shot("v4_touch")
	over.queue_free()
	# in use
	_node("Stick").rotation = Vector3(-0.3, 0.0, -0.35)
	_node("Fire").translate_object_local(Vector3(0, -0.07, 0)) # pressed in
	_node("FoldLever").position = _node("FoldHi").position
	_node("LayerUp").rotation.x = 0.25
	glass.set("sweep", 2.4)
	glass.queue_redraw()
	_glow("FireGlow", Color(1.0, 0.25, 0.06) * 1.3)
	for k in 5:
		_glow("FoldLamp%dGlow" % (k + 1), Color(0.55, 0.35, 1.0) * 1.4)
	for g in [["Hull", 3, Color(1.0, 0.55, 0.15)], ["Fuel", 2, Color(1.0, 0.9, 0.6)], ["Fold", 4, Color(0.55, 0.35, 1.0)]]:
		for k in g[1]:
			_glow("Gauge%s%d" % [g[0], k + 1], g[2] * 1.3)
		_glow("Gauge%sSign" % g[0], g[2] * 0.6)
	for n in ["LayerDownSign", "ChartGlow", "ViewGlow", "LaunchGlow"]:
		_glow(n, Color(0.1, 0.45, 0.42))
	_glow("LayerUpSign", Color(0.2, 0.9, 0.84))
	await _frames(6)
	await _shot("v4_use")
	# a hail on the glass
	glass.set("mode", "hail")
	glass.queue_redraw()
	await _frames(4)
	await _shot("v4_hail")
	quit()


# ---------------------------------------------------------------- touch areas

var cam: Camera3D
var glass: Node2D


var cut_l := 0.0
var cut_r := 0.0
var split_w := 0.0 # the screen's width when split, else 0


func _proj(p: Vector3) -> Vector2:
	var q := cam.unproject_position(p) * (rect.size / Vector2(view.size))
	if split_w > 0.0:
		if q.x > cut_r:
			q.x = split_w - (rect.size.x - q.x)
		elif q.x > cut_l:
			q.x += split_w / 2 - (cut_r + cut_l) / 2
	return q + rect.position


## The present console's touch areas (console.gd _touch): keys are circles of 0.36 px-per-metre, the stick takes the
## helm housing grown by 0.2, the lever a band 0.4 either side of its line, fire the rest of the rack.
func _present_zones(c: Console) -> Dictionary:
	var px := c.model.px_per_metre()
	var z := {}
	for k in ["Dock", "Leave", "Chart", "View", "Launch"]:
		z[{"Dock": "Chart", "Leave": "View", "Chart": "LayerDown", "View": "LayerUp", "Launch": "Launch"}[k]] = \
				["circle", c.point(k), 0.36 * px]
	z["Stick"] = ["rect", c.housing("Helm").grow(0.2 * px)]
	var hi := c.point("FoldHi")
	var lo := c.point("FoldLo")
	z["Lever"] = ["rect", Rect2(hi.x - 0.4 * px, hi.y - 0.35 * px, 0.8 * px, lo.y - hi.y + 0.7 * px)]
	var rack := c.housing("Rack").grow(0.2 * px)
	z["Fire"] = ["rect", Rect2(rack.position, Vector2(z["Lever"][1].position.x - rack.position.x, rack.size.y))]
	z["Screen"] = ["rect", c.housing("Screen")]
	return z


## v4's: keys and rockers circles of R_KEY metres on the desk round their pivots; the stick everything left of the
## rockers; the lever a band R_LEVER either side of its line from the grip at rest to the grip thrown; fire the rack
## between the seam and the lever band; the glass its circle.
const R_KEY := 0.45
const R_LEVER := 0.5


func _v4_zones() -> Dictionary:
	var z := {}
	var right := Vector3(1, 0, 0)
	for k in ["Chart", "View", "Launch", "LayerDown", "LayerUp"]:
		var p := _node(k).global_position
		z[k] = ["circle", _proj(p), _proj(p + right * R_KEY).distance_to(_proj(p))]
	var top := rect.position.y
	var bottom := rect.position.y + rect.size.y
	var edge := _proj(Vector3(-1.55, 0.25, 0.85)).x # the helm's seam (the rockers' circles are taken first)
	if split_w > 0.0:
		edge = cut_l
	z["Stick"] = ["rect", Rect2(rect.position.x, top - 20, edge - rect.position.x, bottom - top + 20)]
	var lo := _proj(_node("FoldLo").global_position)
	var grip := _grip_top()
	var half := _proj(_node("FoldLo").global_position + right * R_LEVER).x - lo.x
	z["Lever"] = ["rect", Rect2(lo.x - half, grip.y - 0.55 * half, half * 2, lo.y - grip.y + 1.05 * half)]
	var seam := _proj(Vector3(1.55, 0.25, 0.85)).x
	# fire: the whole rack but the lever's band and the launch key (both taken first)
	var right_end := rect.position.x + rect.size.x
	if split_w > 0.0:
		seam = split_w - (rect.size.x - cut_r)
		right_end = split_w
	z["Fire"] = ["rect", Rect2(seam, top - 20, right_end - seam, bottom - top + 20)]
	var sn := _node("Screen") as MeshInstance3D
	var g := sn.get_aabb()
	var sc := _proj(sn.global_transform * g.get_center())
	# the glass and its collar (taps on the collar go to the glass)
	z["Screen"] = ["circle", sc, 1.55 * _proj(sn.global_transform * (g.get_center() + Vector3(g.size.x * 0.5, 0, 0))).distance_to(sc)]
	return z


func _grip_top() -> Vector2:
	# the lever's grip at its highest on screen, thrown or not
	var gr := _node("FoldGrip") as MeshInstance3D
	var lever := _node("FoldLever")
	var at := lever.position
	var best := Vector2(0, 1e9)
	for spot in ["FoldLo", "FoldHi"]:
		lever.position = _node(spot).position
		var q := _proj(gr.global_transform * gr.get_aabb().get_center())
		if q.y < best.y:
			best = q
	lever.position = at
	return best


func _size(z: Array) -> String:
	if z[0] == "circle":
		return "circle r %.0f (%.0f)" % [z[2], PI * z[2] * z[2]]
	var r: Rect2 = z[1]
	return "rect %.0f x %.0f (%.0f)" % [r.size.x, r.size.y, r.get_area()]


func _overlay(zones: Dictionary) -> Node:
	var layer := CanvasLayer.new()
	layer.layer = 20
	root.add_child(layer)
	var ctl := Control.new()
	ctl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ctl)
	var cols := {"Stick": Color(0.2, 0.9, 1.0), "Fire": Color(1.0, 0.3, 0.2), "Lever": Color(0.7, 0.4, 1.0),
			"Screen": Color(1.0, 0.8, 0.2), "Chart": Color(0.3, 1.0, 0.4), "View": Color(0.3, 1.0, 0.4),
			"LayerDown": Color(1.0, 1.0, 1.0), "LayerUp": Color(1.0, 1.0, 1.0), "Launch": Color(1.0, 0.5, 0.9)}
	var font := ThemeDB.fallback_font
	ctl.draw.connect(func() -> void:
		for k in ["Stick", "Fire", "Lever", "Screen", "Chart", "View", "Launch", "LayerDown", "LayerUp"]:
			if not zones.has(k):
				continue
			var z: Array = zones[k]
			var col: Color = cols.get(k, Color.WHITE)
			if z[0] == "circle":
				ctl.draw_circle(z[1], z[2], Color(col, 0.18))
				ctl.draw_arc(z[1], z[2], 0.0, TAU, 40, col, 2.0, true)
				ctl.draw_string(font, z[1] + Vector2(-z[2], 4), k, HORIZONTAL_ALIGNMENT_CENTER, z[2] * 2, 11, col)
			else:
				var r: Rect2 = z[1]
				ctl.draw_rect(r, Color(col, 0.12))
				ctl.draw_rect(r, col, false, 2.0)
				ctl.draw_string(font, r.position + Vector2(4, 14), k, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col))
	layer.set_meta("ctl", ctl)
	return layer
