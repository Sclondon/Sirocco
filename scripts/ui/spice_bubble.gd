class_name SpiceBubble
extends Control
## The tank as a small glass bubble of spice fluid (the user, 2026-12-23: "The fuel gauge should be a little bubble
## filled with your spice melange fluid, and you should have to consume spice cards to fill it up"). On the trade
## screen it sits on the tray's rim (PortUI's slim header) in the tank's place: a spice card pulled from the hand and
## dropped on it dissolves into it (TradeExchange, RunState.consume_spice). While a spice card is held it swells a
## little and shows how far that card would fill it (`preview`, a share of the tank). Drawn in code for now: the
## desk's gauge look is af50922ea7bbf7e3d's, so this one is a stand-in to match to it. Numbers Claude's.

var level := 0.0 # tank share 0..1
var preview := 0.0 # what the held card would add (share); 0 none
var low := false # under a quarter: the fluid reddens
var _swell := 0.0
var _flash := 0.0
var _shown := 0.0 # eased level


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(76, 76)


## A card dissolved into it: a bright swirl, and the level eases up to the new one.
func gulp() -> void:
	_flash = 1.0


func _process(delta: float) -> void:
	_swell = move_toward(_swell, 1.0 if preview > 0.0 else 0.0, delta * 6.0)
	_flash = maxf(0.0, _flash - delta * 1.6)
	_shown = lerpf(_shown, level, minf(1.0, delta * 5.0))
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var s := size
	var c := s * 0.5
	var r := minf(s.x, s.y) * 0.42 * (1.0 + 0.12 * _swell)
	var t := Time.get_ticks_msec() / 1000.0
	var fluid := Color(0.95, 0.5, 0.16) if not low else Color(1.0, 0.32, 0.22)
	# the glass, dark inside
	draw_circle(c, r, Color(0.04, 0.03, 0.03, 0.85), true, -1.0, true)
	# the fluid: the circle cut at its surface, a slow slosh on it
	var fill := clampf(_shown, 0.0, 1.0)
	_fluid(c, r * 0.9, fill, t, fluid)
	if preview > 0.0: # what the card would add, paler, over it
		var to := clampf(_shown + preview, 0.0, 1.0)
		var ghost := fluid.lightened(0.45)
		ghost.a = 0.35 + 0.15 * sin(t * 6.0)
		_band(c, r * 0.9, fill, to, t, ghost)
	if _flash > 0.0:
		draw_circle(c, r * (1.0 + 0.4 * (1.0 - _flash)), Color(1.0, 0.75, 0.4, 0.5 * _flash), false, 4.0, true)
	# the rim and a highlight
	draw_arc(c, r, 0.0, TAU, 48, Color(0.85, 0.7, 0.5, 0.9), 3.0, true)
	draw_arc(c, r * 0.72, PI * 1.1, PI * 1.45, 12, Color(1, 1, 1, 0.45), 3.0, true)


func _surface(c: Vector2, r: float, f: float, t: float) -> float:
	return c.y + r - 2.0 * r * f # the fluid's top, y


func _fluid(c: Vector2, r: float, f: float, t: float, col: Color) -> void:
	_poly(fluid_pts(c, r, f, t), col)


## The fluid's outline at fill f (empty when there is none to draw).
func fluid_pts(c: Vector2, r: float, f: float, t: float) -> PackedVector2Array:
	if f <= 0.001:
		return PackedVector2Array()
	var y0 := _surface(c, r, f, t)
	var dy := y0 - c.y
	if dy >= r * 0.999:
		return PackedVector2Array()
	var pts := PackedVector2Array()
	if dy <= -r * 0.995: # full to the top: the whole circle (a surface of no width made the slosh 0/0, NaN points, and
		# a full tank, the eased level landing on exactly 1, drew as an empty dark bubble)
		for k in 48:
			pts.append(c + Vector2.from_angle(TAU * k / 48.0) * r)
		return pts
	var w := sqrt(r * r - dy * dy) * 0.999 # the surface's half width: its ends lie on the glass
	var n := 28
	for k in n + 1: # the surface, left to right, a slosh that dies out at the glass
		var x := -w + 2.0 * w * k / n
		var taper := 1.0 - (x / w) * (x / w)
		var y := y0 + sin(t * 2.3 + k * 0.5) * r * 0.05 * taper
		var h := sqrt(maxf(0.0, r * r - x * x))
		pts.append(Vector2(c.x + x, clampf(y, c.y - h, c.y + h)))
	var a1 := atan2(dy, w)
	var m := 24
	for k in range(1, m): # the bowl, from the right end of the surface round under to its left end
		var a := lerpf(a1, PI - a1, float(k) / m)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


func _band(c: Vector2, r: float, a: float, b: float, t: float, col: Color) -> void:
	var ya := _surface(c, r, a, t) # the lower edge (from fill a)
	var yb := _surface(c, r, b, t) # the upper edge (to fill b)
	if ya - yb < 0.5:
		return
	var da := minf(ya - c.y, r * 0.999)
	var db := maxf(yb - c.y, -r * 0.999)
	var wa := sqrt(r * r - da * da)
	var wb := sqrt(r * r - db * db)
	var pts := PackedVector2Array()
	var n := 12
	var ra := atan2(da, wa) # right side, from the upper edge down to the lower
	var rb := atan2(db, wb)
	for k in n + 1:
		var q := lerpf(rb, ra, float(k) / n)
		pts.append(c + Vector2(cos(q), sin(q)) * r)
	for k in n + 1: # left side, back up
		var q := lerpf(PI - ra, PI - rb, float(k) / n)
		pts.append(c + Vector2(cos(q), sin(q)) * r)
	_poly(pts, col)


## Draws pts filled, dropping repeated points; skipped when it has no area to triangulate (a band of no height, a
## sliver at the bowl's foot: draw_colored_polygon logged "Invalid polygon data" for those).
func _poly(pts: PackedVector2Array, col: Color) -> void:
	var clean := cleaned(pts)
	if not clean.is_empty():
		draw_colored_polygon(clean, col)


## pts without repeated points, or empty when they have no area to triangulate.
static func cleaned(pts: PackedVector2Array) -> PackedVector2Array:
	var clean := PackedVector2Array()
	for p in pts:
		if clean.is_empty() or clean[clean.size() - 1].distance_squared_to(p) > 0.0001:
			clean.append(p)
	if clean.size() >= 2 and clean[0].distance_squared_to(clean[clean.size() - 1]) <= 0.0001:
		clean.remove_at(clean.size() - 1)
	if clean.size() < 3 or Geometry2D.triangulate_polygon(clean).is_empty():
		return PackedVector2Array()
	return clean
