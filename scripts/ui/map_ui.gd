class_name MapUI
extends Control
## The star chart: every planet seen from above, the ship, days to each. Tap a planet to set course.
## Planets visited show the goods they sell cheap (small diamonds).

signal picked(i: int)
signal closed

var main: Main
var _close: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_close = Icon.button("cross", Vector2(100, 100))
	_close.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_close.offset_left = -124
	_close.offset_right = -24
	_close.offset_top = 120
	_close.offset_bottom = 220
	_close.pressed.connect(func() -> void: closed.emit())
	add_child(_close)
	hide()


func _scale() -> float:
	return minf(size.x, size.y - 260.0) * 0.48 / 1350.0


func _to_screen(p: Vector3) -> Vector2:
	return size * 0.5 + Vector2(0, 40) + Vector2(p.x, p.z) * _scale()


func _gui_input(event: InputEvent) -> void:
	var pos := Vector2.INF
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
	if pos == Vector2.INF:
		return
	var best := -1
	var best_d := 90.0
	for i in Data.PLANETS.size():
		var d := _to_screen(Data.planet_pos(i)).distance_to(pos)
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		picked.emit(best)
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.035, 0.03, 0.94))
	if main == null or main.run == null:
		return
	var font := get_theme_default_font()
	var s := _scale()
	var c0 := _to_screen(Vector3.ZERO)
	for i in Data.PLANETS.size():
		draw_arc(c0, float(Data.PLANETS[i]["dist"]) * s, 0.0, TAU, 96, Color(1, 0.8, 0.5, 0.12), 2.0, true)
	draw_circle(c0, Data.STAR_RADIUS * s, Color(1.0, 0.82, 0.5))
	var speed := maxf(main.run.max_speed(), 1.0)
	for i in Data.PLANETS.size():
		var sp := _to_screen(Data.planet_pos(i))
		var col: Color = Data.PLANETS[i]["c2"]
		var r := maxf(14.0, Data.planet_radius(i) * s * 1.6)
		if i == main.course:
			draw_arc(sp, r + 12.0, 0.0, TAU, 40, Color(1.0, 0.85, 0.4), 4.0, true)
			draw_line(_to_screen(main.ship.position), sp, Color(1.0, 0.85, 0.4, 0.5), 3.0, true)
		draw_circle(sp, r, col)
		var dist := maxf(0.0, main.ship.position.distance_to(Data.planet_pos(i)) - Data.planet_radius(i))
		var days := ceili(dist / speed / Main.DAY_SECONDS)
		var label := "%s %dd" % [Data.planet_name(i), days]
		draw_string_outline(font, sp + Vector2(-150, r + 34), label, HORIZONTAL_ALIGNMENT_CENTER, 300, 26, 6, Color(0, 0, 0, 0.8))
		draw_string(font, sp + Vector2(-150, r + 34), label, HORIZONTAL_ALIGNMENT_CENTER, 300, 26, Color(1, 0.9, 0.78))
		if main.run.visited[i]:
			var cheap: Array = Data.PLANETS[i]["cheap"]
			for k in cheap.size():
				var dc := sp + Vector2((k - (cheap.size() - 1) * 0.5) * 26.0, r + 52.0)
				var g: int = cheap[k]
				draw_colored_polygon(PackedVector2Array([dc + Vector2(0, -10), dc + Vector2(10, 0), dc + Vector2(0, 10), dc + Vector2(-10, 0)]), Data.good_color(g))
	# the ship
	var shp := _to_screen(main.ship.position)
	var f := Vector2(main.ship.forward().x, main.ship.forward().z)
	var side := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([shp + f * 18.0, shp - f * 10.0 + side * 10.0, shp - f * 10.0 - side * 10.0]), Color(0.5, 1.0, 0.9))
