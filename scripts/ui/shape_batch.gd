class_name ShapeBatch
extends RefCounted
## Lines, arcs, circles and rectangles gathered as triangles and drawn in one call (flush), in the order asked. In
## Compatibility 2D every draw_circle, draw_arc and draw_line is a draw call and a pair of buffers of its own; the radar
## was ~110 of the ~220 draws of a frame in flight. After the star chart's own batching (MapUI, "one draw per stage"),
## with the same one-pixel feather on what asks for antialiasing. Text and textures are drawn by the caller, after a
## flush. (A raw triangle array gives its item no box to cull by: fine at the item's own place, but an item that is moved
## up or left of its view needs canvas_item_set_custom_rect at each redraw, as MapUI's layers.)

var _v := PackedVector2Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()


func flush(ci: CanvasItem) -> void:
	if not _i.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _i, _v, _c)
	_v = PackedVector2Array()
	_c = PackedColorArray()
	_i = PackedInt32Array()


func rect(r: Rect2, col: Color, filled := true, width := 1.0) -> void:
	if filled:
		poly(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), col)
	else:
		line(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]), col, width, false)


## A convex outline, filled.
func poly(pts: PackedVector2Array, col: Color) -> void:
	var b := _v.size()
	_v.append_array(pts)
	for k in pts.size():
		_c.append(col)
	for k in range(1, pts.size() - 1):
		_i.append_array([b, b + k, b + k + 1])


## A filled circle (or an ellipse: xf turns and stretches it), hard-edged as draw_circle's.
func circle(at: Vector2, r: float, col: Color, xf := Transform2D.IDENTITY) -> void:
	var n := clampi(int(r * 0.6) + 10, 14, 64)
	var b := _v.size()
	_v.append(xf * at)
	_c.append(col)
	for k in n:
		_v.append(xf * (at + Vector2.from_angle(TAU * k / n) * r))
		_c.append(col)
		_i.append_array([b, b + 1 + k, b + 1 + (k + 1) % n])


func arc(at: Vector2, r: float, a0: float, a1: float, n: int, col: Color, width := 1.0, aa := false) -> void:
	var pts := PackedVector2Array()
	pts.resize(n)
	for k in n:
		pts[k] = at + Vector2.from_angle(lerpf(a0, a1, float(k) / (n - 1))) * r
	line(pts, col, width, aa)


func line(pts: PackedVector2Array, col: Color, width := 1.0, aa := false) -> void:
	var n := pts.size()
	if n < 2:
		return
	var w := width * 0.5
	var o := w + 1.0
	var clear := Color(col, 0.0)
	var cc := PackedColorArray([clear, col, col, clear] if aa else [col, col])
	var b := _v.size()
	var d0 := Vector2.ZERO
	for k in n:
		var p := pts[k]
		var d1 := (pts[k + 1] - p).normalized() if k < n - 1 else Vector2.ZERO
		var d := (d0 + d1).normalized()
		var t := d.dot(d1 if d1 != Vector2.ZERO else d0)
		var m := Vector2(-d.y, d.x) / clampf(absf(t), 0.5, 1.0) * (-1.0 if t < 0.0 else 1.0)
		d0 = d1
		if aa:
			_v.append(p + m * o)
			_v.append(p + m * w)
			_v.append(p - m * w)
			_v.append(p - m * o)
		else:
			_v.append(p + m * w)
			_v.append(p - m * w)
		_c.append_array(cc)
	for k in n - 1:
		if aa:
			var a := b + k * 4
			_i.append_array([a, a + 4, a + 5, a, a + 5, a + 1, a + 1, a + 5, a + 6, a + 1, a + 6, a + 2, a + 2, a + 6, a + 7, a + 2, a + 7, a + 3])
		else:
			var a := b + k * 2
			_i.append_array([a, a + 2, a + 3, a, a + 3, a + 1])
