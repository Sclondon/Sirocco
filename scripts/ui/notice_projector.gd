class_name NoticeProjector
extends Control
## The notice projector (the user, 2026-12-23: "The only thing up top should be a little projector model, and it
## projects little hologram popup notifications, for any of the world notifications"): a small ceramic and bronze
## device hung from the top edge, centred (tools/build_projector.py, assets/models/projector.glb), drawn like the
## flight console (its own little world in a SubViewport, the console's one unshaded shader, redrawn only when its
## lens light changes). A notice lights the lens, a short beam opens downward and a small hologram card unfolds from
## it (shaders/holo_screen.gdshader, the event box's program, drawn with its UVs turned over so it unfolds from the
## top): an icon or emblem and a short line in the subject's colour. It holds, folds back up, and the next comes.
## Notices queue one at a time: urgent first, the same one never twice in a row. Never takes a touch, never pauses.
## Waits while an encounter box (Main's POPUP state) is open.
##
## push(parts, c, urgent): parts as FlightOverlay's notes, [["emblem", f, alpha], ["icon", key], ["arrow", c],
## ["shield", c], ["text", words, c]].

const MODEL := "res://assets/models/projector.glb"
const ATLAS := "res://assets/console/projector_atlas.png"
const CONSOLE_SHADER := "res://shaders/console.gdshader"
const HOLO := preload("res://shaders/holo_screen.gdshader")
const SHINE := {"ceramic": 0.12, "bronze": 0.6}

const DEVICE_PX := 66.0  # the device's drawn width on screen, in pixels, whatever the screen
const RENDER_K := 2.0    # its picture is drawn at this many texels a pixel
const LENS_AT := 0.86    # the lens's foot, as a share of the picture's height
const BEAM_PX := 20.0    # the beam's length on screen in pixels
const CARD_H := 84.0     # the card's height in UI units (its row: icon 52, words 36)
const CARD_PAD := 22.0
const FS := 36
const EMB := 52.0
const GAP := 12.0
const MIN_PPU := 0.5 # the card is scaled up so a UI unit is at least this many pixels (held sideways ~0.3)

# a notice's beats, in seconds
const T_LENS := 0.12
const T_BEAM := 0.22
const T_OPEN := 0.3
const T_HOLD := 2.6
const T_FOLD := 0.28
const T_REST := 0.25

var main: Main
var _vp: SubViewport
var _model: Node3D
var _lens: ShaderMaterial
var _tex: TextureRect
var _holo: Control
var _beam: Control
var _card: Control
var _clip: Control
var _row: Control
var _queue: Array = []
var _cur: Dictionary = {}
var _t := 0.0
var _last_key := ""
var _lens_k := -1.0 # what the device was last drawn with
var _lens_col := Color()
var _col := Icon.AMBER
var held := false # set from outside (tools); also held while an encounter box is open


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_vp.size = Vector2i(132, 66)
	_model = (load(MODEL) as PackedScene).instantiate()
	_vp.add_child(_model)
	var cam := _model.find_children("*", "Camera3D", true, false)[0] as Camera3D
	cam.keep_aspect = Camera3D.KEEP_HEIGHT # (glTF carries the vertical field of view)
	cam.current = true
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_CLEAR_COLOR
	_vp.add_child(world)
	add_child(_vp)
	_paint()
	_holo = Control.new() # (the beam and card, about the lens: scaled up held sideways)
	_holo.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_holo)
	_beam = _Beam.new()
	_beam.mouse_filter = MOUSE_FILTER_IGNORE
	_holo.add_child(_beam)
	_card = _Card.new()
	_card.mouse_filter = MOUSE_FILTER_IGNORE
	_holo.add_child(_card)
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = MOUSE_FILTER_IGNORE
	_holo.add_child(_clip)
	_row = _Row.new()
	_row.mouse_filter = MOUSE_FILTER_IGNORE
	_clip.add_child(_row)
	_tex = TextureRect.new()
	_tex.texture = _vp.get_texture()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_tex)
	_set_open(0.0, 0.0)


func _paint() -> void:
	var shader: Shader = load(CONSOLE_SHADER)
	var atlas: Texture2D = load(ATLAS)
	var shared := {}
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var own := String(mesh.name).ends_with("Glow")
		for s in mesh.mesh.get_surface_count():
			var named := mesh.mesh.surface_get_material(s).resource_name
			var m: ShaderMaterial = shared.get(named)
			if m == null or own:
				m = ShaderMaterial.new()
				m.shader = shader
				m.set_shader_parameter(&"atlas", atlas)
				m.set_shader_parameter(&"shine", SHINE.get(named, 0.3))
				if not own:
					shared[named] = m
			mesh.set_surface_override_material(s, m)
			if own:
				_lens = m


## A notice. `key` tells repeats apart (the words by default): the same notice is never shown twice in a row.
func push(parts: Array, c: Color, urgent := false, key := "") -> void:
	if key == "":
		key = str(parts)
	if (not _cur.is_empty() and String(_cur["key"]) == key):
		return
	for q: Dictionary in _queue:
		if String(q["key"]) == key:
			return
	var item := {"parts": parts, "c": c, "urgent": urgent, "key": key}
	if urgent:
		var i := 0
		while i < _queue.size() and bool(_queue[i]["urgent"]):
			i += 1
		_queue.insert(i, item)
	else:
		_queue.append(item)


## The simple form: an Icon key and a line of words.
func push_line(icon: String, text: String, c: Color, urgent := false) -> void:
	var parts: Array = [["icon", icon, c]]
	if text != "":
		parts.append(["text", text, c])
	push(parts, c, urgent, icon + "|" + text)


func busy() -> bool:
	return not _cur.is_empty() or not _queue.is_empty()


## The whole beat of one notice at time t (tools: frames of the opening).
func show_at(parts: Array, c: Color, t: float) -> void:
	_queue.clear()
	_cur = {"parts": parts, "c": c, "urgent": false, "key": "show"}
	_start(_cur)
	_t = t
	_step(0.0)


func _start(q: Dictionary) -> void:
	_col = q["c"]
	(_row as _Row).set_parts(q["parts"])
	_row.queue_redraw()
	_layout()


func _process(delta: float) -> void:
	_layout()
	var waiting := held or (main != null and main.state == Main.S.POPUP)
	if _cur.is_empty():
		if waiting or _queue.is_empty():
			_lens_to(0.0)
			return
		_cur = _queue.pop_front()
		_last_key = String(_cur["key"])
		_t = 0.0
		_start(_cur)
	if waiting and _t < T_LENS + T_BEAM: # (not yet open: put back and wait)
		_queue.push_front(_cur)
		_cur = {}
		_set_open(0.0, 0.0)
		_lens_to(0.0)
		return
	_step(delta)


func _step(delta: float) -> void:
	_t += delta
	var open_at := T_LENS + T_BEAM
	var fold_at := open_at + T_OPEN + T_HOLD
	var end := fold_at + T_FOLD + T_REST
	var lens := 0.0
	var beam := 0.0
	var card := 0.0
	if _t < T_LENS:
		lens = _t / T_LENS
	elif _t < fold_at + T_FOLD:
		lens = 1.0
		beam = clampf((_t - T_LENS) / T_BEAM, 0.0, 1.0)
		card = clampf((_t - open_at) / T_OPEN, 0.0, 1.0)
		if _t > fold_at:
			var f := (_t - fold_at) / T_FOLD
			card = 1.0 - f
			beam = 1.0 - f
	else:
		lens = clampf(1.0 - (_t - fold_at - T_FOLD) / T_REST, 0.0, 1.0)
	_set_open(_ease(beam), _ease(card))
	_lens_to(lens)
	if _t >= end:
		_cur = {}
		_set_open(0.0, 0.0)


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


func _lens_to(k: float) -> void:
	k = snappedf(k, 0.02)
	if k == _lens_k and _col == _lens_col:
		return
	_lens_k = k
	_lens_col = _col
	if _lens != null:
		var c := Color(_col.r, _col.g, _col.b) * k
		_lens.set_shader_parameter(&"glow", Vector3(c.r, c.g, c.b) * 0.9)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _set_open(beam: float, card: float) -> void:
	(_beam as _Beam).k = beam
	(_beam as _Beam).col = _col
	_beam.visible = beam > 0.01
	_beam.queue_redraw()
	(_card as _Card).k = card
	(_card as _Card).col = _col
	_card.visible = card > 0.01
	_card.queue_redraw()
	_clip.visible = card > 0.01
	_clip.size.y = _card.size.y * card
	_row.modulate.a = clampf(card * 1.6 - 0.4, 0.0, 1.0)


## Pixels per UI unit, and the device's place: top centre, below any notch.
func _layout() -> void:
	var ppu := maxf(float(DisplayServer.window_get_size().x) / maxf(get_viewport_rect().size.x, 1.0), 0.01)
	var vw := get_viewport_rect().size.x
	var safe := 0.0
	var win := DisplayServer.window_get_size()
	var sa := DisplayServer.get_display_safe_area()
	if OS.has_feature("mobile") and sa.size.y > 0 and sa.size.y < win.y:
		safe = sa.position.y / ppu
	var w := DEVICE_PX / ppu
	var h := w * 0.5
	_tex.position = Vector2((vw - w) * 0.5, safe)
	_tex.size = Vector2(w, h)
	var px := Vector2i(int(ceil(DEVICE_PX * RENDER_K)), int(ceil(DEVICE_PX * RENDER_K * 0.5)))
	if _vp.size != px:
		_vp.size = px
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var z := maxf(1.0, MIN_PPU / ppu)
	_holo.position = Vector2(vw * 0.5, safe + h * LENS_AT)
	_holo.scale = Vector2(z, z)
	var cw := minf((_row as _Row).width() + CARD_PAD * 2.0, (vw - 40.0) / z)
	var top := BEAM_PX / ppu / z
	_beam.position = Vector2(-cw * 0.5, -2.0)
	_beam.size = Vector2(cw, top + 6.0)
	(_beam as _Beam).src_w = w * 0.18 / z
	_card.position = Vector2(-cw * 0.5, top)
	_card.size = Vector2(cw, CARD_H)
	_clip.position = _card.position
	_clip.size.x = cw
	_row.position = Vector2.ZERO
	_row.size = _card.size
	(_row as _Row).room = cw - CARD_PAD * 2.0


## The beam: a fan from the lens (narrow, at the top) down to the card's upper edge.
class _Beam extends Control:
	var k := 0.0
	var col := Icon.AMBER
	var src_w := 10.0
	var _m: ShaderMaterial

	func _init() -> void:
		_m = ShaderMaterial.new()
		_m.shader = HOLO
		_m.set_shader_parameter(&"mode", 1.0)
		material = _m

	func _draw() -> void:
		_m.set_shader_parameter(&"open", k)
		_m.set_shader_parameter(&"col", Color(col, 0.85))
		var cx := size.x * 0.5
		var pts := PackedVector2Array([Vector2(cx - src_w * 0.5, 0), Vector2(cx + src_w * 0.5, 0),
			Vector2(size.x - 4.0, size.y), Vector2(4.0, size.y)])
		# the holo beam grows from UV.y 1 (its source) toward 0: the lens is at 1 here
		var uvs := PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
		draw_polygon(pts, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), uvs)


## The card's glass, unfolding downward from its top edge (the shader unfolds from UV.y 1, so its UVs are turned over).
class _Card extends Control:
	var k := 0.0
	var col := Icon.AMBER
	var _m: ShaderMaterial

	func _init() -> void:
		_m = ShaderMaterial.new()
		_m.shader = HOLO
		_m.set_shader_parameter(&"mode", 0.0)
		_m.set_shader_parameter(&"glass", 0.72)
		material = _m

	func _draw() -> void:
		_m.set_shader_parameter(&"open", k)
		_m.set_shader_parameter(&"col", col)
		_m.set_shader_parameter(&"px", size) # (in UI units: lines ~1.3 px, corner brackets short on a small card)
		var pts := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)])
		var uvs := PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
		draw_polygon(pts, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), uvs)


## The card's contents in a row, centred: emblems, icons, an arrow or shield, words.
class _Row extends Control:
	var parts: Array = []
	var room := 600.0
	var _icons: Array = []

	func set_parts(p: Array) -> void:
		parts = p
		for ic in _icons:
			ic.queue_free()
		_icons.clear()
		for q: Array in parts:
			if String(q[0]) == "icon":
				var ic := Icon.make(String(q[1]), EMB, q[2] if q.size() > 2 else Icon.AMBER)
				ic.mouse_filter = MOUSE_FILTER_IGNORE
				add_child(ic)
				_icons.append(ic)
		queue_redraw()

	func _part_w(p: Array) -> float:
		match String(p[0]):
			"emblem", "icon":
				return EMB
			"text":
				return Skins.font().get_string_size(String(p[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
		return 34.0

	func width() -> float:
		var w := 0.0
		for p: Array in parts:
			w += _part_w(p) + GAP
		return maxf(w - GAP, 40.0)

	func _draw() -> void:
		var w := width()
		var n := 0
		var k := minf(1.0, room / w)
		var font := Skins.font()
		var x := (size.x - w * k) * 0.5
		var cy := size.y * 0.5
		for p: Array in parts:
			match String(p[0]):
				"emblem":
					var f := int(p[1])
					if f >= 0:
						var tex := GoodsCard.throne_tex() if f == Data.EMPEROR else GoodsCard.atlas()
						var src := Rect2(GoodsCard.THRONE_SMALL) if f == Data.EMPEROR else Rect2(GoodsCard.emblem_small_rect(f))
						if tex != null:
							draw_texture_rect_region(tex, Rect2(Vector2(x, cy - EMB * k * 0.5), Vector2(EMB, EMB) * k), src,
								Color(1, 1, 1, float(p[2])))
				"icon":
					var ic: Control = _icons[n]
					n += 1
					ic.scale = Vector2(k, k)
					ic.position = Vector2(x, cy - EMB * k * 0.5)
				"arrow":
					var c: Color = p[1]
					var a := Vector2(x + 4.0 * k, cy)
					var b := Vector2(x + 30.0 * k, cy)
					draw_line(a, b - Vector2(6.0 * k, 0), c, 4.0 * k, true)
					draw_colored_polygon(PackedVector2Array([b, b + Vector2(-11, -8) * k, b + Vector2(-11, 8) * k]), c)
				"shield":
					var c: Color = p[1]
					var o := Vector2(x + 17.0 * k, cy)
					draw_colored_polygon(PackedVector2Array([o + Vector2(-12, -14) * k, o + Vector2(12, -14) * k,
						o + Vector2(12, 0) * k, o + Vector2(0, 15) * k, o + Vector2(-12, 0) * k]), Color(c, 0.85))
				"text":
					var t := String(p[1])
					var c: Color = p[2]
					var at := Vector2(x, cy + FS * k * 0.36)
					draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(FS * k), c.lightened(0.25))
			x += (_part_w(p) + GAP) * k
