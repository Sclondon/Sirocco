class_name MapUI
extends Control
## The star chart, seen from above, in two steps. All systems: each star with its planets as dots, its
## name and days away; tap a system to zoom in. One system: its planets with names, days, and the goods
## a visited planet sells cheap (small diamonds); tap a planet to set course, the back arrow to zoom out.

signal picked(i: int)
signal closed

const GALAXY_SPAN := 3900.0 # world units from the middle the whole chart must show
const GALAXY_MID := Vector2(220.0, 3390.0) # the middle of the systems (Sgr A*, the origin, is off the chart)

var main: Main
var focus := -1 # -1: all systems; else the system zoomed into
var _close: Button
var _back: Button
var _vc := Vector2.ZERO # view centre (world x, z)
var _vs := 0.1 # pixels per world unit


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
	_back = Icon.button("back", Vector2(100, 100))
	_back.offset_left = 24
	_back.offset_right = 124
	_back.offset_top = 120
	_back.offset_bottom = 220
	_back.pressed.connect(func() -> void: zoom(-1))
	add_child(_back)
	hide()


## Opens on all systems.
func open() -> void:
	show()
	zoom(-1, true)


func zoom(s: int, snap := false) -> void:
	focus = s
	_back.visible = s >= 0
	if snap:
		_vc = _want_c()
		_vs = _want_s()
	queue_redraw()


func _want_c() -> Vector2:
	if focus < 0:
		return GALAXY_MID
	var p := Data.system_pos(focus)
	return Vector2(p.x, p.z)


func _want_s() -> float:
	var span := GALAXY_SPAN if focus < 0 else Data.system_reach(focus) * 0.95
	return minf(size.x, size.y - 260.0) * 0.48 / span


func _process(delta: float) -> void:
	if not visible:
		return
	var k := 1.0 - exp(-delta * 9.0)
	var c := _want_c()
	var s := _want_s()
	if _vc.distance_to(c) > 0.5 or absf(_vs - s) > s * 0.002:
		_vc = _vc.lerp(c, k)
		_vs = lerpf(_vs, s, k)
		queue_redraw()


func _to_screen(p: Vector3) -> Vector2:
	return size * 0.5 + Vector2(0, 40) + (Vector2(p.x, p.z) - _vc) * _vs


func _gui_input(event: InputEvent) -> void:
	var pos := Vector2.INF
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
	if pos == Vector2.INF:
		return
	if focus < 0:
		var best := -1
		var best_d := INF
		for s in Data.SYSTEMS.size():
			var d := _to_screen(Data.system_pos(s)).distance_to(pos)
			if d < Data.system_reach(s) * _vs + 40.0 and d < best_d:
				best_d = d
				best = s
		if best >= 0:
			zoom(best)
			accept_event()
		return
	var best_p := -1
	var best_pd := 90.0
	for i in Data.PLANETS.size():
		if Data.planet_system(i) != focus:
			continue
		var d := _to_screen(Data.planet_pos(i)).distance_to(pos)
		if d < best_pd:
			best_pd = d
			best_p = i
	if best_p >= 0:
		picked.emit(best_p)
		accept_event()


func _days(from: Vector3, to: Vector3, pad: float) -> int:
	var speed := maxf(main.run.max_speed(), 1.0)
	return ceili(maxf(0.0, from.distance_to(to) - pad) / speed / Main.DAY_SECONDS)


func _label(font: Font, at: Vector2, text: String, fs: int, c: Color) -> void:
	draw_string_outline(font, at + Vector2(-160, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 320, fs, 6, Color(0, 0, 0, 0.8))
	draw_string(font, at + Vector2(-160, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 320, fs, c)


func _diamonds(at: Vector2, goods: Array) -> void:
	for k in goods.size():
		var dc := at + Vector2((k - (goods.size() - 1) * 0.5) * 26.0, 0)
		var g: int = goods[k]
		draw_colored_polygon(PackedVector2Array([dc + Vector2(0, -10), dc + Vector2(10, 0), dc + Vector2(0, 10), dc + Vector2(-10, 0)]), Data.good_color(g))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.035, 0.03, 0.94))
	if main == null or main.run == null:
		return
	var font := get_theme_default_font()
	var ship_p := main.ship.position
	var gold := Color(1.0, 0.85, 0.4)
	# the course line, under everything
	if main.course >= 0:
		draw_line(_to_screen(ship_p), _to_screen(Data.planet_pos(main.course)), Color(gold, 0.5), 3.0, true)
	for s in Data.SYSTEMS.size():
		var sc := _to_screen(Data.system_pos(s))
		var col: Color = Data.SYSTEMS[s]["col"]
		var zoomed := s == focus
		var reach := Data.system_reach(s)
		draw_arc(sc, reach * _vs, 0.0, TAU, 96, Color(col, 0.18), 2.0, true)
		draw_circle(sc, maxf(8.0, Data.star_radius(s) * _vs), col)
		var cheap: Array = []
		for i in Data.PLANETS.size():
			if Data.planet_system(i) != s:
				continue
			var pp := Data.planet_pos(i)
			var sp := _to_screen(pp)
			var pc := Data.planet_color(i)
			var moon := Data.planet_parent(i) >= 0
			if zoomed:
				# orbits round the star, a moon's round its planet
				var oc := _to_screen(Data.planet_pos(Data.planet_parent(i))) if moon else sc
				draw_arc(oc, float(Data.PLANETS[i]["orbit"]) * _vs, 0.0, TAU, 96, Color(1, 0.8, 0.5, 0.12), 2.0, true)
				var r := maxf(10.0 if moon else 18.0, Data.planet_radius(i) * _vs * 1.3)
				if i == main.course:
					draw_arc(sp, r + 12.0, 0.0, TAU, 40, gold, 4.0, true)
				draw_circle(sp, r, pc)
				_label(font, sp + Vector2(0, r + (26 if moon else 34)), "%s %dd" % [Data.planet_name(i), _days(ship_p, pp, Data.planet_radius(i))], 22 if moon else 28, Color(1, 0.9, 0.78) if Data.is_market(i) else Color(0.72, 0.66, 0.6))
				if main.run.visited[i]:
					_diamonds(sp + Vector2(0, r + 56), Data.PLANETS[i]["cheap"])
			else:
				var r := maxf(3.0 if moon else 6.0, Data.planet_radius(i) * _vs * 1.4)
				if i == main.course:
					draw_arc(sp, r + 7.0, 0.0, TAU, 24, gold, 3.0, true)
				draw_circle(sp, r, pc)
				if main.run.visited[i]:
					for g in Data.PLANETS[i]["cheap"]:
						if not cheap.has(g):
							cheap.append(g)
		if zoomed: # the real star it is, small under it
			_label(font, sc + Vector2(0, maxf(8.0, Data.star_radius(s) * _vs) + 30), Data.system_real(s), 20, Color(col.lerp(Color(0.7, 0.66, 0.6), 0.6), 0.8))
		if focus < 0:
			var below := sc + Vector2(0, reach * _vs + 34)
			_label(font, below, "%s %dd" % [Data.system_name(s), _days(ship_p, Data.system_pos(s), reach * 0.6)], 28, Color(col.lerp(Color(1, 0.9, 0.78), 0.5)))
			if cheap.size() > 0:
				_diamonds(below + Vector2(0, 22), cheap)
	# the ship
	var shp := _to_screen(ship_p)
	var f := Vector2(main.ship.forward().x, main.ship.forward().z)
	var side := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([shp + f * 18.0, shp - f * 10.0 + side * 10.0, shp - f * 10.0 - side * 10.0]), Color(0.5, 1.0, 0.9))
