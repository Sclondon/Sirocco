class_name TouchPad
extends Control
## Multi-touch flight controls (each keeps its own finger, so steer, throttle and fire work together).
## mode STICK: a steering stick (value.x -1..1). LEVER: a throttle lever that stays where left (lever 0..1).
## HOLD: a button held to fire (held). Mouse works too (the project emulates touch from the mouse).

enum Mode { STICK, LEVER, HOLD }

var mode := Mode.STICK
var value := Vector2.ZERO
var lever := 0.0
var held := false
var symbol := ""
var _index := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_lever(v: float) -> void:
	lever = clampf(v, 0.0, 1.0)
	queue_redraw()


func release() -> void:
	_index = -1
	value = Vector2.ZERO
	held = false
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		if _index != -1:
			release()
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _index == -1 and get_global_rect().grow(16.0).has_point(t.position):
			_index = t.index
			held = true
			_track(t.position)
			get_viewport().set_input_as_handled()
		elif not t.pressed and t.index == _index:
			release()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _index:
			_track(d.position)


func _track(pos: Vector2) -> void:
	var r := get_global_rect()
	match mode:
		Mode.STICK:
			var rad := r.size.x * 0.38
			value = ((pos - r.get_center()) / rad).limit_length(1.0)
		Mode.LEVER:
			var pad := r.size.x * 0.4
			lever = clampf(1.0 - (pos.y - r.position.y - pad) / maxf(1.0, r.size.y - pad * 2.0), 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var line := Color(1.0, 0.8, 0.5, 0.75)
	var fill := Color(0.12, 0.08, 0.06, 0.45)
	match mode:
		Mode.STICK:
			var c := size * 0.5
			var r := size.x * 0.45
			draw_circle(c, r, fill)
			draw_arc(c, r, 0.0, TAU, 48, line, 4.0, true)
			# left and right arrows on the rim
			for sx in [-1.0, 1.0]:
				var tip := c + Vector2(sx * r * 0.86, 0.0)
				var back := c + Vector2(sx * r * 0.66, 0.0)
				draw_colored_polygon(PackedVector2Array([tip, back + Vector2(0, -r * 0.13), back + Vector2(0, r * 0.13)]), line)
			var k := c + value * size.x * 0.38
			draw_circle(k, r * 0.36, Color(1.0, 0.75, 0.4, 0.85 if held else 0.6))
		Mode.LEVER:
			var w := size.x
			var pad := w * 0.4
			var x := w * 0.5
			draw_rect(Rect2(x - w * 0.18, pad, w * 0.36, size.y - pad * 2.0), fill)
			draw_rect(Rect2(x - w * 0.18, pad, w * 0.36, size.y - pad * 2.0), line, false, 3.0)
			var y := pad + (1.0 - lever) * (size.y - pad * 2.0)
			draw_rect(Rect2(x - w * 0.18, y, w * 0.36, size.y - pad - y), Color(1.0, 0.6, 0.25, 0.55))
			draw_rect(Rect2(x - w * 0.46, y - w * 0.16, w * 0.92, w * 0.32), Color(1.0, 0.78, 0.45, 0.95))
			# flame at the top end, stop bar at the bottom end
			draw_colored_polygon(PackedVector2Array([Vector2(x, pad * 0.1), Vector2(x + w * 0.2, pad * 0.75), Vector2(x - w * 0.2, pad * 0.75)]), line)
			draw_rect(Rect2(x - w * 0.22, size.y - pad * 0.6, w * 0.44, pad * 0.22), line)
		Mode.HOLD:
			var c := size * 0.5
			var r := minf(size.x, size.y) * 0.46
			draw_circle(c, r, Color(0.6, 0.18, 0.08, 0.85) if held else Color(0.35, 0.12, 0.06, 0.6))
			draw_arc(c, r, 0.0, TAU, 48, line, 4.0, true)
			var q := r * 0.55
			draw_arc(c, q * 0.62, 0.0, TAU, 32, line, 5.0, true)
			draw_line(c + Vector2(0, -q), c + Vector2(0, -q * 0.35), line, 5.0)
			draw_line(c + Vector2(0, q), c + Vector2(0, q * 0.35), line, 5.0)
			draw_line(c + Vector2(-q, 0), c + Vector2(-q * 0.35, 0), line, 5.0)
			draw_line(c + Vector2(q, 0), c + Vector2(q * 0.35, 0), line, 5.0)
