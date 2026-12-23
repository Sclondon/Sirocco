extends RefCounted
## The faction logos (the user, 2026-12-23: yes to art/concept/logos/logos_v1_gemini.jpeg, "redrawn by us as clean
## shapes"): our own drawing after that concept, in Godot 2D shapes in a 100-unit box, for the bakers only
## (tools/bake_logos.gd draws them into assets/ui/logos/logos.png; bake_cards and the banner and back bakers read that).
## Two versions of each:
##   crest: the full mark in its scalloped cartouche, from ~48 px up (banners, stations, the start pick, reputation,
##          large pop-ups);
##   figure: the main figure alone, thicker, no frame, moon ring or constellation, for anything smaller (card corners,
##          towed cards, radar, map, notices).
## Index k: 0 Ossuren (sun rising over dunes under a brick arch), 1 Vael (a drop holding a crescent, in a ring of moon
## phases), 2 Karst (an anvil under a rayed forge sun), 3 Nacre (a spiral shell under a constellation), 4 the Emperor
## (a spiked sun over a crown on a dais). Colours after the concept, blue, red and purple a little lighter so they show
## on black.
## Drawn in passes, combined by the baker: pass 0 ink, pass 1 cuts (white: cleared from pass 0), pass 2 ink over that,
## pass 3 cuts again. A pass with nothing to draw draws nothing.

const PASSES := 4
const COL := [
	[Color(0.93, 0.74, 0.27), Color(0.93, 0.74, 0.27)], # Ossuren: gold
	[Color(0.25, 0.43, 0.85), Color(0.88, 0.92, 1.0)], # Vael: sapphire, a pale moon
	[Color(0.66, 0.13, 0.2), Color(0.92, 0.44, 0.47), Color(1.0, 0.5, 0.17)], # Karst: maroon body, rose lines, ember sun
	[Color(0.68, 0.42, 0.92), Color(0.96, 0.93, 1.0)], # Nacre: violet, pearl
	[Color(0.96, 0.91, 0.72), Color(0.96, 0.91, 0.72)], # the Emperor: white-gold
]
const CUT := Color(1, 1, 1)


## The colour a faction's frame and main shapes take (for callers that draw round a logo).
static func main_col(k: int) -> Color:
	return COL[k][1] if k == 2 else COL[k][0]


## Draws logo k in a 100-unit box at ci's current transform.
static func draw(ci: CanvasItem, k: int, crest: bool, pass_: int) -> void:
	if not crest: # the figure fills the box: each one's own bounds blown up to 4..96
		var b: Rect2 = [Rect2(19, 24, 62, 60), Rect2(30, 22, 40, 52), Rect2(15, 22, 66, 58), Rect2(18, 22, 62, 62),
				Rect2(13, 20, 74, 56)][k]
		var s := 92.0 / maxf(b.size.x, b.size.y)
		var o := Vector2(50, 50) - b.get_center() * s
		ci.draw_set_transform(o, 0.0, Vector2(s, s))
	if crest and pass_ == 0:
		_frame(ci, main_col(k))
	match k:
		0: _ossuren(ci, crest, pass_)
		1: _vael(ci, crest, pass_)
		2: _karst(ci, crest, pass_)
		3: _nacre(ci, crest, pass_)
		4: _emperor(ci, crest, pass_)
	ci.draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------- shapes

## The cartouche: an arched cap top and bottom, shoulders with concave notched corners.
static func frame_points() -> PackedVector2Array:
	var p := PackedVector2Array()
	p.append_array(_ell(Vector2(50, 20), 27.0, 13.5, PI, TAU, 24)) # the cap: (23,20) .. (50,6.5) .. (77,20)
	p.append(Vector2(84, 20))
	p.append_array(_arc(Vector2(92, 20), 8.0, PI, PI * 0.5, 8, true)) # notch, curving in
	p.append(Vector2(92, 72))
	p.append_array(_arc(Vector2(92, 80), 8.0, -PI * 0.5, -PI, 8, true))
	p.append(Vector2(77, 80))
	p.append_array(_ell(Vector2(50, 80), 27.0, 13.5, 0.0, PI, 24))
	p.append(Vector2(16, 80))
	p.append_array(_arc(Vector2(8, 80), 8.0, 0.0, -PI * 0.5, 8, true))
	p.append(Vector2(8, 28))
	p.append_array(_arc(Vector2(8, 20), 8.0, PI * 0.5, 0.0, 8, true))
	p.append(Vector2(23, 20))
	return p


static func _frame(ci: CanvasItem, col: Color) -> void:
	var p := frame_points()
	p.append(p[0])
	ci.draw_polyline(p, col, 4.4, true)


static func _arc(c: Vector2, r: float, a0: float, a1: float, n: int, skip_first := false) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in range(1 if skip_first else 0, n + 1):
		var a := lerpf(a0, a1, float(i) / n)
		p.append(c + Vector2(cos(a), sin(a)) * r)
	return p


static func _ell(c: Vector2, rx: float, ry: float, a0: float, a1: float, n: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		p.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return p


## A band between two radii from a0 to a1.
static func _band(c: Vector2, r0: float, r1: float, a0: float, a1: float, n := 24) -> PackedVector2Array:
	var p := _arc(c, r1, a0, a1, n)
	var q := _arc(c, r0, a1, a0, n)
	p.append_array(q)
	return p


## A wedge ray from r0 to a point at r1, w wide at its foot.
static func _ray(c: Vector2, a: float, r0: float, r1: float, w: float) -> PackedVector2Array:
	var d := Vector2(cos(a), sin(a))
	var n := Vector2(-d.y, d.x)
	return PackedVector2Array([c + d * r0 + n * w * 0.5, c + d * r1, c + d * r0 - n * w * 0.5])


## A straight bar (a ray with a flat end).
static func _bar(c: Vector2, a: float, r0: float, r1: float, w: float) -> PackedVector2Array:
	var d := Vector2(cos(a), sin(a))
	var n := Vector2(-d.y, d.x) * w * 0.5
	return PackedVector2Array([c + d * r0 + n, c + d * r1 + n, c + d * r1 - n, c + d * r0 - n])


static func _star4(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var w := r * 0.28
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(w, -w), c + Vector2(r, 0), c + Vector2(w, w),
			c + Vector2(0, r), c + Vector2(-w, w), c + Vector2(-r, 0), c + Vector2(-w, -w)]), col)


static func _wave(x0: float, x1: float, y: float, amp: float, ph: float, n := 20) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n + 1:
		var x := lerpf(x0, x1, float(i) / n)
		p.append(Vector2(x, y + sin((x - x0) / (x1 - x0) * TAU * 1.0 + ph) * amp))
	return p


# ---------------------------------------------------------------- the five

## Ossuren: a sun rising over dunes, rays round it, a brick arch over all.
static func _ossuren(ci: CanvasItem, crest: bool, pass_: int) -> void:
	var g: Color = COL[0][0]
	var c := Vector2(50, 57)
	var bricks := 11 if crest else 7
	var rays := 13 if crest else 7
	if pass_ == 0:
		ci.draw_colored_polygon(_band(c, 22.0 if crest else 21.0, 30.5, PI, TAU), g)
		for i in rays:
			var a := PI + PI * (i + 0.5) / rays
			ci.draw_colored_polygon(_bar(c, a, 10.5, 19.0, (2.4 if crest else 4.2)), g)
		ci.draw_colored_polygon(_arc(c, 8.0, PI, TAU, 16), g)
		var dunes := PackedVector2Array([Vector2(19.5, 57), Vector2(80.5, 57), Vector2(80.5, 70)])
		dunes.append_array(_ell(Vector2(50, 70), 30.5, 13.5, 0.0, PI, 20))
		ci.draw_colored_polygon(dunes, g)
	elif pass_ == 1:
		for i in range(1, bricks):
			var a := PI + PI * i / bricks
			ci.draw_colored_polygon(_bar(c, a, 21.0, 32.0, 1.7 if crest else 2.6), CUT)
		ci.draw_line(Vector2(17, 58.2), Vector2(83, 58.2), CUT, 2.0 if crest else 2.8, true)
		var waves := [[64.0, 2.4, 0.4], [71.0, 2.6, 2.2], [77.5, 2.0, 4.0]] if crest else [[65.5, 2.6, 0.4], [74.0, 2.6, 2.6]]
		for w: Array in waves:
			ci.draw_polyline(_wave(16, 84, w[0], w[1], w[2]), CUT, 2.0 if crest else 3.0, true)


## Vael: a drop holding a crescent; in the crest a ring round it with moon phases, a bead above and a ring below.
static func _vael(ci: CanvasItem, crest: bool, pass_: int) -> void:
	var b: Color = COL[1][0]
	var pale: Color = COL[1][1]
	var cc := Vector2(50, 57)
	var r := 14.5 if crest else 17.0
	var tip := Vector2(50, 26) if crest else Vector2(50, 23)
	var drop := _drop(tip, cc, r)
	var moon := cc + Vector2(-1.5, 1.5)
	var mr := r * 0.58
	if crest:
		if pass_ == 0:
			var d2 := drop.duplicate()
			d2.append(d2[0])
			ci.draw_polyline(d2, b, 3.6, true)
			ci.draw_arc(Vector2(50, 54), 23.0, 0, TAU, 64, b, 2.4, true)
			ci.draw_circle(Vector2(50, 14.5), 4.2, b, true, -1.0, true)
			ci.draw_line(Vector2(50, 18), Vector2(50, 26), b, 2.2, true)
			ci.draw_line(Vector2(50, 77), Vector2(50, 81.5), b, 2.2, true)
			ci.draw_arc(Vector2(50, 85), 3.4, 0, TAU, 24, b, 2.2, true)
			ci.draw_circle(moon, mr, pale, true, -1.0, true)
			for a: float in [PI * 0.78, PI, PI * 1.22, PI * 0.22, 0.0, -PI * 0.22]:
				ci.draw_circle(Vector2(50, 54) + Vector2(cos(a), sin(a)) * 31.0, 4.0, b, true, -1.0, true)
		elif pass_ == 1:
			ci.draw_circle(moon + Vector2(3.6, -3.2), mr * 0.86, CUT, true, -1.0, true)
			for a: float in [PI * 0.78, PI, PI * 1.22, PI * 0.22, 0.0, -PI * 0.22]:
				var q := Vector2(50, 54) + Vector2(cos(a), sin(a)) * 31.0
				ci.draw_circle(q + Vector2(cos(a), sin(a)) * 2.3, 3.4, CUT, true, -1.0, true) # phases opening outward
	else:
		if pass_ == 0:
			ci.draw_colored_polygon(drop, b)
		elif pass_ == 1:
			ci.draw_circle(moon, mr + 2.2, CUT, true, -1.0, true) # a dark ring round the moon
		elif pass_ == 2:
			ci.draw_circle(moon, mr, pale, true, -1.0, true)
		elif pass_ == 3:
			ci.draw_circle(moon + Vector2(3.8, -3.4), mr * 0.84, CUT, true, -1.0, true)


static func _drop(tip: Vector2, c: Vector2, r: float) -> PackedVector2Array:
	var d := tip.distance_to(c)
	var t := acos(r / d)
	var p := PackedVector2Array([tip])
	p.append_array(_arc(c, r, -PI * 0.5 + t, -PI * 0.5 - t + TAU, 36))
	return p


## Karst: an anvil with a horn, a forge sun on it and bars of light fanning up.
static func _karst(ci: CanvasItem, crest: bool, pass_: int) -> void:
	var body: Color = COL[2][0]
	var line: Color = COL[2][1]
	var ember: Color = COL[2][2]
	var c := Vector2(50, 46)
	var rays := 11 if crest else 7
	var top := PackedVector2Array([Vector2(16, 47.5), Vector2(25, 46), Vector2(80, 46), Vector2(80, 53.5), Vector2(31, 53.5)])
	var foot := PackedVector2Array([Vector2(31, 53.5), Vector2(72, 53.5), Vector2(66, 59), Vector2(61, 66), Vector2(70, 72),
			Vector2(72, 79), Vector2(30, 79), Vector2(32, 72), Vector2(41, 66), Vector2(36, 59)])
	if pass_ == 0:
		for i in rays:
			var a := PI + PI * (i + 0.5) / rays
			var long := (i % 2 == 0) if crest else true
			ci.draw_colored_polygon(_bar(c, a, 12.0, (24.0 if long else 19.0) if crest else 23.0, 3.0 if crest else 4.8), line)
		ci.draw_colored_polygon(_arc(c, 8.5, PI, TAU, 16), ember)
		ci.draw_colored_polygon(foot, body)
		var f2 := foot.duplicate()
		f2.append(f2[0])
		ci.draw_polyline(f2, line, 2.0 if crest else 3.0, true)
		ci.draw_colored_polygon(top, line)
	elif pass_ == 1:
		ci.draw_line(Vector2(36, 46.6), Vector2(64, 46.6), CUT, 1.6 if crest else 2.4, true) # the sun's foot off the face
		ci.draw_line(Vector2(31, 54.2), Vector2(72, 54.2), CUT, 1.0 if crest else 1.6, true)
	elif pass_ == 2 and crest:
		for i in 3:
			ci.draw_line(Vector2(40 + i * 8, 77), Vector2(45 + i * 8, 72), line, 1.6, true)


## Nacre: a spiral shell, its whorl in violet with pearl chamber lines and a pearl coil at the heart; in the crest a
## constellation over it.
static func _nacre(ci: CanvasItem, crest: bool, pass_: int) -> void:
	var v: Color = COL[3][0]
	var pearl: Color = COL[3][1]
	var c := Vector2(49, 56)
	var rot := 0.9 # (the opening faces the lower right)
	var bk := 0.2
	var a0 := 29.0 / exp(bk * 3.2 * PI) # outer radius 29 at the end
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 61:
		var th := lerpf(PI, 3.2 * PI, float(i) / 60.0)
		var r := a0 * exp(bk * th)
		var d := Vector2(cos(th + rot), sin(th + rot))
		outer.append(c + d * r)
		inner.append(c + d * r * 0.56)
	inner.reverse()
	var shell := outer.duplicate()
	shell.append_array(inner)
	if pass_ == 0:
		ci.draw_colored_polygon(shell, v)
		var coil := PackedVector2Array()
		for i in 31:
			var th := lerpf(0.2, PI * 1.05, float(i) / 30.0)
			coil.append(c + Vector2(cos(th + rot), sin(th + rot)) * a0 * exp(bk * th) * 0.98)
		ci.draw_polyline(coil, pearl, 2.2 if crest else 3.2, true)
		ci.draw_circle(c, 3.6 if crest else 4.4, pearl, true, -1.0, true)
		if crest:
			var pts := [Vector2(23, 31), Vector2(34, 24), Vector2(47, 25)]
			for i in pts.size() - 1:
				ci.draw_line(pts[i], pts[i + 1], pearl, 1.0, true)
			ci.draw_line(Vector2(70, 30), Vector2(76, 42), pearl, 1.0, true)
			for q: Vector2 in pts:
				_star4(ci, q, 3.6, pearl)
			_star4(ci, Vector2(70, 30), 3.4, pearl)
			_star4(ci, Vector2(76, 42), 3.0, pearl)
			_star4(ci, Vector2(73, 73), 4.2, pearl)
	elif pass_ == 2: # pearl chamber walls across the whorl
		var n := 8 if crest else 5
		for i in n:
			var th := lerpf(1.35 * PI, 3.05 * PI, float(i) / (n - 1))
			var r := a0 * exp(bk * th)
			var d := Vector2(cos(th + rot), sin(th + rot))
			ci.draw_line(c + d * r * 0.6, c + d * r * 0.94, pearl, 1.4 if crest else 2.2, true)
		var rim := PackedVector2Array()
		for i in 41:
			var th := lerpf(1.2 * PI, 3.15 * PI, float(i) / 40.0)
			rim.append(c + Vector2(cos(th + rot), sin(th + rot)) * a0 * exp(bk * th) * 0.6)
		ci.draw_polyline(rim, pearl, 1.4 if crest else 2.2, true)


## The Emperor: a sun with long spikes, a crown before it, a dais under both.
static func _emperor(ci: CanvasItem, crest: bool, pass_: int) -> void:
	var g: Color = COL[4][0]
	var c := Vector2(50, 47)
	var crown := PackedVector2Array([Vector2(34, 63), Vector2(34, 52), Vector2(40, 56.5), Vector2(45, 48.5), Vector2(50, 54),
			Vector2(55, 48.5), Vector2(60, 56.5), Vector2(66, 52), Vector2(66, 63)])
	if pass_ == 0:
		var n := 13 if crest else 9
		for i in n:
			var a := PI * 1.0 - 0.18 + (PI + 0.36) * i / (n - 1)
			var long := i % 2 == 0
			var r1 := (36.0 if (i == 0 or i == n - 1) else (27.0 if long else 19.0)) if crest else (32.0 if (i == 0 or i == n - 1) else (26.0 if long else 20.0))
			ci.draw_colored_polygon(_ray(c, a, 9.0, r1, (4.2 if crest else 6.0) * (1.0 if long else 0.8)), g)
		ci.draw_circle(c, 11.0, g, true, -1.0, true)
	elif pass_ == 1:
		ci.draw_arc(c, 12.6, 0, TAU, 48, CUT, 2.0 if crest else 2.8, true)
		var cr2 := crown.duplicate()
		cr2.append(cr2[0])
		ci.draw_polyline(cr2, CUT, 3.4 if crest else 4.4, true)
		ci.draw_colored_polygon(crown, CUT)
	elif pass_ == 2:
		ci.draw_colored_polygon(crown, g)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(25, 66), Vector2(75, 66), Vector2(71, 75), Vector2(29, 75)]), g)
		ci.draw_rect(Rect2(25, 59, 6, 6), g)
		ci.draw_rect(Rect2(69, 59, 6, 6), g)
	elif pass_ == 3:
		for i in (5 if crest else 3):
			var x := 50.0 + (i - (2 if crest else 1)) * (9.0 if crest else 12.0)
			var r := 1.9 if crest else 2.6
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x, 70.5 - r), Vector2(x + r, 70.5), Vector2(x, 70.5 + r), Vector2(x - r, 70.5)]), CUT)
