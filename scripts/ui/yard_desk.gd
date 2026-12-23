class_name YardDesk
extends Control
## The shipyard and ships pages in the 3D trade desk's make (the user's yes, 2026-12-23, through the coordinator: "so
## they match the 3D trade desk"). The desk stays below on every page (its three keys, the globe, the crest's coin and
## money, leave); the tray, where the hand lies on the trade page, is the page's own work surface.
## mode 1, the shipyard: your ship as a hologram over the open planet, slowly turning, its part slots as roundels on its
## projector's ring (fitted ones lit). The parts this port sells lie in the tray as plates (symbol, name, price; short
## of money: dimmed, the price red). A tap on one shows it on the ship (its roundel in the next free slot) with its one
## plain line on the deal line; accept buys it. A tap on a fitted roundel: its line and what it sells back for; accept
## sells it.
## mode 2, ships: one hull at a time as a large hologram (arrows or a swipe for the next), its name on a cartouche, four
## gauges in the tray against yours (hold, shield, speed, guns), the price on the deal line; accept buys it. Hulls not
## sold here: a dark outline, with where they are sold.
## DeskHook asks keys_at() where leave and accept stand, can_accept() and accept(); leave() first drops a pick.
## Built in small steps (build_step, as TradeExchange). Layout and look Claude's picks (a first look for the user).

const ON := true # false: PortUI's old parts and ships pages
const HOLO := preload("res://shaders/hologram.gdshader")
const BRONZE := Color(0.93, 0.7, 0.38)
const INK := Color(1.0, 0.88, 0.62)
const TEAL := Color(0.45, 0.97, 0.87)
const PLATE_H := 112.0
const SPIN := 0.25 # rad/s

var port: PortUI
var mode := 1
var _phase := 0
const _PHASES := 3

var _vp: SubViewport
var _cam: Camera3D
var _view: TextureRect
var _pivot: Node3D
var _spin: Node3D
var _model: Node3D
var _mats: Array = []
var _shown := -2 # the hull on the hologram (-2 none)
var _locked := false
var _tray: Control # the plates (shipyard) or gauges (ships), over the desk's tray
var _plates: Array = [] # _Plate
var _gauges: _Gauges
var _over: _Over # drawn over the hologram: the slots' roundels, the cartouche, the line's words
var _prev_b: Button
var _next_b: Button
var _sel := "" # a part picked: "buy:<id>" or "sell:<id>"
var _hulls: Array[int] = [] # every hull shown on the ships page (for sale here first, then the rest)
var _at := 0 # the hull shown (index into _hulls)
var _sig: Array = []
var _holo_r := Rect2() # (local) the hologram's area
var _line_y := 0.0 # (local) the deal line's height
var _top := 0.0 # (local) the screen's top, past the page's own (the hologram stands over the world above the page)
var _swipe_x := INF


func _init(m: int) -> void:
	mode = m
	name = "Shipyard" if m == 1 else "Ships"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func built() -> bool:
	return _phase >= _PHASES


func build_step(usec: int) -> bool:
	var t0 := Time.get_ticks_usec()
	while _phase < _PHASES:
		match _phase:
			0:
				_build_view()
			1:
				_build_over()
			2:
				_build_tray()
		_phase += 1
		if Time.get_ticks_usec() - t0 >= usec:
			break
	return built()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree() and not built():
		build_step(1 << 40)
	if what == NOTIFICATION_VISIBILITY_CHANGED and _vp != null:
		# hidden: the view holds no picture (as the desk's views)
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
		if not is_visible_in_tree():
			_vp.size = Vector2i(2, 2)
			_sig = []
			_view.size = Vector2.ZERO


func _build_view() -> void:
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.size = Vector2i(2, 2)
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 4.0
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.position = Vector3(0, 1.3, 6.0)
	_cam.rotation_degrees = Vector3(-12, 0, 0)
	_cam.current = true
	_vp.add_child(_cam)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_spin = Node3D.new()
	_spin.rotation.y = 0.8
	_pivot.add_child(_spin)
	for k in 2: # the projector's disc and faint beam (HoloStage's meshes)
		var mi := MeshInstance3D.new()
		mi.mesh = HoloStage._disc_mesh() if k == 0 else HoloStage._beam_mesh()
		var m := ShaderMaterial.new()
		m.shader = HOLO
		m.set_shader_parameter("mode", 1.0 if k == 0 else 2.0)
		if k == 1:
			m.render_priority = 1
		mi.material_override = m
		mi.scale = Vector3.ONE * 3.0 if k == 0 else Vector3(3.0, 2.4, 3.0)
		mi.position.y = -1.05 if k == 0 else 0.1
		_pivot.add_child(mi)
		_mats.append(m)
	add_child(_vp)
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_on_view_input)
	add_child(_view)


func _build_over() -> void:
	_over = _Over.new()
	_over.page = self
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_over)
	if mode == 2:
		_prev_b = Icon.button("left", Vector2(84, 84))
		_next_b = Icon.button("right", Vector2(84, 84))
		for b: Button in [_prev_b, _next_b]:
			b.theme_type_variation = "RoundButton"
			b.focus_mode = Control.FOCUS_NONE
			add_child(b)
		_prev_b.pressed.connect(func() -> void: _turn(-1))
		_next_b.pressed.connect(func() -> void: _turn(1))


func _build_tray() -> void:
	_tray = Control.new()
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tray)
	if mode == 2:
		_gauges = _Gauges.new()
		_gauges.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tray.add_child(_gauges)


func _run() -> RunState:
	return port.main.run if port != null and port.main != null else null


func _desk() -> TradeDesk:
	return port.get_node_or_null("TradeDesk") as TradeDesk if port != null else null


## Opened on a port: the hulls in order (for sale here, then the rest), yours shown first.
func open_at(p: int) -> void:
	_sel = ""
	_hulls.clear()
	var run := _run()
	if run == null:
		return
	for h in Data.HULLS.size():
		if bool(Data.HULLS[h].get("retired", false)):
			continue
		if Data.for_sale_at(h, p) or h == run.kind:
			_hulls.append(h)
	for h in Data.HULLS.size():
		if not _hulls.has(h) and not bool(Data.HULLS[h].get("retired", false)):
			_hulls.append(h)
	_at = maxi(0, _hulls.find(run.kind))
	_sig = []


func _process(delta: float) -> void:
	if not built() or not is_visible_in_tree() or _run() == null or port.planet < 0:
		return
	if _hulls.is_empty():
		open_at(port.planet)
	_spin.rotation.y += delta * SPIN
	_lay()
	var run := _run()
	var sig: Array = [run.gold, run.parts.duplicate(), run.kind, _sel, _at, size, port.skin]
	if sig != _sig:
		_sig = sig
		_refresh()
	_over.queue_redraw()


## Where things stand: the hologram over the planet down to the deal line, the line just over the desk's crest, the
## tray's surface between the arch and the lip.
func _lay() -> void:
	var d := _desk()
	var inv := get_global_transform().affine_inverse()
	var w := size.x
	if d == null or not d.is_visible_in_tree():
		_holo_r = Rect2(0, 0, w, size.y * 0.55)
		_line_y = size.y * 0.6
		_tray.position = Vector2(0, size.y * 0.65)
		_tray.size = Vector2(w, size.y * 0.3)
	else:
		var dx := d.get_global_transform()
		var top := (inv * (dx * Vector2(0, d.top_y()))).y
		var arch := (inv * (dx * Vector2(d.size.x * 0.12, d.arch_y(d.size.x * 0.12)))).y
		var lip := (inv * (dx * Vector2(0, d.lip_y()))).y
		var l := (inv * (dx * Vector2(d.size.x * 0.07, 0))).x
		var r := (inv * (dx * Vector2(d.size.x * 0.93, 0))).x
		_line_y = top - 50.0
		_holo_r = Rect2(0, 0, w, _line_y - 60.0)
		var crest_foot := (inv * (dx * d.crest_rect().end)).y
		var t0 := maxf(arch + 14.0, crest_foot + 8.0)
		_tray.position = Vector2(l, t0)
		_tray.size = Vector2(r - l, maxf(40.0, lip - 12.0 - t0))
	_top = minf(0.0, (inv * Vector2(0, 40.0)).y)
	var vr := _holo_r
	if mode == 1: # (over the slots' arc)
		vr = Rect2(w * 0.04, _top, w * 0.92, maxf(40.0, _line_y - 140.0 - _top))
	else: # (under the cartouche, between the arrows)
		vr = Rect2(70.0, _top + 100.0, w - 140.0, maxf(40.0, _line_y - 24.0 - _top - 100.0))
	if _view.position != vr.position or _view.size != vr.size:
		_view.position = vr.position
		_view.size = vr.size
		var px := Vector2i(maxi(2, roundi(vr.size.x * 0.75)), maxi(2, roundi(vr.size.y * 0.75)))
		if _vp.size != px:
			_vp.size = px
		_fit()
	_over.position = Vector2.ZERO
	_over.size = size
	if mode == 2:
		var cy := _view.position.y + _view.size.y * 0.5
		_prev_b.position = Vector2(8.0, cy - 42.0)
		_next_b.position = Vector2(w - 92.0, cy - 42.0)
		_gauges.position = Vector2.ZERO
		_gauges.size = _tray.size
	else:
		_lay_plates()


## (canvas) Where the deal line's leave and accept keys stand.
func keys_at() -> Array:
	var g := get_global_transform()
	return [g * Vector2(64.0, _line_y), g * Vector2(size.x - 64.0, _line_y)]


# ---------------------------------------------------------------- the hologram

func _show_hull(h: int, locked: bool) -> void:
	if h == _shown and locked == _locked:
		return
	_shown = h
	_locked = locked
	if _model != null:
		_model.queue_free()
		_model = null
	if h < 0:
		return
	_model = Models.hull_ship(h)
	_spin.add_child(_model)
	var glow: Color = Skins.pal(port.skin)["glow"] if port.skin != "" else Color(1.0, 0.72, 0.3)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var src: Material = mi.get_active_material(0)
		var tex: Texture2D = null
		var col := Color(0.75, 0.7, 0.62)
		if src is BaseMaterial3D:
			tex = (src as BaseMaterial3D).albedo_texture
			col = (src as BaseMaterial3D).albedo_color
		if tex == null:
			var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
			img.fill(col)
			tex = ImageTexture.create_from_image(img)
		var m := ShaderMaterial.new()
		m.shader = HOLO
		m.set_shader_parameter("albedo", tex)
		m.set_shader_parameter("glow_col", glow)
		m.set_shader_parameter("bright", 0.05 if locked else 1.0) # (not sold here: its outline only)
		m.set_shader_parameter("alpha", 0.5 if locked else 0.92)
		mi.material_override = m
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("glow_col", glow)
		m.set_shader_parameter("bright", 0.45 if locked else 1.0)
	_fit()


## The ship's longest side fills most of the view, over its projector.
func _fit() -> void:
	if _model == null or _view == null:
		return
	_model.scale = Vector3.ONE
	_model.position = Vector3.ZERO
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != _spin:
			if n is Node3D:
				t = (n as Node3D).transform * t
			n = n.get_parent()
		var b := t * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	var aspect := _view.size.x / maxf(1.0, _view.size.y)
	var want := minf(_cam.size * 0.75, _cam.size * aspect * 0.8)
	var k := want / maxf(0.01, longest)
	_model.scale = Vector3.ONE * k
	_model.position = -box.get_center() * k + Vector3(0, 0.15, 0)


func _on_view_input(e: InputEvent) -> void:
	if mode != 2:
		return
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_swipe_x = (e as InputEventMouseButton).position.x
		elif _swipe_x != INF:
			var dx := (e as InputEventMouseButton).position.x - _swipe_x
			_swipe_x = INF
			if absf(dx) > 60.0:
				_turn(-1 if dx > 0.0 else 1)


func _turn(d: int) -> void:
	if _hulls.is_empty():
		return
	_at = wrapi(_at + d, 0, _hulls.size())


# ---------------------------------------------------------------- what is shown

func _refresh() -> void:
	var run := _run()
	if mode == 2:
		if _hulls.is_empty():
			return
		var h := _hulls[_at]
		_show_hull(h, not (Data.for_sale_at(h, port.planet) or h == run.kind))
		_gauges.set_hulls(run, h)
		return
	_show_hull(run.kind, false)
	var offers: Array = []
	for id: String in run.offers(port.planet):
		if not run.parts.has(id):
			offers.append(id)
	while _plates.size() < offers.size():
		var p := _Plate.new()
		p.page = self
		_tray.add_child(p)
		_plates.append(p)
	for i in _plates.size():
		var p: _Plate = _plates[i]
		p.visible = i < offers.size()
		if p.visible:
			p.id = offers[i]
			p.price = run.part_price(p.id)
			p.short = run.gold < p.price
			p.picked = _sel == "buy:" + p.id
			p.queue_redraw()
	if _sel.begins_with("buy:") and not offers.has(_sel.substr(4)):
		_sel = ""
	if _sel.begins_with("sell:") and not run.parts.has(_sel.substr(5)):
		_sel = ""


## The plates in the tray: as many columns as fit plates ~300 wide, rows down the tray.
func _lay_plates() -> void:
	var shown: Array = _plates.filter(func(p: _Plate) -> bool: return p.visible)
	if shown.is_empty():
		return
	var w := _tray.size.x
	var cols := clampi(int(w / 300.0), 1, 3)
	var gap := 10.0
	var pw := (w - gap * (cols - 1)) / cols
	var rows := ceili(float(shown.size()) / cols)
	var ph := minf(PLATE_H, (_tray.size.y - gap * (rows - 1)) / rows)
	for i in shown.size():
		var p: _Plate = shown[i]
		p.position = Vector2((i % cols) * (pw + gap), (i / cols) * (ph + gap))
		p.size = Vector2(pw, ph)


func pick(sel: String) -> void:
	_sel = "" if _sel == sel else sel


# ---------------------------------------------------------------- the desk's keys

func can_accept() -> bool:
	var run := _run()
	if run == null:
		return false
	if mode == 2:
		if _hulls.is_empty():
			return false
		var h := _hulls[_at]
		return h != run.kind and Data.for_sale_at(h, port.planet) and run.can_change_hull(h)
	if _sel.begins_with("buy:"):
		return run.can_buy_part(port.planet, _sel.substr(4))
	return _sel.begins_with("sell:")


func accept() -> void:
	if not can_accept():
		Sound.play("refused", -8.0)
		return
	var run := _run()
	if mode == 2:
		port._act(func() -> void: port.main.buy_hull(_hulls[_at]))
	elif _sel.begins_with("buy:"):
		run.buy_part(port.planet, _sel.substr(4))
		_sel = ""
		port.refresh()
	elif _sel.begins_with("sell:"):
		run.sell_part(_sel.substr(5))
		_sel = ""
		port.refresh()
	_sig = []


## Leave: a pick is dropped first; true when it was (the port stays open).
func leave() -> bool:
	if _sel != "":
		_sel = ""
		return true
	return false


# ---------------------------------------------------------------- the slots on the ship (shipyard)

## (local) The part slots' roundels: a shallow arc under the hologram's ship, over its projector.
func slot_spots() -> Array:
	var run := _run()
	var n := run.part_slots() if run != null else 0
	var out: Array = []
	var c := Vector2(size.x * 0.5, _view.position.y + _view.size.y + 40.0)
	var step := minf(116.0, size.x * 0.8 / maxf(1.0, n))
	for k in n:
		var x := (k - (n - 1) * 0.5) * step
		out.append(c + Vector2(x, -absf(x) * 0.12))
	return out


func slot_r() -> float:
	return 42.0


func _input(e: InputEvent) -> void:
	if mode != 1 or not built() or not is_visible_in_tree():
		return
	if e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var at := get_global_transform_with_canvas().affine_inverse() * (e as InputEventMouseButton).position
		var run := _run()
		var spots := slot_spots()
		for k in spots.size():
			if at.distance_to(spots[k]) <= slot_r() * 1.2 and k < run.parts.size():
				pick("sell:" + run.parts[k])
				get_viewport().set_input_as_handled()
				return


## A part for sale in the tray: a solid plate in the desk's make (bronze rim, dark glass), its symbol, name and price.
class _Plate extends Control:
	var page: YardDesk
	var id := ""
	var price := 0
	var short := false
	var picked := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			page.pick("buy:" + id)
			accept_event()

	func _draw() -> void:
		if id == "":
			return
		var a := 0.55 if short else 1.0
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.035, 0.03, 0.92)
		sb.border_color = Color(1.0, 0.86, 0.55) if picked else Color(YardDesk.BRONZE, 0.9)
		sb.set_border_width_all(4 if picked else 3)
		sb.set_corner_radius_all(int(size.y * 0.22))
		sb.shadow_color = Color(1.0, 0.7, 0.35, 0.45) if picked else Color(0, 0, 0, 0.5)
		sb.shadow_size = 10 if picked else 4
		sb.anti_aliasing = true
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		draw_rect(Rect2(size.y * 0.3, 6, size.x - size.y * 0.6, 2), Color(1, 0.9, 0.7, 0.14 * a)) # (the glass's top light)
		PartPlate.draw_roundel(self, id, Vector2(size.y * 0.5, size.y * 0.5), size.y * 0.36, a, 1.0 if picked else 0.0)
		var x := size.y * 0.98
		var nm := String(Cards.PARTS[id].name)
		var df := Fonts.display()
		var fs := Fonts.dsize(30)
		while fs > 18 and df.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - x - 10.0:
			fs -= 2
		draw_string(df, Vector2(x, size.y * 0.45), nm, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 8.0, fs, Color(YardDesk.INK, a))
		var tf := Fonts.text()
		var pfs := 30
		Icon.draw_coin(self, Vector2(x + 13.0, size.y * 0.72), 12.0, Color(1, 1, 1, a))
		var pc := Color(1.0, 0.42, 0.34) if short else Color(1.0, 0.9, 0.72)
		draw_string(tf, Vector2(x + 32.0, size.y * 0.72 + pfs * 0.34), str(price), HORIZONTAL_ALIGNMENT_LEFT, -1, pfs, pc)


## Over the page: the part slots on the ship's projector (shipyard), the hull's cartouche (ships), the deal line and its
## words.
class _Over extends Control:
	var page: YardDesk

	func _draw() -> void:
		var p := page
		if p == null or not p.built() or p._run() == null:
			return
		var run := p._run()
		var glow: Color = Skins.pal(p.port.skin)["glow"] if p.port.skin != "" else Color(1.0, 0.72, 0.3)
		var y := p._line_y
		var x0 := 120.0
		var x1 := p.size.x - 120.0
		draw_line(Vector2(x0, y), Vector2(x1, y), Color(1.0, 0.85, 0.6, 0.55), 3.0, true)
		var words := ""
		var price := 0
		var price_col := Color(1.0, 0.9, 0.72)
		if p.mode == 1:
			var spots := p.slot_spots()
			var buy := p._sel.substr(4) if p._sel.begins_with("buy:") else ""
			for k in spots.size():
				var id := run.parts[k] if k < run.parts.size() else ""
				var lit := 1.0 if id != "" else 0.0
				if id == "" and buy != "" and k == run.parts.size():
					id = buy # (the picked part, shown where it would go)
					lit = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 200.0)
				elif id != "" and p._sel == "sell:" + id:
					lit = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 200.0)
				PartPlate.draw_roundel(self, id, spots[k], p.slot_r(), 1.0 if id != "" else 0.6, lit)
			if buy != "":
				words = String(Cards.PARTS[buy].say)
			elif p._sel.begins_with("sell:"):
				var sid := p._sel.substr(5)
				words = String(Cards.PARTS[sid].say)
				price = -roundi(int(Cards.PARTS[sid].price) * RunState.PART_BACK)
				price_col = Color(0.62, 0.95, 0.5)
		else:
			var h: int = p._hulls[p._at] if not p._hulls.is_empty() else run.kind
			_cartouche(String(Data.HULLS[h]["name"]), Vector2(p.size.x * 0.5, p._top + 50.0))
			if h != run.kind and not Data.for_sale_at(h, p.port.planet):
				words = String(Data.HULLS[h].get("house", ""))
			elif h != run.kind:
				price = run.hull_cost(h)
				price_col = Color(1.0, 0.9, 0.72) if run.gold >= price else Color(1.0, 0.42, 0.34)
			var n := p._hulls.size()
			for k in n: # its place among the hulls: dots under the cartouche
				var c := Vector2(p.size.x * 0.5 + (k - (n - 1) * 0.5) * 22.0, p._top + 104.0)
				draw_circle(c, 5.0 if k == p._at else 3.5, Color(glow, 0.95 if k == p._at else 0.35), true, -1.0, true)
		var tf := Fonts.text()
		if price != 0:
			var t := ("+%d" % -price) if price < 0 else str(price)
			var fs := 44
			var tw := tf.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var cx := p.size.x * 0.5 - (tw + 34.0) * 0.5
			draw_rect(Rect2(cx - 14.0, y - 30.0, tw + 62.0, 60.0), Color(0.03, 0.025, 0.03, 0.9))
			Icon.draw_coin(self, Vector2(cx + 13.0, y), 15.0)
			draw_string_outline(tf, Vector2(cx + 34.0, y + fs * 0.34), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.7))
			draw_string(tf, Vector2(cx + 34.0, y + fs * 0.34), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, price_col)
		if words != "":
			var fs := 28
			while fs > 20 and tf.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > x1 - x0 - 20.0:
				fs -= 2
			var tw := tf.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var wy := y - 46.0 if price != 0 else y + fs * 0.34
			if price == 0:
				draw_rect(Rect2(p.size.x * 0.5 - tw * 0.5 - 14.0, y - fs * 0.75, tw + 28.0, fs * 1.5), Color(0.03, 0.025, 0.03, 0.9))
			draw_string_outline(tf, Vector2(p.size.x * 0.5 - tw * 0.5, wy), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.8))
			draw_string(tf, Vector2(p.size.x * 0.5 - tw * 0.5, wy), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.92, 0.78))

	## A name on a cartouche: a dark glass plate with a bronze rim and pointed ends, in the display face.
	func _cartouche(t: String, c: Vector2) -> void:
		var df := Fonts.display()
		var fs := Fonts.dsize(46)
		var tw := df.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var hw := tw * 0.5 + 40.0
		var hh := 32.0
		var pts := PackedVector2Array([c + Vector2(-hw - 22.0, 0), c + Vector2(-hw, -hh), c + Vector2(hw, -hh), c + Vector2(hw + 22.0, 0), c + Vector2(hw, hh), c + Vector2(-hw, hh)])
		draw_colored_polygon(pts, Color(0.05, 0.035, 0.03, 0.9))
		var ring := pts.duplicate()
		ring.append(pts[0])
		draw_polyline(ring, YardDesk.BRONZE, 3.0, true)
		var inner := PackedVector2Array()
		for q in ring:
			inner.append(c + (q - c) * Vector2(0.94, 0.78))
		draw_polyline(inner, Color(YardDesk.BRONZE, 0.35), 1.5, true)
		draw_string(df, Vector2(c.x - tw * 0.5, c.y + fs * 0.32), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, YardDesk.INK)


## Ships: four small gauges in the tray's glass, this hull against yours (hold, shield, speed, guns): a dial each, its
## arc this hull's, a bronze tick yours; the number green when better, red when worse.
class _Gauges extends Control:
	var vals: Array = [] # [this, yours, most]
	const KINDS := ["crate", "hull", "engine", "fire"]

	func set_hulls(run: RunState, h: int) -> void:
		var lv: Dictionary = run.levels
		var mine := run.kind
		vals = [
			[Data.hull_stat(h, "hold") + 15 * int(lv["hold"]), Data.hull_stat(mine, "hold") + 15 * int(lv["hold"]), 150.0],
			[Data.hull_stat(h, "hull") * RunState.SHIELD_PER_HULL + RunState.SHIELD_STEP * int(lv.get("shield", 0)),
				Data.hull_stat(mine, "hull") * RunState.SHIELD_PER_HULL + RunState.SHIELD_STEP * int(lv.get("shield", 0)), 360.0 * RunState.SHIELD_PER_HULL],
			[Data.hull_stat(h, "speed") + 9 * int(lv["engine"]), Data.hull_stat(mine, "speed") + 9 * int(lv["engine"]), 94.0],
			[Data.hull_stat(h, "guns") + 6 * int(lv["guns"]), Data.hull_stat(mine, "guns") + 6 * int(lv["guns"]), 42.0],
		]
		queue_redraw()

	func _draw() -> void:
		if vals.is_empty():
			return
		var n := vals.size()
		var w := size.x / n
		var r := minf(w * 0.36, size.y * 0.36)
		var tf := Fonts.text()
		for i in n:
			var c := Vector2(w * (i + 0.5), size.y * 0.42)
			var v: float = vals[i][0]
			var m: float = vals[i][1]
			var most: float = vals[i][2]
			var a0 := PI * 0.75
			var sweep := PI * 1.5
			draw_circle(c, r * 1.12, Color(0.04, 0.03, 0.03, 0.9), true, -1.0, true)
			draw_arc(c, r * 1.12, 0.0, TAU, 48, YardDesk.BRONZE, 2.5, true)
			draw_arc(c, r * 0.86, a0, a0 + sweep, 40, Color(1, 1, 1, 0.12), r * 0.16, true)
			var col := Color(0.62, 0.95, 0.5) if v > m else (Color(1.0, 0.45, 0.36) if v < m else YardDesk.TEAL)
			draw_arc(c, r * 0.86, a0, a0 + sweep * clampf(v / most, 0.0, 1.0), 40, col, r * 0.16, true)
			var dm := Vector2.from_angle(a0 + sweep * clampf(m / most, 0.0, 1.0))
			draw_line(c + dm * r * 0.66, c + dm * r * 1.06, YardDesk.BRONZE, 4.0, true)
			var t := str(int(v))
			var fs := int(r * 0.62)
			var tw := tf.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(tf, c + Vector2(-tw * 0.5, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			_sym(KINDS[i], c + Vector2(0, r * 1.5), r * 0.36)

	## The stat's symbol under its dial.
	func _sym(k: String, c: Vector2, s: float) -> void:
		match k:
			"crate":
				draw_rect(Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), YardDesk.INK, false, 2.5)
				draw_line(c - Vector2(s, s) * 0.5, c + Vector2(s, s) * 0.5, YardDesk.INK, 2.0, true)
			"hull":
				draw_polyline(PackedVector2Array([c + Vector2(-s * 0.5, -s * 0.5), c + Vector2(s * 0.5, -s * 0.5), c + Vector2(s * 0.45, s * 0.1), c + Vector2(0, s * 0.6), c + Vector2(-s * 0.45, s * 0.1), c + Vector2(-s * 0.5, -s * 0.5)]), YardDesk.INK, 2.5, true)
			"engine":
				for k2 in 3:
					var x := -s * 0.5 + k2 * s * 0.35
					draw_line(c + Vector2(x, s * 0.4), c + Vector2(x + s * 0.3, -s * 0.4), YardDesk.INK, 2.5, true)
			"fire":
				draw_arc(c, s * 0.42, 0.0, TAU, 24, YardDesk.INK, 2.5, true)
				draw_line(c - Vector2(s * 0.62, 0), c + Vector2(s * 0.62, 0), YardDesk.INK, 2.0, true)
				draw_line(c - Vector2(0, s * 0.62), c + Vector2(0, s * 0.62), YardDesk.INK, 2.0, true)
