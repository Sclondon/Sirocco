extends Node3D
## The shipyard builder (its own scene, not in the game yet): the ship turns in the middle, the parts tray runs along
## the bottom. Pick a part (tap, or drag it up out of the tray): the sockets it fits light up; tap one (or drop on
## it) to put the part on. Tap a part on the ship to take it off, with whatever is on it. Mirror (on by default)
## places and removes left/right pairs together. Undo steps back. Drag the ship to turn it, pinch or wheel to zoom.
## Args after --: --ship=<name in shipyard/ships>, --select=<part>, --yaw=<deg>, --shot=<png> (save and quit).

const Parts := preload("res://shipyard/scripts/parts.gd")
const ShipPlan := preload("res://shipyard/scripts/ship_plan.gd")
const Tray := preload("res://shipyard/scripts/tray.gd")
const SHIPS_DIR := "res://shipyard/ships/"
const USER_DIR := "user://shipyard/"
const BAR_MAX := {"hold": 100.0, "tank": 30.0, "hull": 260.0, "speed": 60.0, "guns": 30.0, "burn": 5.0}
const BAR_ICON := {"hold": "crate", "tank": "fuel", "hull": "hull", "speed": "engine", "guns": "fire", "burn": "fuel"}
const BAR_COL := {"hold": Color(0.95, 0.78, 0.45), "tank": Color(1.0, 0.6, 0.25), "hull": Color(0.8, 0.8, 0.75),
	"speed": Color(0.55, 0.85, 1.0), "guns": Color(1.0, 0.4, 0.32), "burn": Color(0.95, 0.35, 0.2)}
const TEAL := Color(0.35, 1.0, 0.9)
const GOLD := Color(1.0, 0.8, 0.35)
const GREY := Color(0.42, 0.42, 0.42)

var plan := ShipPlan.new()
var mirror := true
var selected := ""
var undo_stack := []
var examples := [] # file paths
var example_i := -1

var cam: Camera3D
var ship_root: Node3D
var markers: Node3D
var yaw := 35.0
var pitch := -18.0
var dist := 22.0
var focus := Vector3.ZERO
var idle := 0.0
var _part_nodes := {} # id -> {mi, tri}
var _marker_list := [] # [{node, id, socket, pos}]
var _hot := -1

var ui: CanvasLayer
var tray: Control
var bars := {}
var mirror_btn: Button
var ghost: TextureRect
var thumbs := {}
var _drag_part := ""
var _touches := {}
var _pinch0 := 0.0
var _dist0 := 0.0
var _press := Vector2.ZERO
var _press_moved := 0.0
var _pressing := false
var _args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1]
	yaw = float(_args.get("yaw", yaw))
	_build_world()
	_build_ui()
	await _make_thumbs()
	_list_examples()
	var want := String(_args.get("ship", ""))
	if want != "":
		for i in examples.size():
			if examples[i].get_file().get_basename() == want:
				_load_example(i)
	elif not examples.is_empty():
		_load_example(0)
	if _args.has("select"):
		_select(String(_args["select"]))
	if _args.has("shot"):
		for i in 20:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(String(_args["shot"]))
		get_tree().quit()


# ---------------------------------------------------------------- world

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://assets/sky/sky.png")
	sky.sky_material = pano
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.34, 0.33)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_lights(self)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	ship_root = Node3D.new()
	add_child(ship_root)
	markers = Node3D.new()
	add_child(markers)


static func _lights(at: Node) -> void:
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.94, 0.86)
	key.light_energy = 1.25
	key.rotation_degrees = Vector3(-40, 35, 0)
	at.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.62, 0.64, 0.72)
	fill.light_energy = 0.45
	fill.rotation_degrees = Vector3(-15, -130, 0)
	at.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.85, 0.8, 0.9)
	rim.light_energy = 0.6
	rim.rotation_degrees = Vector3(-60, 170, 0)
	at.add_child(rim)


func _process(delta: float) -> void:
	idle += delta
	if idle > 2.0 and _drag_part == "" and _touches.size() < 2:
		yaw += delta * 12.0
	_place_cam()
	var t := Time.get_ticks_msec() / 1000.0
	for i in _marker_list.size():
		var m: Dictionary = _marker_list[i]
		var hot := i == _hot
		var k := 0.75 + 0.25 * sin(t * 5.0 + i)
		var c := (GOLD if hot else TEAL) * (1.6 if hot else k * 1.2)
		if not m["room"]:
			c = GREY
		m["node"].visible = true
		(m["ring"].material_override as StandardMaterial3D).albedo_color = c
		(m["dot"].material_override as StandardMaterial3D).albedo_color = c * 0.8
		m["node"].scale = Vector3.ONE * (1.25 if hot else 1.0)
	if _drag_part != "" and ghost.visible:
		pass


func _place_cam() -> void:
	var b := Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0))
	cam.position = focus + b * Vector3(0, 0, dist)
	cam.look_at(focus, Vector3.UP)


func _rebuild() -> void:
	for c in ship_root.get_children():
		c.queue_free()
	_part_nodes.clear()
	for id in plan.nodes:
		var n: Dictionary = plan.nodes[id]
		var arr := Parts.baked_arrays(n["part"], n["xf"])
		var mesh := Parts.mesh_of(arr)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		ship_root.add_child(mi)
		_part_nodes[id] = {"mi": mi, "tri": mesh.generate_triangle_mesh()}
	for row in plan.glow_rows():
		var g := EngineGlow.new()
		ship_root.add_child(g)
		g.setup(row)
		g.power = 0.55
	if not plan.is_empty():
		var bb := plan.bounds()
		focus = bb.get_center()
		# fit the ship into the narrower of the view's two angles (portrait: the width); its box's longest side,
		# not the diagonal, so a long ship fills the frame instead of floating small in it
		var r := maxf(bb.size.x, maxf(bb.size.y, bb.size.z)) * 0.5 * 0.9
		var vs := get_viewport().get_visible_rect().size
		var half_v := deg_to_rad(cam.fov * 0.5)
		var half_h := atan(tan(half_v) * vs.x / vs.y)
		dist = clampf(r / sin(minf(half_v, half_h)) , 6.0, 120.0)
	_refresh_markers()
	_refresh_stats()


func _refresh_markers() -> void:
	for c in markers.get_children():
		c.queue_free()
	_marker_list.clear()
	_hot = -1
	if selected == "" or plan.is_empty():
		return
	for e in plan.open_for(selected):
		var id: int = e[0]
		var s: Dictionary = e[1]
		var xf := plan.socket_xf(id, s)
		var r: float = {"S": 0.42, "M": 0.72, "L": 1.12}[s["size"]]
		# no room: the part (or its mirrored twin) would run into another part; shown grey, can't be used
		var room := plan.room(selected, id, s["name"], mirror)
		var col := TEAL if room else GREY
		var node := Node3D.new()
		node.transform = xf
		markers.add_child(node)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = r * 1.0
		tm.outer_radius = r * 1.22
		tm.rings = 16
		tm.ring_segments = 4
		ring.mesh = tm
		ring.position = Vector3(0, 0.06, 0)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col
		mat.no_depth_test = true
		mat.render_priority = 3
		ring.material_override = mat
		node.add_child(ring)
		var dot := Fx.sprite("glow", col, r * (2.2 if room else 1.2))
		dot.position = Vector3(0, 0.15, 0)
		node.add_child(dot)
		(dot.material_override as StandardMaterial3D).no_depth_test = true
		_marker_list.append({"node": node, "ring": ring, "dot": dot, "id": id, "socket": s["name"], "pos": xf.origin,
			"room": room})


func _refresh_stats() -> void:
	var st := plan.stats()
	for k in bars:
		var v: float = st.get(k, 0.0)
		var fill: ColorRect = bars[k]
		var w: float = fill.get_meta("w")
		fill.size.x = w * clampf(v / float(BAR_MAX[k]), 0.0, 1.0)
	if tray == null:
		return
	var ok := {}
	for p in Parts.ORDER:
		ok[p] = (Parts.PARTS[p]["kind"] == "body") if plan.is_empty() else not plan.open_for(p).is_empty()
	tray.allowed = ok
	tray.queue_redraw()


# ---------------------------------------------------------------- actions

func _push_undo() -> void:
	undo_stack.append(plan.to_dict())
	if undo_stack.size() > 60:
		undo_stack.pop_front()


func _undo() -> void:
	if undo_stack.is_empty():
		return
	plan.from_dict(undo_stack.pop_back())
	_rebuild()


func _select(p: String) -> void:
	selected = p
	tray.selected = p
	tray.queue_redraw()
	if p != "" and plan.is_empty() and Parts.PARTS[p]["kind"] == "body":
		_push_undo()
		plan.attach(p, -1, "", false)
		_rebuild()
		return
	_refresh_markers()


func _put_on(mi: int) -> void:
	var m: Dictionary = _marker_list[mi]
	_push_undo()
	plan.attach(selected, m["id"], m["socket"], mirror)
	_rebuild()


func _take_off(id: int) -> void:
	if plan.nodes[id]["parent"] < 0 and plan.nodes.size() > 1:
		return # the root body holds everything: clear the ship instead
	_push_undo()
	plan.remove(id, mirror)
	_rebuild()


func _clear() -> void:
	if plan.is_empty():
		return
	_push_undo()
	plan.nodes.clear()
	_rebuild()


func _list_examples() -> void:
	examples.clear()
	for dir in [SHIPS_DIR, USER_DIR]:
		var d := DirAccess.open(dir)
		if d == null:
			continue
		var names := Array(d.get_files())
		names.sort()
		for f in names:
			if f.ends_with(".json"):
				examples.append(dir + f)


func _load_example(i: int) -> void:
	if examples.is_empty():
		return
	example_i = posmod(i, examples.size())
	_push_undo()
	plan.load_file(examples[example_i])
	_rebuild()


func _save() -> void:
	if plan.is_empty():
		return
	var n := 1
	while FileAccess.file_exists(USER_DIR + "ship_%02d.json" % n):
		n += 1
	plan.ship_name = "ship_%02d" % n
	plan.save_file(USER_DIR + "ship_%02d.json" % n)
	_list_examples()


# ---------------------------------------------------------------- input on the ship view

func _marker_near(sp: Vector2, radius: float) -> int:
	var best := -1
	var bd := radius
	for i in _marker_list.size():
		var p: Vector3 = _marker_list[i]["pos"]
		if not _marker_list[i]["room"] or cam.is_position_behind(p):
			continue
		var d := cam.unproject_position(p).distance_to(sp)
		if d < bd:
			bd = d
			best = i
	return best


func _part_at(sp: Vector2) -> int:
	var from := cam.project_ray_origin(sp)
	var dir := cam.project_ray_normal(sp)
	var best := -1
	var bd := INF
	for id in _part_nodes:
		var tm: TriangleMesh = _part_nodes[id]["tri"]
		var hit: Dictionary = tm.intersect_ray(from, dir)
		if not hit.is_empty():
			var d := from.distance_to(hit["position"])
			if d < bd:
				bd = d
				best = id
	return best


func _vp_px(e_pos: Vector2) -> Vector2:
	return e_pos # unhandled input arrives in viewport (canvas) space already


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var st := e as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		if _touches.size() == 2:
			var ps := _touches.values()
			_pinch0 = (ps[0] as Vector2).distance_to(ps[1])
			_dist0 = dist
	elif e is InputEventScreenDrag:
		var sd := e as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() == 2 and _pinch0 > 0.0:
			var ps := _touches.values()
			var now := (ps[0] as Vector2).distance_to(ps[1])
			dist = clampf(_dist0 * _pinch0 / maxf(now, 1.0), 6.0, 120.0)
			_press_moved = 999.0
	elif e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			dist = maxf(6.0, dist * 0.9)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			dist = minf(120.0, dist * 1.1)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressing = true
				_press = mb.position
				_press_moved = 0.0
				idle = 0.0
			elif _pressing:
				_pressing = false
				if _press_moved < 16.0:
					_tap(mb.position)
	elif e is InputEventMouseMotion and _pressing and _touches.size() < 2:
		var mm := e as InputEventMouseMotion
		_press_moved += mm.relative.length()
		if _press_moved >= 16.0:
			yaw -= mm.relative.x * 0.35
			pitch = clampf(pitch - mm.relative.y * 0.3, -80.0, 80.0)
			idle = 0.0


func _tap(sp: Vector2) -> void:
	if selected != "":
		var mi := _marker_near(sp, 70.0)
		if mi >= 0:
			_put_on(mi)
			return
		for m in _marker_list:
			if not m["room"] and not cam.is_position_behind(m["pos"]) and cam.unproject_position(m["pos"]).distance_to(sp) < 70.0:
				return # a grey socket: no room there, and the tap must not take off the part under it
	var id := _part_at(sp)
	if id >= 0:
		_take_off(id)
	elif selected != "":
		_select("")


# a part lifted out of the tray: follow the finger, drop on the nearest lit socket
func _on_lifted(part: String, at: Vector2) -> void:
	_drag_part = part
	ghost.texture = thumbs.get(part)
	ghost.visible = true
	ghost.position = at - ghost.size * 0.5
	if plan.is_empty() and Parts.PARTS[part]["kind"] == "body":
		_drag_part = ""
		ghost.visible = false


func _input(e: InputEvent) -> void:
	if _drag_part == "":
		return
	if e is InputEventMouseMotion:
		var p := (e as InputEventMouseMotion).position
		ghost.position = p - ghost.size * 0.5 - Vector2(0, 90)
		_hot = _marker_near(p - Vector2(0, 90), 110.0)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and not (e as InputEventMouseButton).pressed:
		if _hot >= 0:
			_put_on(_hot)
		_drag_part = ""
		ghost.visible = false
		_hot = -1
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16
	top.offset_right = -16
	top.offset_top = 16
	top.offset_bottom = 112
	top.add_theme_constant_override("separation", 12)
	ui.add_child(top)
	var b_undo := Icon.button("back")
	b_undo.pressed.connect(_undo)
	top.add_child(b_undo)
	mirror_btn = Button.new()
	mirror_btn.custom_minimum_size = Vector2(96, 96)
	mirror_btn.focus_mode = Control.FOCUS_NONE
	mirror_btn.toggle_mode = true
	mirror_btn.button_pressed = true
	var mi := MirrorIcon.new()
	mi.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mi.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mirror_btn.add_child(mi)
	mirror_btn.toggled.connect(func(on: bool) -> void:
		mirror = on
		mi.on = on
		mi.queue_redraw())
	top.add_child(mirror_btn)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var b_prev := Icon.button("left")
	b_prev.pressed.connect(func() -> void: _load_example(example_i - 1))
	top.add_child(b_prev)
	var b_next := Icon.button("right")
	b_next.pressed.connect(func() -> void: _load_example(example_i + 1))
	top.add_child(b_next)
	var b_save := Icon.button("check")
	b_save.pressed.connect(_save)
	top.add_child(b_save)
	var b_clear := Icon.button("cross")
	b_clear.pressed.connect(_clear)
	top.add_child(b_clear)
	# stats: icon + bar, two columns of three, under the top bar
	var grid := GridContainer.new()
	grid.columns = 2
	grid.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	grid.offset_left = 24
	grid.offset_right = -24
	grid.offset_top = 128
	grid.offset_bottom = 128 + 3 * 50
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(grid)
	for k in ["hold", "hull", "tank", "guns", "speed", "burn"]:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		var ic := Icon.make(BAR_ICON[k], 40, BAR_COL[k])
		row.add_child(ic)
		var back := ColorRect.new()
		back.color = Color(0.1, 0.08, 0.07, 0.8)
		back.custom_minimum_size = Vector2(0, 18)
		back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(back)
		var fill := ColorRect.new()
		fill.color = BAR_COL[k]
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(fill)
		fill.set_meta("w", 1.0)
		back.resized.connect(func() -> void:
			fill.set_meta("w", back.size.x)
			fill.size.y = back.size.y
			_refresh_stats())
		if k == "burn":
			var dn := Icon.make("tri_down", 22, BAR_COL[k])
			dn.position = Vector2(26, 22)
			ic.add_child(dn)
		grid.add_child(row)
		bars[k] = fill
	tray = Tray.new()
	tray.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	tray.offset_top = -200
	ui.add_child(tray)
	tray.picked.connect(_select)
	tray.lifted.connect(_on_lifted)
	ghost = TextureRect.new()
	ghost.size = Vector2(150, 150)
	ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.modulate = Color(1, 1, 1, 0.85)
	ghost.visible = false
	ui.add_child(ghost)


## Part thumbnails, rendered once in one small viewport of its own.
func _make_thumbs() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(200, 200)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	_lights(vp)
	# the tray's pictures get the same soft fill as the ship view (lights alone left them nearly black)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.6, 0.58)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.25
	we.environment = env
	vp.add_child(we)
	var c := Camera3D.new()
	c.fov = 30.0
	vp.add_child(c)
	var mi := MeshInstance3D.new()
	vp.add_child(mi)
	var list := []
	for p in Parts.ORDER:
		mi.mesh = Parts.mesh_of(Parts.baked_arrays(p, Transform3D.IDENTITY))
		var bb := mi.mesh.get_aabb()
		var r := bb.size.length() * 0.5
		var b := Basis.from_euler(Vector3(deg_to_rad(-25), deg_to_rad(35.0 if Parts.PARTS[p]["kind"] == "engine" else -140.0), 0))
		c.position = bb.get_center() + b * Vector3(0, 0, r / tan(deg_to_rad(15)) * 1.05)
		c.look_at(bb.get_center(), Vector3.UP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var tex := ImageTexture.create_from_image(vp.get_texture().get_image())
		thumbs[p] = tex
		list.append({"part": p, "kind": Parts.PARTS[p]["kind"], "tex": tex})
	vp.queue_free()
	tray.set_items(list)


class MirrorIcon extends Control:
	var on := true

	func _draw() -> void:
		var s := size
		var c := Color(1.0, 0.82, 0.55) if on else Color(0.45, 0.4, 0.35)
		var m := s.x * 0.5
		draw_line(Vector2(m, s.y * 0.14), Vector2(m, s.y * 0.86), c, maxf(2.0, s.x * 0.04))
		draw_colored_polygon(PackedVector2Array([Vector2(m - s.x * 0.08, s.y * 0.25), Vector2(m - s.x * 0.08, s.y * 0.75),
			Vector2(s.x * 0.16, s.y * 0.5)]), c)
		draw_colored_polygon(PackedVector2Array([Vector2(m + s.x * 0.08, s.y * 0.25), Vector2(m + s.x * 0.08, s.y * 0.75),
			Vector2(s.x * 0.84, s.y * 0.5)]), c if on else Color(c, 0.4))
