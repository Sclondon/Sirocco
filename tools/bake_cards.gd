extends SceneTree
## Bakes the goods cards (GoodsCard, scripts/ui/goods_card.gd) into ONE picture, assets/ui/cards/cards.png: the
## engraved frame (white, tinted in the game by the world's metal), the dark card, the frame's glow, and one engraved
## scene per good. Our own art: drawn with Godot's 2D lines at 2x in a viewport, then filtered down, so it needs a
## window (a renderer). Lines are kept bold and few: a card is ~108 px wide on a 390-wide phone, half a texel a pixel.
##   "$G" --audio-driver Dummy --position 400,1500 --path . -s res://tools/bake_cards.gd   then   "$G" --headless --path . --import

const S := 2.0 # drawn at 2x, filtered down
const OUT := "res://assets/ui/cards/cards.png"
const ATLAS := Vector2i(1024, 816)
const E := Color(1.0, 0.94, 0.8) # engraving, in the scenes (the frame's lines are pure white)
const W := Color(1, 1, 1)
const ORANGE := Color(0.98, 0.52, 0.14)
const MAGENTA := Color(0.95, 0.32, 0.75)
const AZ := [Color(0.3, 0.62, 1.0), Color(0.3, 0.95, 0.9), Color(0.68, 0.45, 1.0)]

var vp: SubViewport
var painter: Painter
var rng := RandomNumberGenerator.new()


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
	painter.scale = Vector2(S, S)
	vp.add_child(painter)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/cards"))
	var atlas := Image.create(ATLAS.x, ATLAS.y, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	var c := GoodsCard.CARD
	var lines: Image = await _render(c.x, c.y, _lines)
	_whiten(lines)
	atlas.blit_rect(lines, Rect2i(Vector2i.ZERO, c), GoodsCard.LINES.position)
	var ground: Image = await _render(c.x, c.y, _ground)
	atlas.blit_rect(ground, Rect2i(Vector2i.ZERO, c), GoodsCard.GROUND.position)
	var glow := _glow(lines)
	atlas.blit_rect(glow, Rect2i(Vector2i.ZERO, GoodsCard.GLOW.size), GoodsCard.GLOW.position)
	for slot in GoodsCard.SLOTS:
		var sc: Image = await _render(GoodsCard.SCENE.x, GoodsCard.SCENE.y, _scene.bind(slot))
		_bolden(sc)
		_arch_mask(sc)
		var r := GoodsCard.scene_rect(slot)
		atlas.blit_rect(sc, Rect2i(Vector2i.ZERO, r.size), r.position)
		print("SCENE ", slot)
	for k in GoodsCard.SUIT_COUNT:
		var em: Image = await _render(GoodsCard.EMBLEM_SIZE, GoodsCard.EMBLEM_SIZE, _emblem.bind(k))
		var r := GoodsCard.emblem_rect(k)
		atlas.blit_rect(em, Rect2i(Vector2i.ZERO, r.size), r.position)
	atlas.save_png(OUT)
	print("CARDS done ", OUT)
	quit()


func _render(w: int, h: int, fn: Callable) -> Image:
	vp.size = Vector2i(roundi(w * S), roundi(h * S))
	rng.seed = 1234 + w + h
	painter.fn = fn
	painter.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(w, h, Image.INTERPOLATE_LANCZOS) # (premultiplied while filtering, so edges stay clean)
	for y in h:
		for x in w:
			var p := img.get_pixel(x, y)
			if p.a > 0.004:
				img.set_pixel(x, y, Color(minf(p.r / p.a, 1.0), minf(p.g / p.a, 1.0), minf(p.b / p.a, 1.0), p.a))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return img


## Thickens every engraved line by about a texel (half a pixel on a phone), so the scenes hold at card size.
func _bolden(img: Image) -> void:
	var src := img.duplicate() as Image
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			var best := src.get_pixel(x, y)
			var a := best.a
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q := Vector2i(x, y) + o
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h:
					continue
				var n := src.get_pixel(q.x, q.y)
				if n.a * 0.7 > a:
					a = n.a * 0.7
					if n.a > best.a:
						best = n
			img.set_pixel(x, y, Color(best.r, best.g, best.b, a))


func _whiten(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			img.set_pixel(x, y, Color(1, 1, 1, img.get_pixel(x, y).a))


## The frame's lines, blurred, over GLOW_K x the card (so the halo reaches past its edge).
func _glow(lines: Image) -> Image:
	var c := GoodsCard.CARD
	var pad := Vector2i(roundi(c.x * (GoodsCard.GLOW_K - 1.0) * 0.5), roundi(c.y * (GoodsCard.GLOW_K - 1.0) * 0.5))
	var big := Image.create(c.x + pad.x * 2, c.y + pad.y * 2, false, Image.FORMAT_RGBA8)
	big.fill(Color(1, 1, 1, 0))
	big.blend_rect(lines, Rect2i(Vector2i.ZERO, c), pad)
	var out := GoodsCard.GLOW.size
	var blur := big.duplicate() as Image
	blur.resize(out.x / 4, out.y / 4, Image.INTERPOLATE_BILINEAR)
	blur.resize(out.x, out.y, Image.INTERPOLATE_CUBIC)
	for y in out.y:
		for x in out.x:
			var a := clampf(blur.get_pixel(x, y).a * 2.2, 0.0, 1.0)
			blur.set_pixel(x, y, Color(1, 1, 1, a))
	return blur


## The scene's arch: everything outside the window's shape is cut away, with a soft one-texel edge.
func _arch_mask(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var r := w * 0.5
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := 0.0
			if p.y < r:
				d = p.distance_to(Vector2(r, r)) - r
			else:
				d = maxf(-p.x, p.x - w)
			var k := clampf(0.5 - d - 1.5, 0.0, 1.0) # (pulled 1.5 inside, under the frame's arch line)
			if k < 1.0:
				var c := img.get_pixel(x, y)
				c.a *= k
				img.set_pixel(x, y, c)


# ---------------------------------------------------------------- shared shapes (card texels)

func _arch_points(x0: float, y0: float, w: float, h: float, grow := 0.0) -> PackedVector2Array:
	var r := w * 0.5 + grow
	var c := Vector2(x0 + w * 0.5, y0 + w * 0.5)
	var pts := PackedVector2Array()
	pts.append(Vector2(c.x - r, y0 + h + grow))
	for i in 49:
		var a := PI + PI * i / 48.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	pts.append(Vector2(c.x + r, y0 + h + grow))
	return pts


func _win() -> Rect2:
	var c := Vector2(GoodsCard.CARD)
	return Rect2(c * GoodsCard.WIN.position, c * GoodsCard.WIN.size)


func _plate_points(grow := 0.0) -> PackedVector2Array:
	var c := Vector2(GoodsCard.CARD)
	var r := Rect2(c * GoodsCard.PLATE.position, c * GoodsCard.PLATE.size).grow(grow)
	var n := r.size.y * 0.5
	return PackedVector2Array([Vector2(r.position.x, r.get_center().y), Vector2(r.position.x + n, r.position.y),
			Vector2(r.end.x - n, r.position.y), Vector2(r.end.x, r.get_center().y), Vector2(r.end.x - n, r.end.y),
			Vector2(r.position.x + n, r.end.y), Vector2(r.position.x, r.get_center().y)])


func _round_rect(r: Rect2, rad: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
			Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	for k in 4:
		for i in 7:
			var a := -PI * 0.5 + PI * 0.5 * k + PI * 0.5 * i / 6.0
			pts.append(cs[k] + Vector2(cos(a), sin(a)) * rad)
	return pts


func _diamond(p: Painter, c: Vector2, r: float, col: Color) -> void:
	p.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.7, 0), c + Vector2(0, r), c + Vector2(-r * 0.7, 0)]), col)


func _star4(p: Painter, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := -PI * 0.5 + PI * i / 4.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.28))
	p.draw_colored_polygon(pts, col)


func _star8(p: Painter, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := -PI * 0.5 + PI * i / 8.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 4 == 0 else (r * 0.55 if i % 2 == 0 else r * 0.22)))
	p.draw_colored_polygon(pts, col)


# ---------------------------------------------------------------- the frame

func _lines(p: Painter) -> void:
	var c := Vector2(GoodsCard.CARD)
	var mid := c.x * 0.5
	var gap := 14.0 # the head mark sits in a gap in the top borders
	# outer border, heavy, rounded; inner border fine
	var outer := _round_rect(Rect2(4, 4, c.x - 8, c.y - 8), 9.0)
	var o2 := PackedVector2Array()
	for q in outer:
		o2.append(q)
	o2.append(outer[0])
	_open_top(p, o2, mid, gap, 3.2)
	var inner := PackedVector2Array([Vector2(11, 11), Vector2(c.x - 11, 11), Vector2(c.x - 11, c.y - 11), Vector2(11, c.y - 11), Vector2(11, 11)])
	_open_top(p, inner, mid, gap + 2.0, 1.6)
	# worked corners: a quarter arc, a lozenge on the corner, a dot either side
	for k in 4:
		var cx := 11.0 if k % 3 == 0 else c.x - 11.0
		var cy := 11.0 if k < 2 else c.y - 11.0
		var sx := 1.0 if cx < mid else -1.0
		var sy := 1.0 if cy < c.y * 0.5 else -1.0
		var corner := Vector2(cx, cy)
		var a0 := atan2(0.0, sx)
		var a1 := atan2(sy, 0.0)
		if a1 - a0 > PI:
			a1 -= TAU
		elif a0 - a1 > PI:
			a1 += TAU
		p.draw_arc(corner, 13.0, a0, a1, 10, W, 1.6, true)
		_diamond(p, corner, 5.0, W)
		p.draw_circle(corner + Vector2(sx * 19.0, 0), 1.4, W, true, -1.0, true)
		p.draw_circle(corner + Vector2(0, sy * 19.0), 1.4, W, true, -1.0, true)
	# the head mark: an eye in a ring, set into the gap in the borders
	var hc := Vector2(mid, 8.5)
	p.draw_arc(hc, 7.5, 0, TAU, 32, W, 1.6, true)
	var eye := PackedVector2Array()
	for i in 13:
		var t := float(i) / 12.0
		eye.append(Vector2(hc.x - 5.5 + 11.0 * t, hc.y - sin(t * PI) * 3.0))
	for i in 13:
		var t := 1.0 - float(i) / 12.0
		eye.append(Vector2(hc.x - 5.5 + 11.0 * t, hc.y + sin(t * PI) * 3.0))
	p.draw_polyline(eye, W, 1.2, true)
	p.draw_circle(hc, 1.7, W, true, -1.0, true)
	# the window: an arch, a heavy line and a fine one outside it, a keystone lozenge
	var w := _win()
	var arch := _arch_points(w.position.x, w.position.y, w.size.x, w.size.y)
	p.draw_polyline(arch, W, 2.6, true)
	p.draw_line(arch[0], arch[arch.size() - 1], W, 2.6, true)
	p.draw_polyline(_arch_points(w.position.x, w.position.y, w.size.x, w.size.y, 4.0), W, 1.1, true)
	_diamond(p, Vector2(mid, w.position.y - 4.5), 4.0, W)
	# spandrels: a small star either side of the arch's crown
	_star4(p, Vector2(28, 34), 5.0, W)
	_star4(p, Vector2(c.x - 28, 34), 5.0, W)
	# the name plate: a long hexagon, heavy and fine
	p.draw_polyline(_plate_points(), W, 2.2, true)
	p.draw_polyline(_plate_points(-4.0), W, 1.0, true)
	# the price line: a short flourish either side, the middle open for the number
	var py := c.y * (GoodsCard.PRICE.position.y + GoodsCard.PRICE.size.y * 0.5)
	for sx in [-1.0, 1.0]:
		var a: Vector2 = Vector2(mid + sx * 40.0, py)
		var b: Vector2 = Vector2(mid + sx * 80.0, py)
		p.draw_line(a, b, W, 1.4, true)
		p.draw_circle(b + Vector2(sx * 4.0, 0), 1.8, W, true, -1.0, true)
		_diamond(p, a - Vector2(sx * 2.0, 0), 2.6, W)


## A closed border drawn with a gap at the top middle (where the head mark sits).
func _open_top(p: Painter, pts: PackedVector2Array, mid: float, gap: float, width: float) -> void:
	var run := PackedVector2Array()
	var top := pts[0].y
	for q in pts:
		top = minf(top, q.y)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		if absf(a.y - top) < 0.01 and absf(b.y - top) < 0.01 and minf(a.x, b.x) < mid and maxf(a.x, b.x) > mid:
			# split this top edge round the gap
			var l := Vector2(mid - gap, top) if a.x < b.x else Vector2(mid + gap, top)
			var r := Vector2(mid + gap, top) if a.x < b.x else Vector2(mid - gap, top)
			run.append(a)
			run.append(l)
			p.draw_polyline(run, W, width, true)
			run = PackedVector2Array([r])
			continue
		run.append(a)
	run.append(pts[pts.size() - 1])
	p.draw_polyline(run, W, width, true)


# ---------------------------------------------------------------- the card itself

func _ground(p: Painter) -> void:
	var c := Vector2(GoodsCard.CARD)
	var body := _round_rect(Rect2(3, 3, c.x - 6, c.y - 6), 10.0)
	var cols := PackedColorArray()
	for q in body:
		var t := q.y / c.y
		cols.append(Color(0.05, 0.06, 0.13, 0.95).lerp(Color(0.02, 0.022, 0.055, 0.96), t))
	p.draw_polygon(body, cols)
	# the window: deeper night, a soft light low in it where the model stands
	var w := _win()
	p.draw_colored_polygon(_arch_points(w.position.x, w.position.y, w.size.x, w.size.y), Color(0.012, 0.016, 0.04, 0.97))
	for i in 6:
		var r := 70.0 - i * 10.0
		p.draw_circle(Vector2(w.get_center().x, w.end.y - 52), r, Color(0.25, 0.3, 0.55, 0.05), true, -1.0, true)
	# fine star dust over the ground and the window
	for i in 70:
		var q := Vector2(rng.randf_range(14, c.x - 14), rng.randf_range(14, c.y - 14))
		p.draw_circle(q, rng.randf_range(0.5, 1.1), Color(0.8, 0.85, 1.0, rng.randf_range(0.15, 0.45)), true, -1.0, true)
	p.draw_colored_polygon(_plate_points(), Color(0.008, 0.01, 0.025, 0.9))


# ---------------------------------------------------------------- the scenes (184 x 228, the arch's crown is y 0-92)

func _scene(p: Painter, slot: int) -> void:
	match slot:
		0: _water(p)
		1: _spice(p, 1)
		2: _ore(p)
		3: _silk(p)
		4: _parts(p)
		5: _glass(p)
		6: _relics(p)
		7: _spice(p, 2)
		8: _spice(p, 3)
		GoodsCard.JOKER: _joker(p)
		_: _crate(p)


func _sky_stars(p: Painter, n: int) -> void:
	for i in n:
		var q := Vector2(rng.randf_range(12, 172), rng.randf_range(20, 150))
		if q.distance_to(Vector2(92, 92)) > 84.0 and q.y < 92:
			continue
		p.draw_circle(q, rng.randf_range(0.9, 1.6), E, true, -1.0, true)


func _waves(p: Painter, y: float, amp: float, col: Color, width: float, phase := 0.0) -> void:
	var r := 11.0
	var x := -r + phase
	while x < 184 + r:
		p.draw_arc(Vector2(x + r, y), r, PI, TAU, 10, col, width, true)
		x += r * 2.0
	if amp > 0.0:
		pass


func _water(p: Painter) -> void:
	_sky_stars(p, 18)
	# a crescent moon
	var mc := Vector2(92, 46)
	# (the lit sliver between the moon's edge and a circle of shadow shifted toward the upper right)
	var big_r := 24.0
	var small_r := 21.0
	var d := 10.0
	var al := -0.6 # toward the shadow
	var phi := acos((big_r * big_r + d * d - small_r * small_r) / (2.0 * big_r * d))
	var psi := acos((small_r * small_r + d * d - big_r * big_r) / (2.0 * small_r * d))
	var sc := mc + Vector2(cos(al), sin(al)) * d
	var pts := PackedVector2Array()
	for i in 33:
		var a := al + phi + (TAU - 2.0 * phi) * i / 32.0
		pts.append(mc + Vector2(cos(a), sin(a)) * big_r)
	for i in range(1, 32):
		var a := al + TAU - psi - (TAU - 2.0 * psi) * i / 32.0
		pts.append(sc + Vector2(cos(a), sin(a)) * small_r)
	p.draw_colored_polygon(pts, E)
	# its light on the water: a column of short strokes
	for i in 5:
		var y := 150.0 + i * 9.0
		var hw := 6.0 + i * 3.0
		p.draw_line(Vector2(92 - hw, y), Vector2(92 + hw, y), Color(0.6, 0.82, 1.0), 2.0, true)
	# rows of waves
	_waves(p, 186, 0, E, 2.6)
	_waves(p, 200, 0, Color(0.55, 0.8, 1.0), 2.2, 11)
	_waves(p, 214, 0, E, 2.6)
	_waves(p, 227, 0, Color(0.55, 0.8, 1.0), 2.2, 11)


func _dunes(p: Painter, col: Color) -> void:
	for k in 3:
		var pts := PackedVector2Array()
		var y0 := 188.0 + k * 13.0
		for i in 25:
			var x := -4.0 + 192.0 * i / 24.0
			pts.append(Vector2(x, y0 - sin(x * 0.045 + k * 1.7) * 7.0 - sin(x * 0.11 + k) * 2.5))
		p.draw_polyline(pts, col, 2.6 if k != 1 else 2.0, true)


func _spice(p: Painter, grade: int) -> void:
	var col: Color = [ORANGE, MAGENTA, AZ[0]][grade - 1]
	_sky_stars(p, 6 + grade * 4)
	# the sun: a disc with rays, more and longer by grade
	var sc := Vector2(92, 52)
	var rays := 6 + grade * 4
	for i in rays:
		var a := TAU * i / rays + 0.1
		var long := 30.0 + grade * 4.0 if i % 2 == 0 else 23.0
		p.draw_line(sc + Vector2(cos(a), sin(a)) * 17.0, sc + Vector2(cos(a), sin(a)) * long, E, 2.0, true)
	p.draw_circle(sc, 12.0, E, true, -1.0, true)
	p.draw_circle(sc, 7.0, _grain(col, grade, 0.5), true, -1.0, true)
	if grade >= 2: # an orbit round the sun
		p.draw_arc(sc, 42.0, 0, TAU, 48, E, 1.6, true)
	if grade >= 3:
		p.draw_arc(sc, 50.0, 0, TAU, 56, E, 1.1, true)
	# the grade's stars above
	for k in grade:
		_star4(p, Vector2(92 + (k - (grade - 1) * 0.5) * 16.0, 12.0), 5.5, E)
	# grains rising from the dunes up both sides toward the sun, finer and more by grade
	var n: int = [10, 15, 22][grade - 1]
	var rad: float = [3.2, 2.4, 1.9][grade - 1]
	for side in [-1.0, 1.0]:
		for i in n:
			var t: float = float(i) / (n - 1)
			var x: float = 92.0 + side * (70.0 - 30.0 * t * t + sin(t * 9.0) * 6.0)
			var y: float = 182.0 - t * 110.0
			var r: float = rad * (1.0 - t * 0.35)
			p.draw_circle(Vector2(x, y), r, _grain(col, grade, t), true, -1.0, true)
			if grade >= 2 and i % 2 == 0:
				p.draw_circle(Vector2(x - side * 7.0, y + 4.0), r * 0.6, _grain(col, grade, 1.0 - t), true, -1.0, true)
	_dunes(p, E)
	# a scatter of grains on the dunes
	for i in 8 + grade * 6:
		var q := Vector2(rng.randf_range(6, 178), rng.randf_range(196, 226))
		p.draw_circle(q, rad * 0.7, _grain(col, grade, rng.randf()), true, -1.0, true)


func _grain(col: Color, grade: int, t: float) -> Color:
	if grade < 3:
		return col
	var k := fposmod(t * 2.0, 2.0)
	return AZ[0].lerp(AZ[1], k) if k < 1.0 else AZ[1].lerp(AZ[2], k - 1.0)


func _ore(p: Painter) -> void:
	_sky_stars(p, 10)
	# (v2, 2026-12-23: the emblem up top in colour, where the model leaves it seen; the old buried sun sat behind it)
	# a copper sun rising behind the peak, a cut crystal at the summit, glowing veins down both flanks
	var copper := Color(1.0, 0.56, 0.26)
	var gold := Color(1.0, 0.8, 0.38)
	var peak := Vector2(92, 66)
	var base_l := Vector2(-6, 228)
	var base_r := Vector2(190, 228)
	var sun := Vector2(92, 52)
	for i in 14:
		var a := PI + PI * i / 13.0
		p.draw_line(sun + Vector2(cos(a), sin(a)) * 30.0, sun + Vector2(cos(a), sin(a)) * (48.0 if i % 2 == 0 else 39.0), E, 1.8, true)
	p.draw_arc(sun, 26.0, PI, TAU, 32, copper, 3.0, true)
	p.draw_arc(sun, 20.0, PI, TAU, 32, copper, 1.6, true)
	# the mountain's face (dark, so the sun sits behind it), its outline and strata
	var face := PackedVector2Array([base_l, peak, base_r])
	p.draw_colored_polygon(face, Color(0.03, 0.03, 0.06))
	for k in 5:
		var y := 104.0 + k * 24.0
		var t := (y - peak.y) / (base_l.y - peak.y)
		var xl := peak.x + (base_l.x - peak.x) * t
		var xr := peak.x + (base_r.x - peak.x) * t
		var dash := 9.0
		var x := xl + 4.0
		while x < xr - 4.0:
			p.draw_line(Vector2(x, y), Vector2(minf(x + dash, xr - 4.0), y), E if k % 2 == 0 else copper, 1.6, true)
			x += dash * 1.8
	# veins: branching seams of gold from the summit out to the flanks
	for sx in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		for i in 9:
			var t := float(i) / 8.0
			pts.append(Vector2(92 + sx * (8.0 + t * 70.0) + sin(t * 9.0) * 4.0, 86.0 + t * 120.0))
		p.draw_polyline(pts, gold, 2.4, true)
		for j in [3, 6]:
			var q: Vector2 = pts[j]
			p.draw_line(q, q + Vector2(sx * 16.0, -10.0), gold, 1.6, true)
			p.draw_circle(q + Vector2(sx * 16.0, -10.0), 2.4, gold, true, -1.0, true)
	p.draw_polyline(face, E, 3.0, true)
	# the crystal at the summit
	var cr := PackedVector2Array([Vector2(92, 30), Vector2(103, 48), Vector2(92, 72), Vector2(81, 48), Vector2(92, 30)])
	p.draw_colored_polygon(cr, copper)
	p.draw_polyline(cr, E, 2.2, true)
	p.draw_line(Vector2(81, 48), Vector2(103, 48), E, 1.6, true)
	p.draw_line(Vector2(92, 30), Vector2(92, 72), Color(1.0, 0.85, 0.6), 1.2, true)


func _silk(p: Painter) -> void:
	var star := Vector2(92, 30)
	for k in 9:
		var x0 := 4.0 + k * 22.0
		var pts := PackedVector2Array()
		for i in 21:
			var t := float(i) / 20.0
			var x := lerpf(x0, star.x, pow(t, 0.8)) + sin(t * 7.0 + k) * 8.0 * (1.0 - t)
			pts.append(Vector2(x, lerpf(228.0, star.y + 8.0, t)))
		var col := Color(0.92, 0.48, 0.78) if k % 2 == 1 else E
		p.draw_polyline(pts, col, 2.0 if k % 2 == 0 else 1.6, true)
	# a weave across the threads near the foot
	for j in 3:
		var y := 196.0 + j * 11.0
		var pts := PackedVector2Array()
		for i in 25:
			var x := 192.0 * i / 24.0 - 4.0
			pts.append(Vector2(x, y + sin(x * 0.29 + j * 1.6) * 3.0))
		p.draw_polyline(pts, E, 1.6, true)
	_star8(p, star, 15.0, E)


func _parts(p: Painter) -> void:
	_sky_stars(p, 12)
	# (v2, 2026-12-23: the cogs moved up into the crown, larger and lit; the orbits used to sit behind the model)
	var green := Color(0.55, 0.9, 0.62)
	var g := Vector2(92, 50)
	# one wide orbit round the crown, with a lit moon on it
	var orbit := PackedVector2Array()
	for i in 65:
		var a := TAU * i / 64.0
		orbit.append(g + Vector2(cos(a) * 80.0, sin(a) * 20.0).rotated(-0.12))
	p.draw_polyline(orbit, E, 1.6, true)
	p.draw_circle(g + Vector2(cos(2.7) * 80.0, sin(2.7) * 20.0).rotated(-0.12), 4.5, green, true, -1.0, true)
	p.draw_circle(g + Vector2(cos(0.3) * 80.0, sin(0.3) * 20.0).rotated(-0.12), 3.0, E, true, -1.0, true)
	# the big cog, its glowing hub, and two small cogs meshing either side
	_cog(p, g, 26.0, 20.0, 14, E, 2.6)
	p.draw_arc(g, 13.0, 0, TAU, 32, E, 1.6, true)
	p.draw_circle(g, 8.0, green, true, -1.0, true)
	p.draw_circle(g, 3.0, Color(0.02, 0.03, 0.06), true, -1.0, true)
	for sx in [-1.0, 1.0]:
		var c2 := g + Vector2(sx * 39.0, -16.0)
		_cog(p, c2, 14.0, 10.5, 9, E, 2.0)
		p.draw_circle(c2, 4.0, green, true, -1.0, true)
	# sparks of green rising from the plates
	var r2 := RandomNumberGenerator.new() # its own, so the scenes after this keep their stars
	r2.seed = 4417
	for i in 10:
		var q := Vector2(r2.randf_range(10, 174), r2.randf_range(150, 206))
		if absf(q.x - 92.0) > 38.0:
			_star4(p, q, r2.randf_range(3.0, 5.0), green)
	# a ground line of plates
	p.draw_line(Vector2(0, 214), Vector2(184, 214), E, 2.4, true)
	for i in 9:
		p.draw_line(Vector2(10 + i * 21.0, 214), Vector2(10 + i * 21.0, 228), E, 1.4, true)


func _cog(p: Painter, c: Vector2, r_out: float, r_in: float, teeth: int, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in teeth * 4 + 1:
		var a := TAU * i / (teeth * 4.0)
		pts.append(c + Vector2(cos(a), sin(a)) * (r_out if (i / 2) % 2 == 0 else r_in))
	p.draw_colored_polygon(pts, Color(0.03, 0.035, 0.07))
	p.draw_polyline(pts, col, width, true)


func _glass(p: Painter) -> void:
	_sky_stars(p, 8)
	# one beam falls into a prism and leaves split into rays that fan to the foot
	var top := Vector2(92, 22)
	var prism := PackedVector2Array([Vector2(92, 40), Vector2(72, 74), Vector2(112, 74), Vector2(92, 40)])
	var hues := [Color(1.0, 0.35, 0.3), Color(1.0, 0.65, 0.25), Color(1.0, 0.92, 0.4), Color(0.45, 0.95, 0.5),
			Color(0.35, 0.85, 1.0), Color(0.55, 0.5, 1.0)]
	for i in hues.size():
		var t: float = (i - 2.5) / 2.5
		var from := Vector2(92 + t * 14.0, 74)
		var to := Vector2(92 + t * 120.0, 230)
		p.draw_line(from, to, hues[i], 3.0, true)
	p.draw_line(Vector2(92, 0), top, E, 3.0, true)
	p.draw_colored_polygon(prism, Color(0.02, 0.03, 0.07))
	p.draw_polyline(prism, E, 2.6, true)
	p.draw_line(top, Vector2(92, 40), E, 3.0, true)
	_star4(p, Vector2(30, 60), 6.0, E)
	_star4(p, Vector2(154, 60), 6.0, E)


func _relics(p: Painter) -> void:
	# an eye that sees all, its rays behind it, a stepped altar at the foot
	var ec := Vector2(92, 38)
	for i in 20:
		var a := TAU * i / 20.0
		var long := 46.0 if i % 2 == 0 else 37.0
		p.draw_line(ec + Vector2(cos(a), sin(a)) * 30.0, ec + Vector2(cos(a), sin(a)) * long, E, 1.6, true)
	var eye := PackedVector2Array()
	for i in 25:
		var t := float(i) / 24.0
		eye.append(Vector2(ec.x - 30.0 + 60.0 * t, ec.y - sin(t * PI) * 15.0))
	for i in 25:
		var t := 1.0 - float(i) / 24.0
		eye.append(Vector2(ec.x - 30.0 + 60.0 * t, ec.y + sin(t * PI) * 15.0))
	p.draw_colored_polygon(eye, Color(0.02, 0.025, 0.06))
	p.draw_polyline(eye, E, 2.8, true)
	p.draw_circle(ec, 10.0, Color(0.98, 0.82, 0.35), true, -1.0, true)
	p.draw_circle(ec, 4.5, Color(0.02, 0.025, 0.06), true, -1.0, true)
	for k in 3:
		var w := 160.0 - k * 34.0
		var y := 226.0 - k * 12.0
		p.draw_polyline(PackedVector2Array([Vector2(92 - w * 0.5, y + 12), Vector2(92 - w * 0.5, y), Vector2(92 + w * 0.5, y), Vector2(92 + w * 0.5, y + 12)]), E, 2.2, true)
	# two raised open hands either side, palms out
	for sx in [-1.0, 1.0]:
		var palm: Vector2 = Vector2(92 + sx * 68.0, 160)
		var oval := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			oval.append(palm + Vector2(cos(a) * 9.0, sin(a) * 11.0))
		p.draw_colored_polygon(oval, E)
		for f in 4:
			var x: float = palm.x - 6.5 + f * 4.3
			var tip := Vector2(x + (f - 1.5) * 1.6, palm.y - 9.0 - (14.0 - absf(f - 1.5) * 3.0))
			p.draw_line(Vector2(x, palm.y - 6.0), tip, E, 3.2, true)
		p.draw_line(palm + Vector2(-sx * 6.0, 2.0), palm + Vector2(-sx * 15.0, -7.0), E, 3.2, true)
		p.draw_line(palm + Vector2(0, 9.0), palm + Vector2(sx * 3.0, 34.0), E, 4.0, true)


const CRIMSON := Color(1.0, 0.24, 0.3)


## The joker (contraband): a hooded smuggler behind a mask, eyes lit, the cloak falling either side, stolen sparks.
func _joker(p: Painter) -> void:
	_sky_stars(p, 14)
	var c := Vector2(92, 58)
	# the hood: a pointed arch, dark inside
	var hood := PackedVector2Array()
	for i in 25:
		var t := float(i) / 24.0
		var a := lerpf(PI, TAU, t)
		var r := 34.0 + 10.0 * (1.0 - absf(t - 0.5) * 2.0) # pointed at the top
		hood.append(c + Vector2(cos(a) * 30.0, sin(a) * r))
	hood.append(c + Vector2(30, 26))
	hood.append(c + Vector2(-30, 26))
	hood.append(hood[0])
	p.draw_colored_polygon(hood, Color(0.02, 0.02, 0.05))
	p.draw_polyline(hood, E, 2.6, true)
	# the mask: two joined lenses, the eyes lit
	for sx in [-1.0, 1.0]:
		var e := c + Vector2(sx * 11.0, 4.0)
		var lens := PackedVector2Array()
		for i in 21:
			var a := TAU * i / 20.0
			lens.append(e + Vector2(cos(a) * 10.0, sin(a) * 6.5))
		p.draw_polyline(lens, E, 2.0, true)
		p.draw_circle(e, 3.2, CRIMSON, true, -1.0, true)
	# the cloak: long folds down both sides, open in the middle where the model stands
	for sx in [-1.0, 1.0]:
		for k in 3:
			var pts := PackedVector2Array()
			for i in 13:
				var t := float(i) / 12.0
				pts.append(Vector2(92 + sx * (30.0 + k * 9.0 + t * (26.0 + k * 10.0)) + sin(t * 6.0 + k) * 2.5, 82.0 + t * 146.0))
			p.draw_polyline(pts, E if k != 1 else CRIMSON, 2.2 if k == 0 else 1.6, true)
	# a crescent smile of a moon over the hood, and stolen sparks
	p.draw_arc(Vector2(92, 6), 14.0, PI * 0.2, PI * 0.8, 14, E, 2.2, true)
	var r2 := RandomNumberGenerator.new()
	r2.seed = 913
	for i in 9:
		var q := Vector2(r2.randf_range(8, 176), r2.randf_range(96, 220))
		if absf(q.x - 92.0) > 40.0:
			_star4(p, q, r2.randf_range(3.0, 5.5), CRIMSON)


## A suit's emblem (48 x 48, in colour; drawn under the rank): Spice a sun, Elements a drop, Crafts a cog, Relics an
## eye, the joker a mask.
func _emblem(p: Painter, k: int) -> void:
	var c := Vector2(24, 24)
	var ink := E
	match k:
		GoodsCard.SUIT_SPICE:
			for i in 12:
				var a := TAU * i / 12.0
				p.draw_line(c + Vector2(cos(a), sin(a)) * 11.0, c + Vector2(cos(a), sin(a)) * (21.0 if i % 2 == 0 else 16.0), ORANGE if i % 2 == 0 else ink, 2.6, true)
			p.draw_circle(c, 9.0, ORANGE, true, -1.0, true)
			p.draw_circle(c, 9.0, ink, false, 2.0, true)
		GoodsCard.SUIT_ELEMENTS:
			# a drop: a point at the top, the round of a circle below
			var outline := PackedVector2Array([Vector2(24, 3)])
			for i in 25:
				var a := -PI * 0.2 + (PI * 1.4) * i / 24.0
				outline.append(Vector2(24, 29) + Vector2(cos(a), sin(a)) * 12.0)
			outline.append(Vector2(24, 3))
			p.draw_colored_polygon(outline, Color(0.3, 0.62, 1.0))
			p.draw_polyline(outline, ink, 2.2, true)
			p.draw_arc(Vector2(24, 29), 6.5, PI * 0.15, PI * 0.85, 10, Color(0.75, 0.92, 1.0), 2.0, true)
		GoodsCard.SUIT_CRAFTS:
			_cog(p, c, 20.0, 15.0, 9, ink, 2.4)
			p.draw_circle(c, 8.0, Color(0.55, 0.9, 0.62), true, -1.0, true)
			p.draw_circle(c, 3.0, Color(0.02, 0.03, 0.06), true, -1.0, true)
		GoodsCard.SUIT_RELICS:
			var eye := PackedVector2Array()
			for i in 25:
				var t := float(i) / 24.0
				eye.append(Vector2(3.0 + 42.0 * t, 24.0 - sin(t * PI) * 13.0))
			for i in 25:
				var t := 1.0 - float(i) / 24.0
				eye.append(Vector2(3.0 + 42.0 * t, 24.0 + sin(t * PI) * 13.0))
			p.draw_colored_polygon(eye, Color(0.02, 0.025, 0.06))
			p.draw_polyline(eye, ink, 2.4, true)
			p.draw_circle(c, 8.0, Color(0.98, 0.82, 0.35), true, -1.0, true)
			p.draw_circle(c, 3.4, Color(0.02, 0.025, 0.06), true, -1.0, true)
		GoodsCard.SUIT_JOKER:
			for sx in [-1.0, 1.0]:
				var e := c + Vector2(sx * 10.0, 0)
				var lens := PackedVector2Array()
				for i in 21:
					var a := TAU * i / 20.0
					lens.append(e + Vector2(cos(a) * 11.0, sin(a) * 8.0))
				p.draw_colored_polygon(lens, CRIMSON)
				p.draw_polyline(lens, ink, 2.0, true)
				p.draw_circle(e, 3.2, Color(0.02, 0.02, 0.05), true, -1.0, true)
			p.draw_line(Vector2(1, 20), Vector2(4, 22), ink, 2.0, true)
			p.draw_line(Vector2(47, 20), Vector2(44, 22), ink, 2.0, true)


func _crate(p: Painter) -> void:
	_sky_stars(p, 16)
	var pts := [Vector2(30, 60), Vector2(62, 36), Vector2(98, 52), Vector2(140, 30), Vector2(156, 78)]
	for i in pts.size() - 1:
		p.draw_line(pts[i], pts[i + 1], E, 1.4, true)
	for q in pts:
		_star4(p, q, 5.0, E)
	p.draw_line(Vector2(0, 214), Vector2(184, 214), E, 2.4, true)
