class_name FlightGlyphs
extends RefCounted
## The flight's context symbols, drawn in code on any CanvasItem in a square: land on a world (with a market mark
## where it has a port), dock at a station, leave orbit, and the layer keys' stack of plates. Our own drawings, after
## the usual signs (the arrivals sign's craft nose down over a line, a landing pad, a stall's awning) but for our
## ship: the same dart in every one. Read at 40 px.
##
## The three candidates of each kind are kept (`land_a/b/c`, `dock_a/b/c`, `leave_a/b/c`) for the comparison sheet;
## the game uses LAND, DOCK and LEAVE.

const LAND := "land_a"
const DOCK := "dock_a"
const LEAVE := "leave_a"

static var _ci: CanvasItem
static var _o := Vector2.ZERO
static var _s := 1.0


static func draw(ci: CanvasItem, kind: String, r: Rect2, c: Color, market := false) -> void:
	_ci = ci
	_s = minf(r.size.x, r.size.y)
	if _s < 4.0:
		return
	_o = r.position + (r.size - Vector2(_s, _s)) * 0.5
	match kind:
		"land_a": # our ship coming down at a slant onto a world's curve (the arrivals sign's descent), its trail behind
			_curve(c)
			_dashes(Vector2(0.06, 0.1), Vector2(0.3, 0.3), c)
			_dart(Vector2(0.5, 0.46), PI * 0.75, 0.48, c)
		"land_b": # a pad seen from the side with a chevron coming down on it
			_pad(c)
			_chev(0.5, 0.36, 0.22, 0.13, true, c)
			_chev(0.5, 0.18, 0.22, 0.13, true, Color(c, 0.55))
		"land_c": # a whole world, an arrow into its top
			_circle(0.5, 0.72, 0.26, c)
			_ring(0.5, 0.72, 0.4, Color(c, 0.6), 0.05)
			_line(0.5, 0.05, 0.5, 0.36, c, 0.1)
			_poly([[0.34, 0.3], [0.66, 0.3], [0.5, 0.48]], c)
		"dock_a": # our dart nose first into a station's open clamp
			_bracket(c)
			_dart(Vector2(0.4, 0.5), -PI * 0.5, 0.46, c)
			_line(0.0, 0.36, 0.1, 0.36, c, 0.06)
			_line(0.0, 0.64, 0.1, 0.64, c, 0.06)
		"dock_b": # through a ring station
			_hex(Vector2(0.62, 0.5), 0.3, c)
			_dart(Vector2(0.48, 0.5), -PI * 0.5, 0.4, c)
		"dock_c": # two arrows meeting at a port
			_poly([[0.06, 0.34], [0.36, 0.5], [0.06, 0.66]], c)
			_poly([[0.94, 0.34], [0.64, 0.5], [0.94, 0.66]], c)
			_ring(0.5, 0.5, 0.11, c, 0.07)
		"leave_a": # the same ship climbing away off the curve at a slant, its trail behind
			_curve(c)
			_dashes(Vector2(0.18, 0.66), Vector2(0.4, 0.46), c)
			_dart(Vector2(0.6, 0.34), PI * 0.25, 0.48, c)
		"leave_b": # chevrons rising off the curve
			_curve(c)
			_chev(0.5, 0.42, 0.24, 0.14, false, c)
			_chev(0.5, 0.22, 0.24, 0.14, false, Color(c, 0.55))
		"leave_c": # climbing away on a curved trail
			_curve(c)
			_arc_trail(c)
			_dart(Vector2(0.7, 0.28), PI * 0.25, 0.42, c)
	if market:
		_awning(c)


## The layer keys: the three layers as stacked plates, the one flown filled, with a chevron up or down beside.
static func layers(ci: CanvasItem, r: Rect2, dir: int, at: int, c: Color) -> void:
	_ci = ci
	_s = minf(r.size.x, r.size.y)
	if _s < 4.0:
		return
	_o = r.position + (r.size - Vector2(_s, _s)) * 0.5
	for k in Data.LAYERS.size():
		var l: int = Data.LAYERS[k]
		var y := 0.5 + (k - 1) * 0.24
		var pts := [[0.0, y], [0.31, y - 0.1], [0.62, y], [0.31, y + 0.1]]
		if l == at:
			_poly(pts, c)
		else:
			_outline(pts, Color(c, 0.6), 0.05)
	_chev(0.84, 0.5 - 0.06 * signf(-dir), 0.16, 0.3, dir < 0, c, 0.16)


# ---------------------------------------------------------------- pieces (0..1 in the square, y down)

static func _p(x: float, y: float) -> Vector2:
	return _o + Vector2(x, y) * _s


static func _poly(pts: Array, c: Color) -> void:
	var a := PackedVector2Array()
	for q in pts:
		a.append(_p(q[0], q[1]))
	_ci.draw_colored_polygon(a, c)


static func _outline(pts: Array, c: Color, w: float) -> void:
	var a := PackedVector2Array()
	for q in pts:
		a.append(_p(q[0], q[1]))
	a.append(a[0])
	_ci.draw_polyline(a, c, maxf(1.5, w * _s), true)


static func _line(x0: float, y0: float, x1: float, y1: float, c: Color, w := 0.08) -> void:
	_ci.draw_line(_p(x0, y0), _p(x1, y1), c, maxf(1.5, w * _s), true)


static func _circle(x: float, y: float, r: float, c: Color) -> void:
	_ci.draw_circle(_p(x, y), r * _s, c, true, -1.0, true)


static func _ring(x: float, y: float, r: float, c: Color, w := 0.08) -> void:
	_ci.draw_arc(_p(x, y), r * _s, 0.0, TAU, 40, c, maxf(1.5, w * _s), true)


## The world's curve along the foot.
static func _curve(c: Color) -> void:
	var at := _p(0.5, 1.9)
	_ci.draw_arc(at, 1.04 * _s, -PI * 0.5 - 0.5, -PI * 0.5 + 0.5, 24, c, maxf(2.0, 0.09 * _s), true)


## Our ship as a dart: tip at `at` + forward, notched tail; angle 0 points up.
static func _dart(at: Vector2, angle: float, len: float, c: Color) -> void:
	var f := Vector2(sin(angle), -cos(angle))
	var s := Vector2(-f.y, f.x)
	var tip := at + f * len * 0.55
	var a := PackedVector2Array([_p(tip.x, tip.y),
		_p((at + s * len * 0.42 - f * len * 0.45).x, (at + s * len * 0.42 - f * len * 0.45).y),
		_p((at - f * len * 0.3).x, (at - f * len * 0.3).y),
		_p((at - s * len * 0.42 - f * len * 0.45).x, (at - s * len * 0.42 - f * len * 0.45).y)])
	_ci.draw_colored_polygon(a, c)


static func _chev(x: float, y: float, w: float, h: float, down: bool, c: Color, t := 0.09) -> void:
	var d := 1.0 if down else -1.0
	_poly([[x - w, y - h * 0.5 * d], [x, y + h * 0.5 * d], [x + w, y - h * 0.5 * d], [x + w, y - h * 0.5 * d + t * d],
		[x, y + h * 0.5 * d + t * d], [x - w, y - h * 0.5 * d + t * d]], c)


static func _pad(c: Color) -> void:
	_poly([[0.12, 0.78], [0.88, 0.78], [0.8, 0.9], [0.2, 0.9]], c)
	_line(0.3, 0.7, 0.7, 0.7, Color(c, 0.6), 0.05)


## A station's clamp, open to the left.
static func _bracket(c: Color) -> void:
	_poly([[0.62, 0.14], [0.94, 0.14], [0.94, 0.86], [0.62, 0.86], [0.62, 0.74], [0.82, 0.74], [0.82, 0.26], [0.62, 0.26]], c)


static func _hex(at: Vector2, r: float, c: Color) -> void:
	var pts := []
	for k in 6:
		var a := TAU * k / 6.0
		pts.append([at.x + cos(a) * r, at.y + sin(a) * r])
	_outline(pts, c, 0.08)


static func _arc_trail(c: Color) -> void:
	var a := PackedVector2Array()
	for k in 9:
		var t := k / 8.0
		a.append(_p(0.22 + t * 0.42, 0.7 - sin(t * PI * 0.5) * 0.36 - t * t * 0.08))
	_ci.draw_polyline(a, Color(c, 0.7), maxf(1.5, 0.06 * _s), true)


## A trail of dashes from a to b, fading toward a.
static func _dashes(a: Vector2, b: Vector2, c: Color) -> void:
	for k in 3:
		var t0 := k / 3.0 + 0.05
		var t1 := t0 + 0.2
		var q0 := a.lerp(b, t0)
		var q1 := a.lerp(b, t1)
		_line(q0.x, q0.y, q1.x, q1.y, Color(c, 0.45 + 0.25 * k), 0.07)


## The market mark: a small stall's scalloped awning in the top right corner.
static func _awning(c: Color) -> void:
	_poly([[0.66, 0.0], [0.98, 0.0], [1.02, 0.12], [0.62, 0.12]], c)
	for k in 3:
		_circle(0.687 + k * 0.133, 0.13, 0.066, c)
	_line(0.66, 0.18, 0.66, 0.36, c, 0.05)
	_line(0.98, 0.18, 0.98, 0.36, c, 0.05)
	_line(0.62, 0.36, 1.02, 0.36, c, 0.06)
