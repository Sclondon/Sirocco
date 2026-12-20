class_name Markers
extends Control
## Over the flight view: the planets of the system the ship is in (and the course planet) by name and
## days away, other systems by star name and days; an arrow at the edge when off screen. Pirates in red,
## wrecks to salvage in blue. The course is brighter.

var main: Main
var _drawn: Array[Vector2] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	if main == null or main.cam == null or main.run == null:
		return
	_drawn.clear()
	var font := get_theme_default_font()
	var cam := main.cam
	var speed := maxf(main.run.max_speed(), 1.0)
	var here := Data.system_at(main.ship.position)
	var course_sys := Data.planet_system(main.course) if main.course >= 0 else -1
	for i in main.planets.size():
		var on := i == main.course
		if not on and Data.planet_system(i) != here:
			continue
		# the mark follows the drawn planet (shrunk toward its star when far); days use its true place
		var pos := main.planets[i].position
		var k := main.system_scale(Data.planet_system(i))
		var dist := maxf(0.0, main.ship.position.distance_to(Data.planet_pos(i)) - Data.planet_radius(i))
		var days := ceili(dist / speed / Main.DAY_SECONDS)
		var c := Color(1.0, 0.85, 0.45) if on else Color(1.0, 0.9, 0.8, 0.7)
		var text := "%s  %dd" % [Data.planet_name(i), days]
		_mark(cam, pos + Vector3(0, Data.planet_radius(i) * k * 1.1, 0), c, text, font, 34 if on else 26, on)
	for s in Data.SYSTEMS.size():
		if s == here or s == course_sys:
			continue
		var pos := Data.system_pos(s)
		var dist := maxf(0.0, main.ship.position.distance_to(pos) - Data.SYSTEM_REACH * 0.6)
		var days := ceili(dist / speed / Main.DAY_SECONDS)
		var col: Color = Data.SYSTEMS[s]["col"]
		_mark(cam, pos + Vector3(0, Data.star_radius(s) * main.system_scale(s) * 1.2, 0), Color(col, 0.75), "%s  %dd" % [Data.system_name(s), days], font, 26, false)
	for p in main.pirates:
		_mark(cam, p.position, Color(1.0, 0.3, 0.2), "", font, 24, true)
	for d in main.derelicts:
		_mark(cam, d.position, Color(0.4, 0.8, 1.0), "", font, 24, true)


func _mark(cam: Camera3D, pos: Vector3, c: Color, text: String, font: Font, fs: int, arrow_big: bool) -> void:
	var rect := get_rect()
	var inset := rect.grow(-48.0)
	var top_pad := 120.0
	var bottom_pad := 380.0 if rect.size.y > rect.size.x else 120.0 # keep clear of the controls
	inset.position.y += top_pad
	inset.size.y -= top_pad + bottom_pad
	var behind := cam.is_position_behind(pos)
	var sp := cam.unproject_position(pos)
	if not behind and inset.has_point(sp):
		if text != "":
			draw_string_outline(font, sp + Vector2(-200, -8), text, HORIZONTAL_ALIGNMENT_CENTER, 400, fs, 6, Color(0, 0, 0, 0.7))
			draw_string(font, sp + Vector2(-200, -8), text, HORIZONTAL_ALIGNMENT_CENTER, 400, fs, c)
		else:
			var r := 18.0
			draw_arc(sp, r, 0.0, TAU, 24, c, 3.0, true)
		return
	# off screen: an arrow on the edge pointing the way, seen from above (ahead is up)
	var local := cam.global_transform.affine_inverse() * pos
	var dir := Vector2(local.x, local.z)
	if dir.length() < 0.001:
		dir = Vector2(0, -1)
	dir = dir.normalized()
	var center := inset.get_center()
	var half := inset.size * 0.5
	var t := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	var at := center + dir * t
	var s := 22.0 if arrow_big else 16.0
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([at + dir * s, at - dir * s * 0.6 + side * s * 0.8, at - dir * s * 0.6 - side * s * 0.8]), c)
	if text != "":
		var lc := at - dir * 40.0
		lc.x = clampf(lc.x, rect.position.x + 110.0, rect.end.x - 110.0)
		# nudge up past labels already drawn this frame so edge names don't pile on each other
		for r in _drawn:
			if absf(r.x - lc.x) < 170.0 and absf(r.y - lc.y) < 30.0:
				lc.y = r.y - 32.0
		_drawn.append(lc)
		var lp := lc + Vector2(-200, 8)
		draw_string_outline(font, lp, text, HORIZONTAL_ALIGNMENT_CENTER, 400, fs - 4, 6, Color(0, 0, 0, 0.7))
		draw_string(font, lp, text, HORIZONTAL_ALIGNMENT_CENTER, 400, fs - 4, c)
