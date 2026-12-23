extends SceneTree
## Card back candidates (the user, 2026-12-23: "We need to design a card back", then "That doubles as the logo for the
## game"). Each candidate is a MARK (one flat shape, half-turn symmetric, a logo by itself) set in an engraved back
## (night blue, old gold, a little silver; the same upside down). Writes to art/cards/backs_v1/:
##   mark_<k>.png  512 x 512, white on clear (tint it: gold on night, black on white, any size)
##   back_<k>.png  432 x 720, the back at 2x the atlas card (216 x 360 units)
## Candidates: 1 Gust (two streams of sand turning round a star: a barred spiral, an S, a gust), 2 Mirage (a sun in a
## ring cut by a dune's slip face: the sun above, its reflection below), 3 Throne (an eight-pointed pinwheel star with
## a whirl at its heart). Sheet: tools/card_sheet.gd --backs=<k>.
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 640x480 --path . -s res://tools/bake_backs.gd

const OUT := "res://art/cards/backs_v1"
const U := Vector2(216, 360) # the card, in atlas units
const SS := 2.0 # back_<k>.png is drawn at 2x the atlas card
const NIGHT := Color(0.035, 0.055, 0.14)
const NIGHT_FOOT := Color(0.012, 0.02, 0.06)
const GOLD := Color(0.95, 0.77, 0.42)
const GOLD_D := Color(0.42, 0.29, 0.1)
const SILVER := Color(0.76, 0.81, 0.9)
const C := Vector2(108, 180)
const CHOSEN := 4 # the user, 2026-12-23: "I like the symbol of the left one but rhe bg of the middle one": Gust on Mirage's ground

var vp: SubViewport
var painter: Painter
var marks: Array[ImageTexture] = []
var emblems: Array[ImageTexture] = []


class Painter extends Node2D:
	var fn: Callable
	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)


func _initialize() -> void:
	vp = SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	painter = Painter.new()
	vp.add_child(painter)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for k in 3:
		var img := _raster(mark_polys(k + 1))
		img.save_png("%s/mark_%d.png" % [OUT, k + 1])
		var tex := ImageTexture.create_from_image(img)
		marks.append(tex)
		print("MARK ", k + 1)
	var atlas := load(GoodsCard.PATH) as Image
	for f in 4:
		var em := atlas.get_region(GoodsCard.emblem_small_rect(f))
		em.convert(Image.FORMAT_RGBA8)
		for y in em.get_height():
			for x in em.get_width():
				em.set_pixel(x, y, Color(1, 1, 1, em.get_pixel(x, y).a))
		emblems.append(ImageTexture.create_from_image(em))
	for k in 4:
		var img: Image = await _render(Vector2i(roundi(U.x * SS), roundi(U.y * SS)), _back.bind(k + 1))
		img.save_png("%s/back_%d.png" % [OUT, k + 1])
		if k + 1 == CHOSEN: # the chosen back, at the atlas card's size, for GoodsCard (face_down)
			var small := img.duplicate() as Image
			small.resize(roundi(U.x), roundi(U.y), Image.INTERPOLATE_LANCZOS)
			small.save_png(GoodsCard.BACK_PATH)
		print("BACK ", k + 1)
	print("BACKS done")
	quit()


func _render(sz: Vector2i, fn: Callable) -> Image:
	vp.size = sz * 2 # (drawn at 2x again and filtered down)
	painter.scale = Vector2.ONE * SS * 2.0
	painter.fn = fn
	painter.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(sz.x, sz.y, Image.INTERPOLATE_LANCZOS)
	return img


# ---------------------------------------------------------------- the marks (unit space: centre 0, reach about 1)

static func rot180(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in poly:
		out.append(-q)
	return out


static func circle(r: float, n := 128, c := Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out


## A stream: a band along a widening spiral from r0 to r1 over `sweep`, `w0` wide near its root, tapering to a point;
## its root rounded off a little.
static func arm(r0: float, r1: float, a0: float, sweep: float, w0: float, n := 80) -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n + 1:
		var t := float(i) / n
		var r := lerpf(r0, r1, pow(t, 0.85))
		var a := a0 + sweep * t
		var dir := Vector2(cos(a), sin(a))
		var grow := smoothstep(0.0, 0.14, t) * 0.45 + 0.55
		var w := w0 * grow * pow(1.0 - t, 0.75) * 0.5
		# (the width is laid along the radius, so a tight turn can never fold the band over itself)
		left.append(dir * (r + w))
		right.append(dir * maxf(r - w, 0.0))
	right.reverse()
	return left + right


## A four-pointed star (points up, down and to the sides).
static func star4(r: float, inner: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 8:
		var a := -PI * 0.5 + PI * 0.25 * i
		out.append(Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else inner))
	return out


static func union(polys: Array) -> Array:
	var acc: Array = [polys[0]]
	for i in range(1, polys.size()):
		var nxt: Array = []
		var cur: PackedVector2Array = polys[i]
		var rest: Array = []
		for a: PackedVector2Array in acc:
			if Geometry2D.intersect_polygons(a, cur).is_empty():
				rest.append(a)
			else:
				var m := Geometry2D.merge_polygons(a, cur)
				cur = m[0]
				for j in range(1, m.size()):
					rest.append(m[j])
		nxt = rest
		nxt.append(cur)
		acc = nxt
	return acc


## Every polygon of mark k, to be filled even-odd (holes come back as their own polygons).
static func mark_polys(k: int) -> Array:
	var out: Array = []
	match k:
		1: # Gust: two streams of sand turning round a star, an S and a barred spiral at once
			var a := arm(0.36, 1.0, PI * 0.02, PI * 1.42, 0.27)
			out.append(a)
			out.append(rot180(a))
			out.append(star4(0.22, 0.06))
		2: # Mirage: a sun in a ring, cut by a dune's slip face; above the sun, below its reflection
			var band := PackedVector2Array()
			var lo := PackedVector2Array()
			for i in 121:
				var x := lerpf(-1.2, 1.2, i / 120.0)
				var y := -0.24 * tanh(2.8 * x) + 0.06 * x
				band.append(Vector2(x, y - 0.075))
				lo.append(Vector2(x, y + 0.075))
			lo.reverse()
			band += lo
			for shape: PackedVector2Array in [circle(0.6), circle(0.96), circle(0.8)]:
				for piece: PackedVector2Array in Geometry2D.clip_polygons(shape, band):
					out.append(piece)
		3: # Throne: an eight-pointed pinwheel star (long points square, short ones between) round a whirl
			var star := PackedVector2Array()
			for i in 8:
				var base := PI * 0.25 * i - PI * 0.5
				var tip_r := 1.0 if i % 2 == 0 else 0.6
				var bend := 0.17 if i % 2 == 0 else 0.13 # each tip leans the same way round: the star turns
				star.append(Vector2(cos(base - PI / 8.0), sin(base - PI / 8.0)) * 0.34)
				star.append(Vector2(cos(base + bend), sin(base + bend)) * tip_r)
			for piece: PackedVector2Array in Geometry2D.clip_polygons(star, circle(0.25)):
				out.append(piece)
			var w := arm(0.045, 0.22, PI * 0.1, PI * 1.05, 0.13, 40)
			out.append(w)
			out.append(rot180(w))
	return out


## Fills the polygons even-odd into a 512 px white-on-clear picture (worked at 1024 and filtered down).
static func _raster(polys: Array, size := 512) -> Image:
	var n := size * 2
	var k := n * 0.46
	var mid := Vector2(n, n) * 0.5
	var cover := PackedByteArray()
	cover.resize(n * n)
	for poly: PackedVector2Array in polys:
		var px := PackedVector2Array()
		var lo := Vector2(INF, INF)
		var hi := -lo
		for q in poly:
			var p := mid + q * k
			px.append(p)
			lo = lo.min(p)
			hi = hi.max(p)
		for y in range(maxi(0, floori(lo.y)), mini(n, ceili(hi.y) + 1)):
			for x in range(maxi(0, floori(lo.x)), mini(n, ceili(hi.x) + 1)):
				if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), px):
					cover[y * n + x] ^= 1
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			img.set_pixel(x, y, Color(1, 1, 1, float(cover[y * n + x])))
	img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return img


# ---------------------------------------------------------------- the backs (atlas units, 216 x 360)

func _back(p: Painter, k: int) -> void:
	var pts := _round_rect(Rect2(2, 2, U.x - 4, U.y - 4), 12)
	var cols := PackedColorArray()
	for q in pts:
		var t := absf(q.y - C.y) / C.y # (lightest across the middle, the same both ways up)
		cols.append(NIGHT.lerp(NIGHT_FOOT, t))
	p.draw_polygon(pts, cols)
	_dust(p, k)
	match k:
		1: _gust_field(p)
		2: _mirage_field(p)
		3: _throne_field(p)
		4: _wind_field(p)
	_border(p)
	var r: float = [68.0, 74.0, 66.0, GUST_R][k - 1] # the mark's reach, in card units
	var m := 0 if k == 4 else k - 1 # 4: Gust on Mirage's ground
	var d := r * 2.0 / 0.92
	var box := Rect2(C - Vector2(d, d) * 0.5, Vector2(d, d))
	p.draw_texture_rect(marks[m], box.grow(2.2), false, GOLD_D)
	p.draw_texture_rect(marks[m], box, false, GOLD)


static func _round_rect(r: Rect2, rad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
			Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	for i in 4:
		for j in 7:
			var a := -PI * 0.5 + PI * 0.5 * i + PI * 0.5 * j / 6.0
			out.append((cs[i] as Vector2) + Vector2(cos(a), sin(a)) * rad)
	return out


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out


## Every mark drawn twice, the second turned a half turn about the card's middle (so the back reads the same both
## ways up).
func _both(p: Painter, fn: Callable) -> void:
	fn.call(p)
	p.draw_set_transform(C * 2.0, PI)
	fn.call(p)
	p.draw_set_transform(Vector2.ZERO, 0.0)


func _dust(p: Painter, k: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + k
	var spots: Array = []
	for i in 60:
		spots.append([Vector2(rng.randf_range(14, U.x - 14), rng.randf_range(14, C.y)), rng.randf_range(0.4, 1.1)])
	_both(p, func(q: Painter) -> void:
		for s: Array in spots:
			q.draw_circle(s[0], s[1], Color(SILVER, 0.55), true, -1.0, true))


func _star(p: Painter, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for q in star4(r, r * 0.28):
		pts.append(c + q)
	p.draw_colored_polygon(pts, col)


## The border, all four sides alike: an old-gold rule, a silver hairline, a second gold rule; fans in the corners
## and a diamond at each side's middle.
func _border(p: Painter) -> void:
	p.draw_polyline(_closed(_round_rect(Rect2(5, 5, U.x - 10, U.y - 10), 10)), GOLD, 2.6, true)
	p.draw_polyline(_closed(_round_rect(Rect2(10, 10, U.x - 20, U.y - 20), 7)), SILVER, 0.9, true)
	p.draw_polyline(_closed(_round_rect(Rect2(14, 14, U.x - 28, U.y - 28), 5)), GOLD, 1.3, true)
	for cx in [14.0, U.x - 14.0]:
		for cy in [14.0, U.y - 14.0]:
			var c := Vector2(cx, cy)
			var inward := Vector2(signf(C.x - cx), signf(C.y - cy))
			var a0 := inward.angle() - PI * 0.25
			for r in [10.0, 15.0]:
				p.draw_arc(c, r, a0, a0 + PI * 0.5, 12, GOLD if r > 12.0 else SILVER, 1.1, true)
			for j in 5:
				var a := a0 + PI * 0.5 * (j + 0.5) / 5.0
				p.draw_line(c + Vector2(cos(a), sin(a)) * 4.0, c + Vector2(cos(a), sin(a)) * 9.0, GOLD, 0.9, true)
			_star(p, c + inward * 21.0, 3.2, GOLD)
	for m in [Vector2(C.x, 14), Vector2(C.x, U.y - 14), Vector2(14, C.y), Vector2(U.x - 14, C.y)]:
		var pts := PackedVector2Array([m + Vector2(0, -4.5), m + Vector2(4.5, 0), m + Vector2(0, 4.5), m + Vector2(-4.5, 0)])
		p.draw_colored_polygon(pts, NIGHT_FOOT)
		p.draw_polyline(_closed(pts), GOLD, 1.2, true)


## 1 Gust's back: the galaxy as a mandala. A ring of moon phases round the mark, a fine spiral of dust turning with
## it, star-chart lines from the ring out to the border with stars at their joints.
func _gust_field(p: Painter) -> void:
	var rr := 82.0
	p.draw_arc(C, rr - 7.0, 0, TAU, 96, SILVER, 0.9, true)
	p.draw_arc(C, rr + 7.0, 0, TAU, 96, GOLD, 1.4, true)
	for i in 8: # moon phases, each lit on its outer side, opposite moons alike (a half turn maps one onto the other)
		var a := -PI * 0.5 + TAU * i / 8.0
		var mc := C + Vector2(cos(a), sin(a)) * rr
		# the lit part: the disc less a copy of it moved toward the middle (far: full; near: a thin crescent)
		var shift: float = [2.4, 1.3, 0.75, 0.35][i % 4] * 5.2
		p.draw_circle(mc, 5.2, NIGHT_FOOT, true, -1.0, true)
		var lit := Geometry2D.clip_polygons(circle(5.2, 32, mc), circle(5.2, 32, mc - Vector2(cos(a), sin(a)) * shift))
		for piece: PackedVector2Array in lit:
			if not Geometry2D.is_polygon_clockwise(piece):
				p.draw_colored_polygon(piece, Color(SILVER, 0.9))
		p.draw_arc(mc, 5.2, 0, TAU, 20, GOLD, 1.0, true)
	_both(p, func(q: Painter) -> void:
		# star chart: lines from the ring to the border, joined by stars
		var nodes := [Vector2(34, 40), Vector2(66, 62), Vector2(108, 30), Vector2(150, 62), Vector2(182, 40),
				Vector2(24, 112), Vector2(192, 112)]
		for e in [[0, 1], [1, 2], [2, 3], [3, 4], [0, 5], [4, 6]]:
			q.draw_line(nodes[e[0]], nodes[e[1]], Color(SILVER, 0.6), 0.8, true)
		for a_deg in [-150.0, -118.0, -90.0, -62.0, -30.0]:
			var a := deg_to_rad(a_deg)
			var from := C + Vector2(cos(a), sin(a)) * (rr + 9.0)
			var best: Vector2 = nodes[0]
			for nd: Vector2 in nodes:
				if (nd - C).normalized().dot(Vector2(cos(a), sin(a))) > (best - C).normalized().dot(Vector2(cos(a), sin(a))):
					best = nd
			q.draw_line(from, best, Color(GOLD, 0.7), 0.8, true)
		for i in nodes.size():
			_star(q, nodes[i], 3.6 if i == 2 else 2.6, GOLD if i % 2 == 0 else SILVER)
		pass)


## 2 Mirage's back: above, a dune sea under streaming wind and grains with a ship crossing; below, the same turned
## (its reflection); a halo of fine rays round the mark.
func _mirage_field(p: Painter) -> void:
	for i in 48:
		var a := TAU * i / 48.0
		var long := 96.0 if i % 2 == 0 else 88.0
		p.draw_line(C + Vector2(cos(a), sin(a)) * 80.0, C + Vector2(cos(a), sin(a)) * long, GOLD if i % 4 == 0 else Color(SILVER, 0.7), 0.9, true)
	_both(p, func(q: Painter) -> void:
		for j in 3: # dune ridges, each with a sharp slip face
			var pts := PackedVector2Array()
			for i in 61:
				var x := lerpf(16, U.x - 16, i / 60.0)
				var y := 70.0 + j * 13.0 - 7.0 * tanh(3.0 * sin((x / 34.0) + j * 1.3)) - j * 2.0
				pts.append(Vector2(x, y))
			q.draw_polyline(pts, GOLD if j == 0 else Color(GOLD, 0.6), 1.2 - j * 0.25, true)
		for j in 4: # wind: long streaming lines
			var pts := PackedVector2Array()
			for i in 41:
				var t := i / 40.0
				pts.append(Vector2(lerpf(18, U.x - 18, t), 30.0 + j * 7.0 + sin(t * 5.0 + j) * 3.0 - t * 6.0))
			q.draw_polyline(pts, Color(SILVER, 0.55), 0.7, true)
		var rng := RandomNumberGenerator.new()
		rng.seed = 9
		for i in 40: # grains riding the wind
			var x := rng.randf_range(18, U.x - 18)
			q.draw_circle(Vector2(x, rng.randf_range(24, 64) - (x - 18) * 0.03), rng.randf_range(0.5, 1.1), GOLD, true, -1.0, true)
		# the ship crossing, a long low silhouette
		var s := Vector2(70, 48)
		var hull := PackedVector2Array([s + Vector2(-16, 0), s + Vector2(-6, -3), s + Vector2(10, -3.5), s + Vector2(20, 0),
				s + Vector2(10, 2.5), s + Vector2(-8, 2.5)])
		q.draw_colored_polygon(hull, GOLD)
		q.draw_line(s + Vector2(-16, 0), s + Vector2(-34, -1.5), Color(SILVER, 0.7), 0.8, true))


## 3 Throne's back: the mark in a lozenge of double gold rules with beads, rays between, the four houses' emblems
## small in plain gold at the corners, all four sides alike.
func _throne_field(p: Painter) -> void:
	for g in [0.0, 6.0]:
		var pts := PackedVector2Array([C + Vector2(0, -150 - g), C + Vector2(86 + g * 0.6, 0), C + Vector2(0, 150 + g),
				C + Vector2(-86 - g * 0.6, 0)])
		p.draw_polyline(_closed(pts), GOLD if g == 0.0 else SILVER, 1.4 if g == 0.0 else 0.8, true)
	for i in 64:
		var a := TAU * i / 64.0
		var d := Vector2(cos(a), sin(a))
		var long := 120.0 if i % 8 == 0 else (96.0 if i % 2 == 0 else 86.0)
		p.draw_line(C + d * 72.0, C + d * minf(long, _lozenge_reach(d) - 4.0), GOLD if i % 8 == 0 else Color(SILVER, 0.6), 0.9, true)
	for i in 16:
		var t := (i + 0.5) / 16.0
		var side := i / 4
		var corners := [C + Vector2(0, -150), C + Vector2(86, 0), C + Vector2(0, 150), C + Vector2(-86, 0)]
		var q: Vector2 = (corners[side] as Vector2).lerp(corners[(side + 1) % 4], fmod(t * 4.0, 1.0))
		p.draw_circle(q, 1.4, GOLD, true, -1.0, true)
	var spots := [Vector2(40, 44), Vector2(U.x - 40, 44), Vector2(U.x - 40, U.y - 44), Vector2(40, U.y - 44)]
	for f in 4:
		var c: Vector2 = spots[f]
		p.draw_arc(c, 17.0, 0, TAU, 32, GOLD, 1.2, true)
		p.draw_arc(c, 20.0, 0, TAU, 32, Color(SILVER, 0.6), 0.7, true)
		p.draw_texture_rect(emblems[f], Rect2(c - Vector2(11, 11), Vector2(22, 22)), false, GOLD)


func _lozenge_reach(d: Vector2) -> float:
	return 1.0 / (absf(d.x) / 86.0 + absf(d.y) / 150.0)


# ---------------------------------------------------------------- 4: the chosen back (the user, 2026-12-23: "I like the
# symbol of the left one but rhe bg of the middle one"): Gust on Mirage's ground. Dunes, wind, grains and the ship
# crossing above, their half-turn below; the wind's lines run in from the card's edge, along the outside of Gust's
# arm, off its tip and away, so the swirl is born from the wind (the same both ways up).

const GUST_R := 68.0 # Gust's reach on the back: one unit of the mark, in card units


## Gust's first arm at t (0 root .. 1 tip), the same sums as `arm`: [the direction from the middle, the outer edge's
## distance from the middle] in card units.
static func gust_edge(t: float) -> Array:
	var r := lerpf(0.36, 1.0, pow(t, 0.85))
	var a := PI * 0.02 + PI * 1.42 * t
	var grow := smoothstep(0.0, 0.14, t) * 0.45 + 0.55
	var w := 0.27 * grow * pow(1.0 - t, 0.75) * 0.5
	return [Vector2(cos(a), sin(a)), (r + w) * GUST_R]


static func _hermite(p0: Vector2, t0: Vector2, p1: Vector2, t1: Vector2, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		var s := float(i) / n
		var s2 := s * s
		var s3 := s2 * s
		out.append(p0 * (2 * s3 - 3 * s2 + 1) + t0 * (s3 - 2 * s2 + s) + p1 * (-2 * s3 + 3 * s2) + t1 * (s3 - s2))
	return out


## One stream: in from the left edge a little below where it meets the arm, along the arm `gap` outside its edge from T_IN to the tip,
## and away to the right edge at y_out.
static func wind_stream(gap: float, y_out: float) -> PackedVector2Array:
	const T_IN := 0.8
	var path := PackedVector2Array()
	var hug := PackedVector2Array()
	for i in 25:
		var t := lerpf(T_IN, 1.0, i / 24.0)
		var e: Array = gust_edge(t)
		hug.append(C + (e[0] as Vector2) * ((e[1] as float) + gap))
	var t_in := (hug[1] - hug[0]).normalized()
	var t_out := (hug[24] - hug[23]).normalized()
	var start := Vector2(17, hug[0].y + 26.0)
	var reach := (hug[0] - start).length()
	var lead := ((hug[0] - start).normalized() + Vector2(1, 0)).normalized() # in level from the edge, turning toward the arm
	path += _hermite(start, lead * reach * 0.8, hug[0], t_in * reach * 0.9, 24)
	path += hug.slice(1)
	var end := Vector2(U.x - 17, y_out)
	path += _hermite(hug[24], t_out * (end - hug[24]).length() * 1.3, end, Vector2(1, -0.25) * (end - hug[24]).length(), 24).slice(1)
	return path


func _wind_field(p: Painter) -> void:
	var streams: Array = []
	for j in 5:
		streams.append(wind_stream(3.0 + j * 5.5, 96.0 - j * 11.0))
	# a few fine rays far out round the mark, faint (the depth Mirage's halo gave, kept off the mark)
	for i in 64:
		var a := TAU * i / 64.0
		var d := Vector2(cos(a), sin(a))
		p.draw_line(C + d * 84.0, C + d * (98.0 if i % 4 == 0 else 91.0), Color(GOLD if i % 8 == 0 else SILVER, 0.22), 0.7, true)
	_both(p, func(q: Painter) -> void:
		# a soft glow along the horizon under the dunes
		for half in 2: # (up to the dunes and down past them, soft both ways)
			var y0 := 44.0 if half == 0 else 80.0
			var y1 := 80.0 if half == 0 else 112.0
			var a0 := 0.0 if half == 0 else 0.07
			var a1 := 0.07 if half == 0 else 0.0
			q.draw_polygon(PackedVector2Array([Vector2(14, y0), Vector2(U.x - 14, y0), Vector2(U.x - 14, y1), Vector2(14, y1)]),
					PackedColorArray([Color(GOLD, a0), Color(GOLD, a0), Color(GOLD, a1), Color(GOLD, a1)]))
		# three ranges of dunes, far to near: long smooth windward slopes, one sharp crest each, filled dark gold
		# fading down
		for j in 3:
			var base := 66.0 + j * 12.0
			var amp := 7.0 + j * 2.5
			var wl := 74.0 - j * 10.0
			var ridge := PackedVector2Array()
			for i in 121:
				var x := lerpf(15, U.x - 15, i / 120.0)
				var u := fposmod(x / wl + j * 0.37 + 0.2, 1.0)
				var h := sin(PI * 0.5 * u / 0.78) if u < 0.78 else pow(1.0 - (u - 0.78) / 0.22, 1.6)
				ridge.append(Vector2(x, base - amp * h))
			var fill := ridge.duplicate()
			var cols := PackedColorArray()
			for k in ridge.size():
				cols.append(Color(GOLD_D, 0.55 + j * 0.15))
			for k in range(ridge.size() - 1, -1, -1):
				fill.append(ridge[k] + Vector2(0, 16.0 + j * 3.0))
				cols.append(Color(GOLD_D, 0.0))
			q.draw_polygon(fill, cols)
			q.draw_polyline(ridge, Color(GOLD, 0.45 + j * 0.2), 0.7 + j * 0.2, true)
		for j in 3: # the high wind
			var pts := PackedVector2Array()
			for i in 41:
				var t := i / 40.0
				pts.append(Vector2(lerpf(18, U.x - 18, t), 25.0 + j * 7.0 + sin(t * 5.0 + j) * 3.0 - t * 6.0))
			q.draw_polyline(pts, Color(SILVER, 0.45), 0.7, true)
		for j in streams.size(): # the streams that make the swirl
			q.draw_polyline(streams[j], GOLD if j == 0 else Color(SILVER, 0.62 - j * 0.07), 1.1 if j == 0 else 0.75, true)
		var rng := RandomNumberGenerator.new()
		rng.seed = 9
		for i in 46: # grains riding the streams
			var s: PackedVector2Array = streams[rng.randi_range(0, streams.size() - 1)]
			var at := s[rng.randi_range(0, s.size() - 1)] + Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5))
			q.draw_circle(at, rng.randf_range(0.5, 1.1), GOLD, true, -1.0, true)
		for i in 18: # and a few in the high wind
			var x := rng.randf_range(18, U.x - 18)
			q.draw_circle(Vector2(x, rng.randf_range(22, 44) - (x - 18) * 0.03), rng.randf_range(0.5, 1.0), GOLD, true, -1.0, true)
		for st: Array in [[Vector2(34, 30), 2.6], [Vector2(150, 22), 2.0], [Vector2(186, 52), 2.2]]: # a few bright stars
			_star(q, st[0], st[1], Color(SILVER, 0.85))
		# the ship crossing: a long dune-barge hull, a raised bridge, a tail fin, the engine's glow and its trail
		var o := Vector2(78, 36)
		var hull := PackedVector2Array([Vector2(24, 0.6), Vector2(16, -1.6), Vector2(9, -2.2), Vector2(6, -4.6),
				Vector2(-1, -4.8), Vector2(-4, -2.8), Vector2(-11, -2.8), Vector2(-15, -7.2), Vector2(-18.5, -7.2),
				Vector2(-17.5, -2.6), Vector2(-21, -2.4), Vector2(-21, 2.6), Vector2(-12, 3.4), Vector2(8, 3.2), Vector2(17, 2.0)])
		var pts := PackedVector2Array()
		for v in hull:
			pts.append(o + v)
		q.draw_colored_polygon(pts, GOLD)
		q.draw_line(o + Vector2(-2.5, -3.4), o + Vector2(4.5, -3.4), NIGHT, 0.7, true) # the bridge's window band
		q.draw_line(o + Vector2(-12, 0.6), o + Vector2(12, 0.6), Color(GOLD_D, 0.9), 0.6, true) # a hull seam
		q.draw_circle(o + Vector2(-22.5, 0.1), 1.8, Color(SILVER, 0.9), true, -1.0, true)
		q.draw_line(o + Vector2(-24, 0.1), o + Vector2(-46, -1.4), Color(SILVER, 0.6), 0.9, true))
