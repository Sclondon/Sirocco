class_name FlightGlyphs
extends RefCounted
## The flight's context symbols, drawn in code on any CanvasItem in a square (read at 40 px): land (two chevrons
## coming down onto a pad, for a world's port and a station alike; no stall on it since the user's "The land button
## icon doesnt need the little stall onit", 2026-12-23) and leave (two
## chevrons rising off a world's curve; the port's launch key too), the user's picks of three each (2026-12-23:
## "Just use these 2"). The other candidates are retired in
## `scripts/ui/retired/flight_glyphs_candidates_v1.gd.txt`.

const LAND := "land"
const LEAVE := "leave"

static var _ci: CanvasItem
static var _o := Vector2.ZERO
static var _s := 1.0


## Moving (the user, 2026-12-23: the land and leave icons animated): t 0..1 through one loop (`loop`), -1 still.
## Land: the chevrons come down one after the other onto the pad, brightening, and it flashes as the near one lands;
## leave: they rise off the curve and fade. Then a rest with the symbol as it stands still, never dark.
static func draw(ci: CanvasItem, kind: String, r: Rect2, c: Color, t := -1.0) -> void:
	if not _begin(ci, r):
		return
	var a := [Vector2(0, 1), Vector2(0, 1)] # each chevron's (shift down, brightness), far then near
	var flash := 0.0
	if t >= 0.0:
		for k in 2: # (the leading chevron first: the near one landing, the far one leaving)
			var t0 := 0.0 if (k == 1) == (kind == LAND) else 0.14
			var u := clampf((t - t0) / 0.5, 0.0, 1.0)
			var e := u * u * (3.0 - 2.0 * u)
			if kind == LAND: # (comes down brightening; at the rest's end fades to where the next loop starts)
				a[k] = Vector2(-0.15 * (1.0 - e), lerpf(0.35, 1.0, smoothstep(0.0, 0.5, u)) * (1.0 - 0.65 * smoothstep(0.82, 1.0, t)))
			elif u < 1.0: # (rises fading)
				a[k] = Vector2(-0.15 * e, lerpf(1.0, 0.3, smoothstep(0.3, 1.0, u)))
			else: # (back in place, brightening for the rest)
				a[k] = Vector2(0.0, lerpf(0.3, 1.0, smoothstep(0.0, 0.2, t - t0 - 0.5)))
		if kind == LAND:
			flash = maxf(0.0, 1.0 - absf(t - 0.52) / 0.12)
	match kind:
		LAND:
			_pad(Color(c.lerp(Color.WHITE, 0.5 * flash), c.a))
			_chev(0.5, 0.44 + a[1].x, 0.22, 0.13, true, Color(c, c.a * a[1].y))
			_chev(0.5, 0.22 + a[0].x, 0.22, 0.13, true, Color(c, c.a * 0.55 * a[0].y))
		LEAVE:
			_curve(c)
			_chev(0.5, 0.42 + a[1].x, 0.24, 0.14, false, Color(c, c.a * a[1].y))
			_chev(0.5, 0.22 + a[0].x, 0.24, 0.14, false, Color(c, c.a * 0.55 * a[0].y))


## Where a loop of `period` seconds is, `since` seconds after the symbol first showed (so it starts from the top).
static func loop(since: float, period := 1.4) -> float:
	return fposmod(since, period) / period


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


static func _line(x0: float, y0: float, x1: float, y1: float, c: Color, w := 0.08) -> void:
	_ci.draw_line(_p(x0, y0), _p(x1, y1), c, maxf(1.5, w * _s), true)


## The world's curve along the foot.
static func _curve(c: Color) -> void:
	_ci.draw_arc(_p(0.5, 1.9), 1.04 * _s, -PI * 0.5 - 0.5, -PI * 0.5 + 0.5, 24, c, maxf(2.0, 0.09 * _s), true)


static func _chev(x: float, y: float, w: float, h: float, down: bool, c: Color, t := 0.09) -> void:
	var d := 1.0 if down else -1.0
	_poly([[x - w, y - h * 0.5 * d], [x, y + h * 0.5 * d], [x + w, y - h * 0.5 * d], [x + w, y - h * 0.5 * d + t * d],
		[x, y + h * 0.5 * d + t * d], [x - w, y - h * 0.5 * d + t * d]], c)


## The pad, with the chevrons above it filling the square's middle.
static func _pad(c: Color) -> void:
	_poly([[0.12, 0.72], [0.88, 0.72], [0.8, 0.84], [0.2, 0.84]], c)
	_line(0.3, 0.63, 0.7, 0.63, Color(c, 0.6), 0.05)

