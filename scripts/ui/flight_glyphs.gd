class_name FlightGlyphs
extends RefCounted
## The flight's context symbols, drawn in code on any CanvasItem in a square (read at 40 px): land (two chevrons
## coming down onto a pad, a stall's awning in the corner; for a world's port and a station alike) and leave (two
## chevrons rising off a world's curve; the port's launch key too), the user's picks of three each (2026-12-23:
## "Just use these 2"), and the layer keys' stack of plates. The other candidates are retired in
## `scripts/ui/retired/flight_glyphs_candidates_v1.gd.txt`.

const LAND := "land"
const LEAVE := "leave"

static var _ci: CanvasItem
static var _o := Vector2.ZERO
static var _s := 1.0


static func draw(ci: CanvasItem, kind: String, r: Rect2, c: Color) -> void:
	if not _begin(ci, r):
		return
	match kind:
		LAND:
			_pad(c)
			_chev(0.5, 0.52, 0.22, 0.13, true, c)
			_chev(0.5, 0.3, 0.22, 0.13, true, Color(c, 0.55))
			_awning(c)
		LEAVE:
			_curve(c)
			_chev(0.5, 0.42, 0.24, 0.14, false, c)
			_chev(0.5, 0.22, 0.24, 0.14, false, Color(c, 0.55))


## The layer keys: the three layers as stacked plates, the one flown filled, with a chevron up or down beside.
static func layers(ci: CanvasItem, r: Rect2, dir: int, at: int, c: Color) -> void:
	if not _begin(ci, r):
		return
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

static func _begin(ci: CanvasItem, r: Rect2) -> bool:
	_ci = ci
	_s = minf(r.size.x, r.size.y)
	_o = r.position + (r.size - Vector2(_s, _s)) * 0.5
	return _s >= 4.0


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


## The world's curve along the foot.
static func _curve(c: Color) -> void:
	_ci.draw_arc(_p(0.5, 1.9), 1.04 * _s, -PI * 0.5 - 0.5, -PI * 0.5 + 0.5, 24, c, maxf(2.0, 0.09 * _s), true)


static func _chev(x: float, y: float, w: float, h: float, down: bool, c: Color, t := 0.09) -> void:
	var d := 1.0 if down else -1.0
	_poly([[x - w, y - h * 0.5 * d], [x, y + h * 0.5 * d], [x + w, y - h * 0.5 * d], [x + w, y - h * 0.5 * d + t * d],
		[x, y + h * 0.5 * d + t * d], [x - w, y - h * 0.5 * d + t * d]], c)


static func _pad(c: Color) -> void:
	_poly([[0.12, 0.8], [0.88, 0.8], [0.8, 0.92], [0.2, 0.92]], c)
	_line(0.3, 0.71, 0.7, 0.71, Color(c, 0.6), 0.05)


## The market mark: a small stall (scalloped awning on two posts) in the top right corner, clear of the chevrons.
static func _awning(c: Color) -> void:
	_poly([[0.78, 0.0], [1.0, 0.0], [1.03, 0.08], [0.75, 0.08]], c)
	for k in 3:
		_circle(0.797 + k * 0.093, 0.09, 0.047, c)
	_line(0.78, 0.13, 0.78, 0.25, c, 0.04)
	_line(1.0, 0.13, 1.0, 0.25, c, 0.04)
	_line(0.75, 0.25, 1.03, 0.25, c, 0.05)
