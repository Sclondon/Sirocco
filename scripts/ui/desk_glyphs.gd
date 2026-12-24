class_name DeskGlyphs
extends RefCounted
## The trade desk's key symbols as inlays (the user's yes, 2026-12-23, to art/concept/desk_icons/desk_icons_v1_gemini.jpeg
## without its green disc and ring, with their changes): solid shapes in the key's colour, with dark cut lines where
## parts meet, readable at 40 and 20 px. The leave symbol stays as it was (Icon "leave").
##   trade    the scale, a coin in one pan and a card in the other
##   accept   a tick in a scalloped seal
##   sets     a fanned hand of three cards
##   yard     one gear and one wrench (the sheet's busier wheel simplified, the user's call)
##   ships    our own carrier, the Drifter, seen from above (its outline traced from dune_ship.glb; not the rocket)
##   sort     cards rising left to right (no dots)
## Draw with DeskGlyphs.draw(ci, kind, rect, colour), or Icon.make("desk_<kind>", size, colour).

const KINDS := ["trade", "accept", "sets", "yard", "ships", "sort"]
const CUT := Color(0.015, 0.05, 0.045) # the cut lines (the key's dark glass)

## The Drifter from above, nose up, in a 1-long box (half widths from the model's top view, measured 2026-12-23;
## its widest is 0.6 of its length). Left side only, nose to stern; mirrored about x = 0.
const DRIFTER_HALF := [[0.0, 0.0], [0.03, 0.02], [0.034, 0.08], [0.085, 0.09], [0.1, 0.13], [0.15, 0.2], [0.2, 0.28],
		[0.245, 0.38], [0.275, 0.48], [0.295, 0.57], [0.297, 0.8], [0.27, 0.84], [0.22, 0.89], [0.19, 0.93],
		[0.18, 0.97], [0.18, 1.0]]

static var _ci: CanvasItem
static var _r: Rect2
static var _px := 1.0 # one pixel in the 0..1 box


static func draw(ci: CanvasItem, kind: String, r: Rect2, c: Color) -> void:
	_ci = ci
	var s := minf(r.size.x, r.size.y)
	_r = Rect2(r.get_center() - Vector2(s, s) * 0.5, Vector2(s, s))
	_px = 1.0 / maxf(s, 1.0)
	var cut := Color(CUT, c.a)
	match kind:
		"trade": _trade(c, cut)
		"accept": _accept(c, cut)
		"sets": _sets(c, cut)
		"yard": _yard(c, cut)
		"ships": _ships(c, cut)
		"ships3": _ships3(c, cut)
		"sort": _sort(c, cut)


static func _p(x: float, y: float) -> Vector2:
	return _r.position + Vector2(x, y) * _r.size.x


## A line at least w (box units) wide and never under 1.6 px.
static func _ln(a: Vector2, b: Vector2, c: Color, w: float) -> void:
	_ci.draw_line(_p(a.x, a.y), _p(b.x, b.y), c, maxf(1.6, w * _r.size.x), true)


static func _poly(pts: PackedVector2Array, c: Color) -> void:
	var a := PackedVector2Array()
	for q in pts:
		a.append(_p(q.x, q.y))
	_ci.draw_colored_polygon(a, c)


static func _outline(pts: PackedVector2Array, c: Color, w: float) -> void:
	var a := PackedVector2Array()
	for q in pts:
		a.append(_p(q.x, q.y))
	a.append(a[0])
	_ci.draw_polyline(a, c, maxf(1.4, w * _r.size.x), true)


static func _disc(at: Vector2, rad: float, c: Color) -> void:
	_ci.draw_circle(_p(at.x, at.y), rad * _r.size.x, c, true, -1.0, true)


static func _ring(at: Vector2, rad: float, c: Color, w: float) -> void:
	_ci.draw_arc(_p(at.x, at.y), rad * _r.size.x, 0.0, TAU, 40, c, maxf(1.4, w * _r.size.x), true)


## A card w x h turned by a about its foot's middle `foot`, as a polygon with rounded-off corners.
static func _card(foot: Vector2, w: float, h: float, a: float) -> PackedVector2Array:
	var k := minf(w, h) * 0.14
	var loc := [Vector2(-w * 0.5 + k, -h), Vector2(w * 0.5 - k, -h), Vector2(w * 0.5, -h + k), Vector2(w * 0.5, -k),
			Vector2(w * 0.5 - k, 0), Vector2(-w * 0.5 + k, 0), Vector2(-w * 0.5, -k), Vector2(-w * 0.5, -h + k)]
	var out := PackedVector2Array()
	for q: Vector2 in loc:
		out.append(foot + q.rotated(a))
	return out


## A card filled, with a cut edge round it and, when big enough, a cut inner frame.
static func _card_inlay(foot: Vector2, w: float, h: float, a: float, c: Color, cut: Color) -> void:
	var pts := _card(foot, w, h, a)
	_poly(pts, c)
	_outline(pts, cut, 0.035)
	if w * _r.size.x >= 11.0: # (an inner frame only where it can read: 40 px keys, not 20)
		var inner := PackedVector2Array()
		var mid := foot + Vector2(0, -h * 0.5).rotated(a)
		for q in pts:
			inner.append(mid + (q - mid) * 0.66)
		_outline(inner, cut, 0.026)


# ---------------------------------------------------------------- the symbols

static func _trade(c: Color, cut: Color) -> void:
	# post, foot and the beam with a finial
	_poly(PackedVector2Array([Vector2(0.28, 0.93), Vector2(0.72, 0.93), Vector2(0.66, 0.86), Vector2(0.34, 0.86)]), c)
	_poly(PackedVector2Array([Vector2(0.44, 0.87), Vector2(0.56, 0.87), Vector2(0.53, 0.8), Vector2(0.47, 0.8)]), c)
	_ln(Vector2(0.5, 0.8), Vector2(0.5, 0.2), c, 0.075)
	_poly(PackedVector2Array([Vector2(0.5, 0.06), Vector2(0.55, 0.15), Vector2(0.5, 0.2), Vector2(0.45, 0.15)]), c)
	_ln(Vector2(0.1, 0.24), Vector2(0.9, 0.24), c, 0.065)
	_disc(Vector2(0.5, 0.24), 0.06, c)
	# the hangers and pans
	for sx: float in [0.2, 0.8]:
		_ln(Vector2(sx, 0.24), Vector2(sx - 0.13, 0.6), c, 0.032)
		_ln(Vector2(sx, 0.24), Vector2(sx + 0.13, 0.6), c, 0.032)
		var pan := PackedVector2Array()
		for i in 13:
			var t := PI * i / 12.0
			pan.append(Vector2(sx + cos(t) * 0.17, 0.6 + sin(t) * 0.1))
		_poly(pan, c)
	# a coin on the left pan, a card on the right
	_disc(Vector2(0.2, 0.5), 0.085, c)
	_ring(Vector2(0.2, 0.5), 0.085, cut, 0.03)
	if _r.size.x >= 30.0:
		_ring(Vector2(0.2, 0.5), 0.045, cut, 0.022)
	_card_inlay(Vector2(0.8, 0.58), 0.15, 0.22, 0.0, c, cut)


static func _accept(c: Color, cut: Color) -> void:
	var seal := PackedVector2Array()
	for i in 96:
		var t := TAU * i / 96.0
		var rad := 0.43 + 0.035 * cos(t * 12.0)
		seal.append(Vector2(0.5, 0.5) + Vector2(cos(t), sin(t)) * rad)
	_poly(seal, c)
	_ring(Vector2(0.5, 0.5), 0.31, cut, 0.035)
	# the tick, cut deep into the seal
	var w := 0.085
	_ln(Vector2(0.33, 0.51), Vector2(0.45, 0.63), cut, w)
	_ln(Vector2(0.45, 0.63), Vector2(0.68, 0.37), cut, w)
	_disc(Vector2(0.45, 0.63), w * 0.5, cut)


static func _sets(c: Color, cut: Color) -> void:
	var w := 0.32
	var h := 0.66
	var piv := Vector2(0.5, 1.3) # (the fan opens from a point under the hand)
	for a: float in [-0.36, 0.36, 0.0]: # the two behind, then the front card
		var pts := PackedVector2Array()
		for q in _card(Vector2(0.5, 0.86), w, h, 0.0):
			pts.append(piv + (q - piv).rotated(a))
		_poly(pts, c)
		_outline(pts, cut, 0.04)
		if a == 0.0 and w * _r.size.x >= 11.0:
			var mid := Vector2(0.5, 0.86 - h * 0.5)
			var inner := PackedVector2Array()
			for q in pts:
				inner.append(mid + (q - mid) * 0.68)
			_outline(inner, cut, 0.026)


static func _yard(c: Color, cut: Color) -> void:
	# one gear, upper left
	var g := Vector2(0.4, 0.4)
	var gear := PackedVector2Array()
	var teeth := 8
	for i in teeth * 4:
		var t := TAU * (i + 0.5) / (teeth * 4.0)
		var rad := 0.3 if (i % 4) < 2 else 0.23
		gear.append(g + Vector2(cos(t), sin(t)) * rad)
	_poly(gear, c)
	_disc(g, 0.1, cut)
	# one wrench across it, lower right, with a cut edge where it lies over the gear
	var a := Vector2(0.86, 0.86)
	var b := Vector2(0.46, 0.46)
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)
	var shaft := PackedVector2Array([a + n * 0.06, b + n * 0.06, b - n * 0.06, a - n * 0.06])
	_ln(a, b, cut, 0.21)
	_poly(shaft, c)
	# the open jaw at the inner end: a ring with a slot cut toward the gear
	var j := b + d * 0.06
	_disc(j, 0.15, cut)
	_disc(j, 0.12, c)
	var slot_a := j + d * 0.04
	_poly(PackedVector2Array([slot_a + n * 0.05, slot_a + n * 0.05 + d * 0.2, slot_a - n * 0.05 + d * 0.2, slot_a - n * 0.05]), cut)
	_disc(slot_a, 0.05, cut)
	_disc(a, 0.075, c)


## The Drifter from above made to say "ship": the hull a little wider and shorter, two engine pods on short wings set
## off by cut lines, a cockpit, and three flames behind.
static func _ships(c: Color, cut: Color) -> void:
	var L := 0.66
	var top := 0.06
	var wide := 1.12
	var hull := PackedVector2Array()
	for q: Array in DRIFTER_HALF:
		hull.append(Vector2(0.5 - q[0] * L * wide, top + q[1] * L))
	for i in range(DRIFTER_HALF.size() - 1, -1, -1):
		var q: Array = DRIFTER_HALF[i]
		if q[0] > 0.0:
			hull.append(Vector2(0.5 + q[0] * L * wide, top + q[1] * L))
	var foot := top + L
	# the wings and pods (behind the hull, so the hull's cut edge parts them)
	for sx: float in [-1.0, 1.0]:
		_poly(PackedVector2Array([Vector2(0.5 + sx * 0.12, top + 0.5 * L), Vector2(0.5 + sx * 0.36, top + 0.66 * L),
				Vector2(0.5 + sx * 0.36, top + 0.84 * L), Vector2(0.5 + sx * 0.12, top + 0.8 * L)]), c)
		var pod := PackedVector2Array([Vector2(0.5 + sx * 0.33, top + 0.46 * L), Vector2(0.5 + sx * 0.42, top + 0.5 * L),
				Vector2(0.5 + sx * 0.43, foot + 0.01), Vector2(0.5 + sx * 0.32, foot + 0.01)])
		_poly(pod, c)
		_outline(pod, cut, 0.03)
	_poly(hull, c)
	_outline(hull, cut, 0.035)
	# the cockpit and the spine
	_poly(PackedVector2Array([Vector2(0.5, top + 0.17 * L), Vector2(0.545, top + 0.3 * L), Vector2(0.5, top + 0.36 * L),
			Vector2(0.455, top + 0.3 * L)]), cut)
	if _r.size.x >= 30.0:
		_ln(Vector2(0.5, top + 0.45 * L), Vector2(0.5, top + 0.82 * L), cut, 0.025)
	# three flames: the pods' and the main engine's
	for f: Array in [[0.375, 0.11], [0.5, 0.17], [0.625, 0.11]]:
		var x: float = f[0]
		if x != 0.5:
			x = 0.5 + signf(x - 0.5) * 0.375 # under the pods
		var fl: float = f[1]
		var y0 := foot + 0.03
		_poly(PackedVector2Array([Vector2(x - 0.045, y0), Vector2(x + 0.045, y0), Vector2(x, y0 + fl)]), c)


## The Drifter in three-quarter view from behind and above: nose away up the key, the stern's face toward you with
## its two engines lit.
static func _ships3(c: Color, cut: Color) -> void: # (the second candidate, 2026-12-23: read as a lander at 20 px; "ships" kept)
	var hull := PackedVector2Array([Vector2(0.5, 0.08), Vector2(0.6, 0.3), Vector2(0.8, 0.56), Vector2(0.84, 0.66),
			Vector2(0.16, 0.66), Vector2(0.2, 0.56), Vector2(0.4, 0.3)])
	for sx: float in [-1.0, 1.0]: # wings out to the sides
		_poly(PackedVector2Array([Vector2(0.5 + sx * 0.25, 0.48), Vector2(0.5 + sx * 0.47, 0.62), Vector2(0.5 + sx * 0.45, 0.7),
				Vector2(0.5 + sx * 0.3, 0.66)]), c)
	_poly(hull, c)
	_outline(hull, cut, 0.035)
	# the stern's face, a band under the hull
	var stern := PackedVector2Array([Vector2(0.16, 0.66), Vector2(0.84, 0.66), Vector2(0.78, 0.8), Vector2(0.22, 0.8)])
	_poly(stern, c)
	_outline(stern, cut, 0.035)
	for sx: float in [-1.0, 1.0]:
		var e := Vector2(0.5 + sx * 0.15, 0.73)
		_disc(e, 0.065, cut)
		_disc(e, 0.035, c)
		_poly(PackedVector2Array([e + Vector2(-0.04, 0.05), e + Vector2(0.04, 0.05), e + Vector2(0, 0.2)]), c)
	_poly(PackedVector2Array([Vector2(0.5, 0.2), Vector2(0.54, 0.33), Vector2(0.46, 0.33)]), cut) # the cockpit


static func _ships_v1(c: Color, cut: Color) -> void: # (retired 2026-12-23: read as a pen nib)
	# the Drifter, nose up, its length 0.86 of the key
	var L := 0.86
	var top := 0.07
	var hull := PackedVector2Array()
	for q: Array in DRIFTER_HALF:
		hull.append(Vector2(0.5 - q[0] * L, top + q[1] * L))
	for i in range(DRIFTER_HALF.size() - 1, -1, -1):
		var q: Array = DRIFTER_HALF[i]
		if q[0] > 0.0:
			hull.append(Vector2(0.5 + q[0] * L, top + q[1] * L))
	_poly(hull, c)
	# cut lines: the spine, the shoulder seam and the two engine bays
	_ln(Vector2(0.5, top + 0.12 * L), Vector2(0.5, top + 0.7 * L), cut, 0.03)
	_ln(Vector2(0.5 - 0.09 * L, top + 0.1 * L), Vector2(0.5 + 0.09 * L, top + 0.1 * L), cut, 0.026)
	for sx: float in [-1.0, 1.0]:
		var ex := 0.5 + sx * 0.12 * L
		_poly(PackedVector2Array([Vector2(ex - 0.05 * L, top + L + 0.01), Vector2(ex + 0.05 * L, top + L + 0.01),
				Vector2(ex + 0.035 * L, top + 0.9 * L), Vector2(ex - 0.035 * L, top + 0.9 * L)]), cut)
	if _r.size.x >= 30.0: # the bridge, at 40 px
		_disc(Vector2(0.5, top + 0.36 * L), 0.045, cut)


static func _sort(c: Color, cut: Color) -> void:
	var w := 0.25
	for i in 3:
		var x := 0.2 + i * 0.3
		var h := 0.4 + i * 0.18
		_card_inlay(Vector2(x, 0.9), w, h, 0.0, c, cut)
