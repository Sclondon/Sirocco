class_name NoticeProjector
extends Control
## The notice projector (the user, 2026-12-23: "The only thing up top should be a little projector model, and it
## projects little hologram popup notifications, for any of the world notifications"): a small ceramic and bronze
## device hung from the top edge, centred (tools/build_projector.py, assets/models/projector.glb), drawn like the
## flight console (its own little world in a SubViewport, the console's one unshaded shader, redrawn only when its
## lens light changes). A notice lights the lens, a short beam opens downward and a small hologram card unfolds from
## it (shaders/holo_screen.gdshader, the event box's program, drawn with its UVs turned over so it unfolds from the
## top): an icon or emblem and a short line in the subject's colour. It holds, folds back up, and the next comes.
## Never takes a touch, never pauses the game. FlightOverlay feeds it (every passing note in flight).
##
## The rules (the coordinator, 2026-12-23):
##   one card at a time, never a stack; urgent ones first, an urgent `cut` one (Shield down) folds whatever is open
##   at once; the same notice never twice in a row; at most MAX_WAIT waiting (the least important dropped); one out
##   of date when its turn comes (its `stale`) is dropped; money and goods are summed (`push_sum`): several within a
##   moment are one card, and while it is open a new one of its kind counts its number up; everything waits while an
##   encounter box is open or flight is not shown (docked, the chart).
##
## push(parts, c, {urgent, key, hold, stale, rank, cut}): parts as FlightOverlay's notes, [["emblem", f, alpha],
## ["icon", key, c], ["arrow", c], ["shield", c], ["caret", up, c], ["text", words, c], ["beacon"] (the chart's
## distress beacon, pulsing), ["toward", world_pos, c] (an arrow turning live to where that point lies from the ship:
## up is dead ahead, right is to starboard, as the chase camera sees it)]. `distress(pos)` is the distress notice.

const MODEL := "res://assets/models/projector.glb"
const ATLAS := "res://assets/console/projector_atlas.png"
const CONSOLE_SHADER := "res://shaders/console.gdshader"
const HOLO := preload("res://shaders/holo_screen.gdshader")
const SHINE := {"ceramic": 0.12, "bronze": 0.6}

const DEVICE_PX := 66.0  # the device's picture width on screen, in pixels, whatever the screen (the device ~55 of it)
const RENDER_K := 2.0    # its picture is drawn at this many texels a pixel
const LENS_AT := 0.86    # the lens's foot, as a share of the picture's height
const BEAM_PX := 20.0    # the beam's length on screen in pixels
const CARD_H := 84.0     # the card's height in UI units (one row: icon 52, words 36); two rows of words 128
const CARD_H2 := 128.0
const CARD_PAD := 22.0
## The ornate frame (the encounter box's, holo_screen shape 2; a785's settings for a card this tall): the ogee arch's
## rise over the card's top edge and the scooped corners' radius (units), the outer glow round the glass (px)
const ARCH := 12.0
const NOTCH := 12.8
const GLOW_PX := 8.0
const FS := 36
const EMB := 52.0
const GAP := 12.0
const MIN_PPU := 0.5 # the card is scaled up so a UI unit is at least this many pixels (held sideways ~0.3)
const MAX_WAIT := 3
const SUM_WINDOW := 2.0 # a sum may still join the open card this long after it opened (s)
const COUNT_TIME := 0.45 # a summed number counts up to its new value over this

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
var _hold := T_HOLD
var _last_key := ""
var _lens_k := -1.0 # what the device was last drawn with
var _lens_col := Color()
var _col := Icon.AMBER
var _shown := 0.0 # a summed card's number as drawn (counts toward _cur.n)
var _count_from := 0.0
var _count_t := 1.0
var held := false # set from outside (tools); also held while an encounter box is open or flight is hidden


func _init() -> void:
	name = "NoticeProjector"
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


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## A notice. opts: urgent (to the front), cut (also folds what is open at once), key (repeats: the words by
## default), hold (s on show), stale (s after which it is dropped unshown), rank (which goes when too many wait:
## lowest first; urgent ones count 10).
func push(parts: Array, c: Color, opts := {}) -> void:
	var key := String(opts.get("key", str(parts)))
	if not _cur.is_empty() and String(_cur["key"]) == key and _t < _fold_at():
		return
	for q: Dictionary in _queue:
		if String(q["key"]) == key:
			return
	var urgent := bool(opts.get("urgent", false))
	var item := {"parts": parts, "c": c, "urgent": urgent, "key": key, "hold": float(opts.get("hold", T_HOLD)),
		"stale": float(opts.get("stale", 30.0)), "rank": 10 if urgent else int(opts.get("rank", 1)), "t": _now()}
	_enqueue(item)
	if bool(opts.get("cut", false)) and not _cur.is_empty() and not bool(_cur["urgent"]):
		_t = maxf(_t, _fold_at()) # (the open card folds now)


## Money or goods: icon, a signed number and the words after it ("+40", "+3 Salt"). Summed with one of the same
## icon and words waiting, or counted into the open card if it opened within SUM_WINDOW and is not folding.
func push_sum(icon: String, n: int, rest: String, c: Color) -> void:
	var sk := icon + "|" + rest
	if not _cur.is_empty() and String(_cur.get("sum", "")) == sk and _t < _open_at() + T_OPEN + SUM_WINDOW:
		_cur["n"] = int(_cur["n"]) + n
		_count_from = _shown
		_count_t = 0.0
		_hold = maxf(_hold, _t - _open_at() - T_OPEN + 1.4) # (holds on long enough to read the new sum)
		return
	for q: Dictionary in _queue:
		if String(q.get("sum", "")) == sk:
			q["n"] = int(q["n"]) + n
			q["t"] = _now()
			return
	_enqueue({"sum": sk, "icon": icon, "n": n, "rest": rest, "c": c, "urgent": false, "key": "sum|" + sk + str(_now()),
		"hold": T_HOLD, "stale": 20.0, "rank": 0, "t": _now()})


func _enqueue(item: Dictionary) -> void:
	if bool(item["urgent"]):
		var i := 0
		while i < _queue.size() and bool(_queue[i]["urgent"]):
			i += 1
		_queue.insert(i, item)
	else:
		_queue.append(item)
	while _queue.size() > MAX_WAIT: # (no backlog: the least important, the oldest of those, goes)
		var drop := 0
		for i in _queue.size():
			if int(_queue[i]["rank"]) < int(_queue[drop]["rank"]):
				drop = i
		_queue.remove_at(drop)


## The distress notice (acd1e's Derelicts): the chart's beacon, the words, an arrow to the signal. Not urgent, but
## ahead of passing notes; a second signal heard while one waits replaces it.
func distress(pos: Vector3, text := "Distress signal") -> void:
	var c := MapUI.DISTRESS
	for q: Dictionary in _queue:
		if String(q["key"]) == "distress":
			q["parts"] = [["beacon"], ["text", text, c], ["toward", pos, c]]
			q["t"] = _now()
			return
	push([["beacon"], ["text", text, c], ["toward", pos, c]], c, {"key": "distress", "rank": 3, "stale": 20.0, "hold": 3.4})


## The projector of a game's flight HUD (made on first use), or null without one (tools).
static func of(m: Main) -> NoticeProjector:
	if m == null or m.hud == null or m.hud.overlay == null or not is_instance_valid(m.hud.overlay):
		return null
	return m.hud.overlay._pj()


## The simple form: an Icon key and a line of words.
func push_line(icon: String, text: String, c: Color, opts := {}) -> void:
	var parts: Array = [["icon", icon, c]]
	if text != "":
		parts.append(["text", text, c])
	var o := opts.duplicate()
	o["key"] = icon + "|" + text
	push(parts, c, o)


## Waiting notices (not the one on show).
func waiting() -> int:
	return _queue.size()


func busy() -> bool:
	return not _cur.is_empty() or not _queue.is_empty()


## The card's rect on the canvas while one is out (Markers moves a label off it), else an empty rect.
func card_rect() -> Rect2:
	if not _card.visible:
		return Rect2()
	return _card.get_global_rect()


## The whole beat of one notice at time t (tools: frames of the opening).
func show_at(parts: Array, c: Color, t: float) -> void:
	_queue.clear()
	_cur = {"parts": parts, "c": c, "urgent": false, "key": "show", "hold": T_HOLD}
	_start(_cur)
	_t = t
	_step(0.0)


func _sum_parts(q: Dictionary, v: float) -> Array:
	var n := int(round(v))
	var t := ("+%d" % n if n > 0 else "%d" % n) + String(q["rest"])
	return [["icon", String(q["icon"]), q["c"]], ["text", t, q["c"]]]


func _start(q: Dictionary) -> void:
	_col = q["c"]
	_hold = float(q.get("hold", T_HOLD))
	if q.has("sum"):
		_shown = float(q["n"])
		_count_t = 1.0
		q["parts"] = _sum_parts(q, _shown)
	(_row as _Row).set_parts(q["parts"])
	_layout()


func _open_at() -> float:
	return T_LENS + T_BEAM


func _fold_at() -> float:
	return _open_at() + T_OPEN + _hold


func _process(delta: float) -> void:
	_layout()
	var waiting_now := held or not is_visible_in_tree() or (main != null and main.state == Main.S.POPUP)
	if _cur.is_empty():
		if waiting_now or _queue.is_empty():
			_lens_to(0.0)
			return
		var now := _now()
		while not _queue.is_empty():
			var q: Dictionary = _queue.pop_front()
			if now - float(q["t"]) > float(q["stale"]):
				continue # (out of date)
			if String(q["key"]) == _last_key:
				continue
			_cur = q
			break
		if _cur.is_empty():
			return
		_last_key = String(_cur["key"])
		_t = 0.0
		_start(_cur)
	if waiting_now and _t < _open_at(): # (not yet open: put back and wait)
		_queue.push_front(_cur)
		_cur = {}
		_set_open(0.0, 0.0)
		_lens_to(0.0)
		return
	if waiting_now and _t < _fold_at(): # (open when a box came up: fold it now; the box is what matters)
		_t = _fold_at()
	if _cur.has("sum") and _count_t < 1.0:
		_count_t = minf(1.0, _count_t + delta / COUNT_TIME)
		_shown = lerpf(_count_from, float(_cur["n"]), _ease(_count_t))
		(_row as _Row).set_parts(_sum_parts(_cur, _shown))
	_step(delta)


func _step(delta: float) -> void:
	_t += delta
	var open_at := _open_at()
	var fold_at := _fold_at()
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
			card = minf(card, 1.0 - f)
			beam = minf(beam, 1.0 - f)
	else:
		lens = clampf(1.0 - (_t - fold_at - T_FOLD) / T_REST, 0.0, 1.0)
	_set_open(_ease(beam), _ease(card))
	_lens_to(lens)
	if card > 0.0 and _row.live():
		_row.main = main
		_row.queue_redraw() # (the beacon pulses, the arrow turns with the ship)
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


## How far down it reaches (its lamp, and a note's card while one is out): DeskSwap slides it that far up.
func foot() -> float:
	var y := _tex.position.y + _tex.size.y
	if _card.visible:
		y = maxf(y, _holo.position.y + (_card.position.y + _card.size.y) * _holo.scale.y)
	return y + 6.0


## Pixels per UI unit, and the device's place: top centre, below any notch.
func _layout() -> void:
	var vw := get_viewport_rect().size.x
	var ppu := maxf(float(DisplayServer.window_get_size().x) / maxf(vw, 1.0), 0.01)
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
	var room := (vw - 40.0) / z - CARD_PAD * 2.0
	var row := _row as _Row
	row.room = room
	var cw := minf(row.width() + CARD_PAD * 2.0, room + CARD_PAD * 2.0)
	var ch := CARD_H2 if row.two_rows() else CARD_H
	var top := BEAM_PX / ppu / z
	_beam.position = Vector2(-cw * 0.5, -2.0)
	_beam.size = Vector2(cw, top + 2.0 + NOTCH * 0.5) # (into the glass between the scooped corners: no gap)
	(_beam as _Beam).src_w = w * 0.18 / z
	_card.position = Vector2(-cw * 0.5, top)
	_card.size = Vector2(cw, ch)
	_clip.position = _card.position
	_clip.size.x = cw
	_row.position = Vector2(CARD_PAD, 0)
	_row.size = Vector2(cw - CARD_PAD * 2.0, ch)


## The beam: a fan from the lens (narrow, at the top) down to the card's upper edge. Drawn as thin slices, each a
## near-rectangle, so UV.x runs 0..1 straight across at every height and both edges fade alike (one quad of a
## trapezoid is two triangles that each bend UV.x their own way: one side came out stepped, the other hard).
class _Beam extends Control:
	const SLICES := 10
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
		_m.set_shader_parameter(&"col", Color(col, 0.9))
		var cx := size.x * 0.5
		var white := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
		var foot := size.x - NOTCH * 2.0 # (meets the card's top edge between its scooped corners)
		for i in SLICES:
			var a := float(i) / SLICES
			var b := float(i + 1) / SLICES
			var wa := lerpf(src_w, foot, a) * 0.5
			var wb := lerpf(src_w, foot, b) * 0.5
			var ya := size.y * a
			var yb := size.y * b
			# the holo beam's source is UV.y 1: the lens, at the top here
			draw_polygon(PackedVector2Array([Vector2(cx - wa, ya), Vector2(cx + wa, ya), Vector2(cx + wb, yb),
				Vector2(cx - wb, yb)]), white, PackedVector2Array([Vector2(0, 1.0 - a), Vector2(1, 1.0 - a),
				Vector2(1, 1.0 - b), Vector2(0, 1.0 - b)]))


## The card's glass in the encounter box's ornate frame (holo_screen shape 2: an ogee arch with lobes and buds over
## its top edge, scooped corners, a faint lattice in the arch), unfolding downward from its top: the quad is drawn only
## as far down as it has opened, its UVs cut to match (the shader's own unfold runs upward, the wrong way here).
class _Card extends Control:
	var k := 0.0
	var col := Icon.AMBER
	var _m: ShaderMaterial

	func _init() -> void:
		_m = ShaderMaterial.new()
		_m.shader = HOLO
		_m.set_shader_parameter(&"mode", 0.0)
		_m.set_shader_parameter(&"glass", 0.72)
		_m.set_shader_parameter(&"shape", 2.0)
		_m.set_shader_parameter(&"arch_w", 0.18)
		_m.set_shader_parameter(&"bright", 1.0)
		_m.set_shader_parameter(&"open", 1.0)
		material = _m

	func _draw() -> void:
		if k <= 0.0:
			return
		_m.set_shader_parameter(&"col", col)
		# the rect grown by the glow each side and the arch on top; the shader's sizes in px
		var zk := maxf(get_viewport().get_final_transform().x.x * get_global_transform_with_canvas().get_scale().x, 0.01)
		var g := GLOW_PX / zk
		var sz := size + Vector2(2.0 * g, 2.0 * g + ARCH)
		var o := Vector2(-g, -g - ARCH)
		_m.set_shader_parameter(&"px", sz * zk)
		_m.set_shader_parameter(&"pad", GLOW_PX)
		_m.set_shader_parameter(&"arch", ARCH * zk)
		_m.set_shader_parameter(&"notch", NOTCH * zk)
		var h := sz.y * clampf(k, 0.0, 1.0)
		var pts := PackedVector2Array([o, o + Vector2(sz.x, 0), o + Vector2(sz.x, h), o + Vector2(0, h)])
		var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, k), Vector2(0, k)])
		draw_polygon(pts, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), uvs)


## The card's contents in a row, centred: emblems, icons, an arrow, a caret or shield, words. A row too wide for the
## card breaks its last words onto a second line (never smaller than 0.85 of its size).
class _Row extends Control:
	var parts: Array = []
	var room := 600.0
	var main: Main
	var _icons: Array = []

	func live() -> bool:
		for p: Array in parts:
			if String(p[0]) == "beacon" or String(p[0]) == "toward":
				return true
		return false

	func set_parts(p: Array) -> void:
		var same := p.size() == parts.size()
		if same:
			for i in p.size():
				if String(p[i][0]) != String(parts[i][0]) or (String(p[i][0]) == "icon" and String(p[i][1]) != String(parts[i][1])):
					same = false
		parts = p
		if not same:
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
			"emblem", "icon", "beacon":
				return EMB
			"text":
				return Fonts.display().get_string_size(String(p[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, Fonts.dsize(FS)).x
		return 34.0

	func _one_w() -> float:
		var w := 0.0
		for p: Array in parts:
			w += _part_w(p) + GAP
		return maxf(w - GAP, 40.0)

	## Too wide for one row even at 0.85: the last words wrap.
	func two_rows() -> bool:
		return _one_w() * 0.85 > room and not parts.is_empty() and String(parts[-1][0]) == "text"

	func width() -> float:
		if not two_rows():
			return _one_w()
		var lines := _split()
		var lead := _one_w() - _part_w(parts[-1])
		var font := Fonts.display() # (notices: words; their figures fall back to the text face)
		return lead + maxf(font.get_string_size(lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, Fonts.dsize(FS)).x,
			font.get_string_size(lines[1], HORIZONTAL_ALIGNMENT_LEFT, -1, Fonts.dsize(FS)).x)

	## The last words in two lines, broken at the space nearest the middle.
	func _split() -> Array:
		var t := String(parts[-1][1])
		var mid := t.length() / 2
		var best := -1
		for i in t.length():
			if t[i] == " " and (best < 0 or absi(i - mid) < absi(best - mid)):
				best = i
		if best < 0:
			return [t, ""]
		return [t.substr(0, best), t.substr(best + 1)]

	func _draw() -> void:
		var two := two_rows()
		var w := width()
		var k := minf(1.0, room / w)
		var font := Fonts.display()
		var x := (size.x - w * k) * 0.5
		var cy := size.y * 0.5
		var n := 0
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
				"beacon":
					MapUI.draw_beacon(self, Vector2(x + EMB * k * 0.5, cy), EMB * k * 0.36)
				"toward": # where the point lies from the ship's nose, turned onto the card (up = ahead)
					var c: Color = p[2]
					var o := Vector2(x + 17.0 * k, cy)
					var v := Vector2(0, -1)
					if main != null and main.ship != null:
						var d: Vector3 = Vector3(p[1]) - main.ship.global_position
						var fw: Vector3 = main.ship.forward()
						fw.y = 0.0
						if fw.length() > 0.01:
							fw = fw.normalized()
							var rt := Vector3(-fw.z, 0.0, fw.x)
							var g := Vector2(d.dot(rt), -d.dot(fw))
							if g.length() > 0.01:
								v = g.normalized()
					var sd := v.orthogonal()
					var tip := o + v * 15.0 * k
					var foot := o - v * 13.0 * k
					draw_line(foot, tip - v * 8.0 * k, c, 4.0 * k, true)
					draw_colored_polygon(PackedVector2Array([tip, tip - v * 12.0 * k + sd * 9.0 * k, tip - v * 12.0 * k - sd * 9.0 * k]), c)
				"arrow":
					var c: Color = p[1]
					var a := Vector2(x + 4.0 * k, cy)
					var b := Vector2(x + 30.0 * k, cy)
					draw_line(a, b - Vector2(6.0 * k, 0), c, 4.0 * k, true)
					draw_colored_polygon(PackedVector2Array([b, b + Vector2(-11, -8) * k, b + Vector2(-11, 8) * k]), c)
				"caret": # standing up (green) or down (red)
					var up := bool(p[1])
					var c: Color = p[2]
					var u := Vector2(0, -10.0 if up else 10.0) * k
					var o := Vector2(x + 17.0 * k, cy)
					draw_polyline(PackedVector2Array([o - u + Vector2(-12, 0) * k, o + u, o - u + Vector2(12, 0) * k]), c, 5.0 * k, true)
				"shield":
					var c: Color = p[1]
					var o := Vector2(x + 17.0 * k, cy)
					draw_colored_polygon(PackedVector2Array([o + Vector2(-12, -14) * k, o + Vector2(12, -14) * k,
						o + Vector2(12, 0) * k, o + Vector2(0, 15) * k, o + Vector2(-12, 0) * k]), Color(c, 0.85))
				"text":
					var c: Color = p[2]
					var col := c.lightened(0.25)
					if two and p == parts[-1]:
						var lines := _split()
						draw_string(font, Vector2(x, cy - 4.0 * k), lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(Fonts.dsize(FS) * k), col)
						draw_string(font, Vector2(x, cy + FS * k * 0.95), lines[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(Fonts.dsize(FS) * k), col)
					else:
						draw_string(font, Vector2(x, cy + FS * k * 0.36), String(p[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(Fonts.dsize(FS) * k), col)
			x += (_part_w(p) + GAP) * k
