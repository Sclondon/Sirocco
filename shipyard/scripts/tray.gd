extends Control
## The parts tray along the bottom of the builder: thumbnails in a row, grouped by kind. A sideways drag scrolls it
## (with a little glide), a tap picks a part, a drag upward lifts the part out to drop it on a socket.

signal picked(part: String)
signal lifted(part: String, at: Vector2)

const CELL := 150.0
const GAP := 14.0
const GROUP_GAP := 34.0
const KIND_COL := {"body": Color(0.85, 0.72, 0.5), "cockpit": Color(0.75, 0.62, 1.0), "engine": Color(1.0, 0.55, 0.28),
	"weapon": Color(1.0, 0.35, 0.3), "wing": Color(0.6, 0.8, 0.85), "utility": Color(0.55, 0.85, 0.6)}

var items := [] # [{part, kind, tex, x}]
var selected := ""
var allowed := {} # part -> bool (can go on now)
var scroll := 0.0
var _vel := 0.0
var _down := false
var _moved := 0.0
var _start := Vector2.ZERO
var _last := Vector2.ZERO
var _press_item := -1
var _lift_done := false


func set_items(list: Array) -> void:
	items = list
	var x := GAP
	var kind := ""
	for it in items:
		if kind != "" and it["kind"] != kind:
			x += GROUP_GAP
		kind = it["kind"]
		it["x"] = x
		x += CELL + GAP
	queue_redraw()


func content_w() -> float:
	return 0.0 if items.is_empty() else float(items[-1]["x"]) + CELL + GAP


func _max_scroll() -> float:
	return maxf(0.0, content_w() - size.x)


func _item_at(p: Vector2) -> int:
	var top := (size.y - CELL) * 0.5
	for i in items.size():
		var x: float = items[i]["x"] - scroll
		if p.x >= x and p.x <= x + CELL and p.y >= top - 10 and p.y <= top + CELL + 10:
			return i
	return -1


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN or mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll = clampf(scroll + (60.0 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -60.0), 0.0, _max_scroll())
			queue_redraw()
			accept_event()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_down = true
			_moved = 0.0
			_vel = 0.0
			_start = mb.position
			_last = mb.position
			_press_item = _item_at(mb.position)
			_lift_done = false
		else:
			if _down and _moved < 18.0 and _press_item >= 0 and not _lift_done:
				selected = "" if selected == items[_press_item]["part"] else String(items[_press_item]["part"])
				picked.emit(selected)
				queue_redraw()
			_down = false
		accept_event()
	elif e is InputEventMouseMotion and _down:
		var mm := e as InputEventMouseMotion
		var d := mm.position - _last
		_last = mm.position
		_moved += d.length()
		var total := mm.position - _start
		if not _lift_done and _press_item >= 0 and total.y < -40.0 and absf(total.y) > absf(total.x) * 1.2:
			_lift_done = true
			_down = false
			selected = String(items[_press_item]["part"])
			picked.emit(selected)
			lifted.emit(selected, get_global_transform_with_canvas() * mm.position)
			queue_redraw()
		elif not _lift_done:
			scroll = clampf(scroll - d.x, 0.0, _max_scroll())
			_vel = -d.x / maxf(get_process_delta_time(), 0.001)
			queue_redraw()
		accept_event()


func _process(delta: float) -> void:
	if not _down and absf(_vel) > 5.0:
		scroll = clampf(scroll + _vel * delta, 0.0, _max_scroll())
		_vel *= pow(0.02, delta)
		if scroll <= 0.0 or scroll >= _max_scroll():
			_vel = 0.0
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.045, 0.05, 0.92))
	draw_line(Vector2(0, 1), Vector2(size.x, 1), Color(0.75, 0.5, 0.28, 0.8), 3.0)
	var top := (size.y - CELL) * 0.5
	for it in items:
		var x: float = it["x"] - scroll
		if x > size.x or x + CELL < 0:
			continue
		var r := Rect2(x, top, CELL, CELL)
		var col: Color = KIND_COL.get(it["kind"], Color.WHITE)
		var ok: bool = allowed.get(it["part"], true)
		var bg := Color(0.13, 0.11, 0.1) if it["part"] != selected else Color(0.3, 0.22, 0.12)
		draw_rect(r, bg)
		draw_rect(Rect2(x, top + CELL - 8, CELL, 8), col * Color(1, 1, 1, 0.9 if ok else 0.25))
		if it["tex"] != null:
			draw_texture_rect(it["tex"], r.grow(-6), false, Color(1, 1, 1) if ok else Color(0.62, 0.62, 0.64, 0.8))
		if it["part"] == selected:
			draw_rect(r, Color(1.0, 0.8, 0.4), false, 4.0)
	# a hint of more to either side
	if scroll > 1.0:
		draw_rect(Rect2(0, 0, 10, size.y), Color(1.0, 0.75, 0.4, 0.35))
	if scroll < _max_scroll() - 1.0:
		draw_rect(Rect2(size.x - 10, 0, 10, size.y), Color(1.0, 0.75, 0.4, 0.35))
