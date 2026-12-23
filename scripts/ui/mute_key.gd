class_name MuteKey
extends Button
## The sound key: a speaker symbol, struck through while sound is off (Voice.set_muted, kept in settings).
## Self-contained so it can be moved: `MuteKey.make(size)` and add it anywhere. Placed on the ship viewer for now (the
## coordinator's default, 2026-12-23; the user's to overrule).

var _sym: _Speaker


static func make(sz := Vector2(104, 104)) -> MuteKey:
	var b := MuteKey.new()
	b.name = "Mute"
	b.custom_minimum_size = sz
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	b._sym = _Speaker.new()
	b._sym.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(b._sym)
	b._sym.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := minf(sz.x, sz.y) * 0.18
	b._sym.offset_left = m
	b._sym.offset_top = m
	b._sym.offset_right = -m
	b._sym.offset_bottom = -m
	b.pressed.connect(b._toggle)
	b.visibility_changed.connect(b._sym.queue_redraw)
	return b


func _toggle() -> void:
	Voice.set_muted(not Voice.is_muted())
	_sym.queue_redraw()


class _Speaker extends Control:
	func _draw() -> void:
		var s := minf(size.x, size.y)
		var o := (size - Vector2(s, s)) * 0.5
		var c := Icon.AMBER
		var p := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
		var w := maxf(2.0, 0.08 * s)
		draw_colored_polygon(PackedVector2Array([p.call(0.1, 0.38), p.call(0.28, 0.38), p.call(0.52, 0.16),
				p.call(0.52, 0.84), p.call(0.28, 0.62), p.call(0.1, 0.62)]), c)
		draw_arc(p.call(0.52, 0.5), 0.16 * s, -0.8, 0.8, 16, c, w, true)
		draw_arc(p.call(0.52, 0.5), 0.32 * s, -0.8, 0.8, 20, c, w, true)
		if Voice.is_muted(): # struck through: a dark cut under the amber line, so it reads over the symbol
			draw_line(p.call(0.08, 0.92), p.call(0.92, 0.08), Icon.DARK, w * 2.2, true)
			draw_line(p.call(0.08, 0.92), p.call(0.92, 0.08), c, w, true)
