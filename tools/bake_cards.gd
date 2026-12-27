extends SceneTree
## Bakes the goods cards (GoodsCard, scripts/ui/goods_card.gd) into ONE picture, assets/ui/cards/cards.png: the
## engraved frame (white, tinted in the game by the world's metal), the dark card, the frame's glow, and one engraved
## scene per good. Our own art: drawn with Godot's 2D lines at 2x in a viewport, then filtered down, so it needs a
## window (a renderer). Lines are kept bold and few: a card is ~108 px wide on a 390-wide phone, half a texel a pixel.
##   "$G" --audio-driver Dummy --position 400,1500 --path . -s res://tools/bake_cards.gd   then   "$G" --headless --path . --import

const S := 2.0 # drawn at 2x, filtered down
const OUT := "res://assets/ui/cards/cards.png"
const E := Color(1.0, 0.94, 0.8) # engraving, in the scenes (the frame's lines are pure white)
const W := Color(1, 1, 1)
const ORANGE := Color(0.98, 0.52, 0.14)
const MAGENTA := Color(0.95, 0.32, 0.75)
const AZ := [Color(0.3, 0.62, 1.0), Color(0.3, 0.95, 0.9), Color(0.68, 0.45, 1.0)]

var vp: SubViewport
var painter: Painter
var rng := RandomNumberGenerator.new()
var cinzel: FontVariation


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
	if "--arcana" in OS.get_cmdline_user_args():
		await _arcana_run()
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/cards"))
	var atlas := Image.create(GoodsCard.ATLAS.x, GoodsCard.ATLAS.y, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	var c := GoodsCard.CARD
	var lines: Image
	# the frames by rank: plain (2-9), the ten's, the courts', the Ace's
	for f in [[0, GoodsCard.LINES], [1, GoodsCard.FRAME_TEN], [2, GoodsCard.FRAME_COURT], [3, GoodsCard.FRAME_ACE]]:
		var im: Image = await _render(c.x, c.y, _frame.bind(f[0]))
		# the niches are part of the architecture: the frame's lines stop at their outlines, then the niches go in
		for n: Rect2 in [GoodsCard.NICHE_L, GoodsCard.NICHE_R]:
			_erase(im, _niche_points(n, 2.0))
		var ni: Image = await _render(c.x, c.y, _niches.bind(f[0]))
		im.blend_rect(ni, Rect2i(Vector2i.ZERO, c), Vector2i.ZERO)
		_whiten(im)
		atlas.blit_rect(im, Rect2i(Vector2i.ZERO, c), (f[1] as Rect2i).position)
		if f[0] == 0:
			lines = im
	var ground: Image = await _render(c.x, c.y, _ground)
	atlas.blit_rect(ground, Rect2i(Vector2i.ZERO, c), GoodsCard.GROUND.position)
	var glow := _glow(lines)
	atlas.blit_rect(glow, Rect2i(Vector2i.ZERO, GoodsCard.GLOW.size), GoodsCard.GLOW.position)
	for slot in GoodsCard.SCENES.size():
		var sc: Image = await _render(GoodsCard.SCENE.x, GoodsCard.SCENE.y, _scene.bind(String(GoodsCard.SCENES[slot])))
		_bolden(sc)
		_arch_mask(sc)
		var r := GoodsCard.scene_rect(slot)
		atlas.blit_rect(sc, Rect2i(Vector2i.ZERO, r.size), r.position)
		print("SCENE ", GoodsCard.SCENES[slot])
	# the faction emblems, in the niche's roundel and small under the rank (and for the chart): the logos' figures
	# (assets/ui/logos/logos.png, tools/bake_logos.gd; the old engraved _seal and bold _emblem are retired, unused);
	# the joker keeps its mask
	var logos := Image.load_from_file(ProjectSettings.globalize_path(GoodsCard.LOGO_PATH))
	logos.convert(Image.FORMAT_RGBA8)
	for k in GoodsCard.SUIT_COUNT:
		for r: Rect2i in [GoodsCard.emblem_rect(k), GoodsCard.emblem_small_rect(k)]:
			var em: Image
			if k < 4:
				em = logos.get_region(GoodsCard.figure_rect(k))
				em.resize(r.size.x, r.size.y, Image.INTERPOLATE_LANCZOS)
			elif r.size == GoodsCard.EMB:
				em = await _render(r.size.x, r.size.y, _seal.bind(k))
				_bolden(em)
			else:
				em = await _render(r.size.x, r.size.y, _emblem_small.bind(k))
			atlas.blit_rect(em, Rect2i(Vector2i.ZERO, r.size), r.position)
	# the numerals, engraved (Cinzel, OFL, in art/fonts: used only here)
	cinzel = FontVariation.new()
	var ff := FontFile.new()
	ff.load_dynamic_font(ProjectSettings.globalize_path("res://art/fonts/Cinzel.ttf"))
	cinzel.base_font = ff
	cinzel.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
	for slot in 14:
		var nm: Image = await _render(GoodsCard.NUM.x, GoodsCard.NUM.y, _numeral.bind(slot))
		var r := GoodsCard.numeral_rect(slot)
		atlas.blit_rect(nm, Rect2i(Vector2i.ZERO, r.size), r.position)
	for k in 4:
		var cr: Image = await _render(GoodsCard.CROWN.x, GoodsCard.CROWN.y, _crown.bind(k))
		_bolden(cr)
		_whiten(cr)
		var r := GoodsCard.crown_rect(k)
		atlas.blit_rect(cr, Rect2i(Vector2i.ZERO, r.size), r.position)
	# the ship parts' symbols (PartPlate): a back layer, cut where the front one passes over it, then the front
	for part: String in GoodsCard.SYMBOLS:
		var sz := GoodsCard.SYMBOL
		var sy: Image = await _render(sz.x, sz.y, _symbol.bind(part, 0))
		for hole: PackedVector2Array in _symbol_holes(part):
			_erase(sy, hole)
		var front: Image = await _render(sz.x, sz.y, _symbol.bind(part, 1))
		sy.blend_rect(front, Rect2i(Vector2i.ZERO, sz), Vector2i.ZERO)
		_bolden(sy)
		_whiten(sy)
		var r := GoodsCard.symbol_rect(part)
		atlas.blit_rect(sy, Rect2i(Vector2i.ZERO, sz), r.position)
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

## The frame by rank: 0 plain (2-9), 1 the ten's, 2 the courts' (J Q K: their crown is drawn over the head, so no
## eye and a wider gap), 3 the Ace's.
func _frame(p: Painter, level: int) -> void:
	_lines(p, level >= 2)
	var c := Vector2(GoodsCard.CARD)
	var mid := c.x * 0.5
	var w := _win()
	if level >= 1:
		# a second fine border inside the first, beaded down the sides
		var inner := PackedVector2Array([Vector2(16, 16), Vector2(c.x - 16, 16), Vector2(c.x - 16, c.y - 16),
				Vector2(16, c.y - 16), Vector2(16, 16)])
		_open_top(p, inner, mid, 30.0 if level >= 2 else 18.0, 1.0)
		for sx in [16.0, c.x - 16.0]:
			var y := 60.0
			while y < c.y - 30.0:
				if y < 250.0 or y > 300.0: # (clear of the plate's ends)
					p.draw_circle(Vector2(sx, y), 1.6, W, true, -1.0, true)
				y += 14.0
		# stars at the plate's ends
		var pc := Vector2(GoodsCard.CARD) * (GoodsCard.PLATE.position + GoodsCard.PLATE.size * Vector2(0, 0.5))
		_star4(p, Vector2(pc.x - 4.0, pc.y - 15.0), 4.0, W)
		_star4(p, Vector2(c.x - pc.x + 4.0, pc.y - 15.0), 4.0, W)
	if level >= 2:
		# a pointed canopy over the arch (the crown stands on its point), and pillars down the window's sides
		var r := w.size.x * 0.5
		var cc := Vector2(mid, w.position.y + r)
		for k in 2:
			var grow := 7.0 + k * 4.0
			var pts := PackedVector2Array()
			for i in 17: # left half: an arc from the side up to the point
				var a := PI + (PI * 0.5) * i / 16.0
				var q := cc + Vector2(cos(a), sin(a)) * (r + grow)
				q.x += (mid - q.x) * 0.18 * float(i) / 16.0 # pulled toward the middle: a pointed (ogee) top
				q.y -= 10.0 * pow(float(i) / 16.0, 3.0)
				pts.append(q)
			var right := PackedVector2Array()
			for i in range(pts.size() - 1, -1, -1):
				right.append(Vector2(2.0 * mid - pts[i].x, pts[i].y))
			pts.append_array(right)
			p.draw_polyline(pts, W, 1.6 if k == 0 else 1.0, true)
		for sx in [-1.0, 1.0]:
			var x: float = mid + sx * (r + 9.0)
			p.draw_line(Vector2(x, cc.y), Vector2(x, w.end.y), W, 1.4, true)
			p.draw_line(Vector2(x + sx * 4.0, cc.y + 6.0), Vector2(x + sx * 4.0, w.end.y), W, 1.0, true)
			_diamond(p, Vector2(x + sx * 2.0, cc.y - 3.0), 3.5, W) # capitals
			_diamond(p, Vector2(x + sx * 2.0, w.end.y + 3.0), 3.0, W)
	if level >= 3:
		# the Ace: rays round the arch, a heavier outer border, fans in the corners
		var r := w.size.x * 0.5
		var cc := Vector2(mid, w.position.y + r)
		for i in 23:
			var a := PI + PI * (i + 0.5) / 23.0
			var long := 8.0 if i % 2 == 0 else 5.0
			p.draw_line(cc + Vector2(cos(a), sin(a)) * (r + 15.0), cc + Vector2(cos(a), sin(a)) * (r + 15.0 + long), W, 1.2, true)
		var outer := _round_rect(Rect2(2, 2, c.x - 4, c.y - 4), 10.0)
		outer.append(outer[0])
		_open_top(p, outer, mid, 34.0, 1.6)
		for k in 4:
			var cx := 11.0 if k % 3 == 0 else c.x - 11.0
			var cy := 11.0 if k < 2 else c.y - 11.0
			var sx := 1.0 if cx < mid else -1.0
			var sy := 1.0 if cy < c.y * 0.5 else -1.0
			for j in 5:
				var a := atan2(sy, sx) + (j - 2) * 0.28
				p.draw_line(Vector2(cx, cy) + Vector2(cos(a), sin(a)) * 8.0, Vector2(cx, cy) + Vector2(cos(a), sin(a)) * 22.0, W, 1.0, true)
		# a band of small stars under the plate
		for i in 7:
			_star4(p, Vector2(mid + (i - 3) * 22.0, c.y - 22.0), 2.6 if i % 2 else 3.6, W)


func _lines(p: Painter, court := false) -> void:
	var c := Vector2(GoodsCard.CARD)
	var mid := c.x * 0.5
	var gap := 34.0 if court else 14.0 # the head mark (or the courts' crown) sits in a gap in the top borders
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
	# the head mark: an eye in a ring, set into the gap in the borders (the courts wear a crown there instead)
	var hc := Vector2(mid, 8.5)
	if not court:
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


# ---------------------------------------------------------------- the corner niches (2026-12-23)
# The user: "The suit needs to be in the top right and fit the tarot aesthetic", "the card design needs to integrate
# the number and suit seemlessly not just placed on top". Two tall niches stand in the top corners, sharing the inner
# border as their top and outer side; the arch springs from their inner sides and the window's posts stand on their
# pointed feet. Left: the rank over a small emblem (so an overlapped hand still shows both); right: the faction's
# emblem in a roundel over a pendant. Lines that would cross them stop at their outlines (`_erase`).

## A niche's outline: its top and sides, then a pointed foot.
func _niche_points(n: Rect2, grow := 0.0) -> PackedVector2Array:
	var r := n.grow(grow)
	var cx := r.get_center().x
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y - 9.0),
			Vector2(cx, r.end.y + 2.0 + grow * 0.5), Vector2(r.position.x, r.end.y - 9.0), r.position])


## Clears every texel inside the shape (so the frame's lines stop at a niche).
func _erase(img: Image, shape: PackedVector2Array) -> void:
	var box := Rect2(shape[0], Vector2.ZERO)
	for q in shape:
		box = box.expand(q)
	for y in range(maxi(0, int(box.position.y)), mini(img.get_height(), int(box.end.y) + 1)):
		for x in range(maxi(0, int(box.position.x)), mini(img.get_width(), int(box.end.x) + 1)):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), shape):
				img.set_pixel(x, y, Color(0, 0, 0, 0))


func _niches(p: Painter, level: int) -> void:
	for n: Rect2 in [GoodsCard.NICHE_L, GoodsCard.NICHE_R]:
		var left := n.position.x < 100.0
		var cx := n.get_center().x
		p.draw_polyline(_niche_points(n), W, 2.6, true)
		p.draw_polyline(_niche_points(n.grow(-3.6)), W, 1.0, true)
		if level >= 1: # the ten and up: beads inside the fine line
			for i in 6:
				var y := n.position.y + 10.0 + i * 15.0
				p.draw_circle(Vector2(n.position.x + 6.0, y), 0.9, W, true, -1.0, true)
				p.draw_circle(Vector2(n.end.x - 6.0, y), 0.9, W, true, -1.0, true)
		# the foot: a lozenge hanging from the point, where the window's post stands
		_diamond(p, Vector2(cx, n.end.y + 7.0), 3.2, W)
		# the outer corner: the border's lozenge on it
		_diamond(p, Vector2(n.position.x if left else n.end.x, n.position.y), 5.0, W)
		# the rank alone on the left (centred where the roundel is on the right), the emblem in a roundel on the
		# right; the same pendant under both, so the pair balances. A covered card hangs its small emblem on the left
		# pendant (GoodsCard.EMB_SMALL_ON), over the star.
		var rc := GoodsCard.EMB_ON.get_center()
		var rr := GoodsCard.EMB_ON.size.x * 0.5 + 0.5
		if not left:
			p.draw_arc(rc, rr, 0, TAU, 48, W, 1.8, true)
			p.draw_arc(rc, rr - 2.6, 0, TAU, 48, W, 0.8, true)
		var y0 := rc.y + rr + 3.0
		p.draw_line(Vector2(cx, y0), Vector2(cx, n.end.y - 14.0), W, 1.2, true)
		_star4(p, Vector2(cx, y0 + 12.0), 5.0, W)
		p.draw_circle(Vector2(cx, n.end.y - 18.0), 1.6, W, true, -1.0, true)
	# the courts' and Ace's head pieces stand between the niches: a fine line from each niche's top corner to the crown
	if level >= 2:
		var c := Vector2(GoodsCard.CARD)
		for sx in [-1.0, 1.0]:
			var nx: float = GoodsCard.NICHE_L.end.x if sx < 0 else GoodsCard.NICHE_R.position.x
			var a := Vector2(nx, 17.0)
			var b := Vector2(c.x * 0.5 + sx * 30.0, 17.0)
			p.draw_line(a, b, W, 1.0, true)
			for i in 3:
				p.draw_circle(a.lerp(b, (i + 1) / 4.0), 1.1, W, true, -1.0, true)


## A numeral, engraved: a flared roman face (Cinzel), solid, with a fine outline standing off it. Slot 13: the joker's
## star.
func _numeral(p: Painter, slot: int) -> void:
	var box := Vector2(GoodsCard.NUM)
	if slot == 13:
		_star8(p, box * 0.5, 19.0, W)
		p.draw_arc(box * 0.5, 9.0, 0, TAU, 32, Color(0, 0, 0, 1), 1.4, true)
		p.draw_circle(box * 0.5, 3.0, Color(0, 0, 0, 1), true, -1.0, true)
		return
	var t: String = ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"][slot]
	var fs := 52
	var w := cinzel.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var asc := cinzel.get_ascent(fs)
	var cap := fs * 0.7 # Cinzel's capitals and figures
	var sx := minf(1.0, (box.x - 6.0) / w)
	var at := Vector2((box.x - w * sx) * 0.5, (box.y + cap) * 0.5 + {"Q": -3.0, "J": -6.0}.get(t, 0.0))
	p.draw_set_transform(at, 0.0, Vector2(sx, 1.0))
	p.draw_string_outline(cinzel, Vector2.ZERO, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, W)
	p.draw_string_outline(cinzel, Vector2.ZERO, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 1))
	p.draw_string(cinzel, Vector2.ZERO, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, W)
	p.draw_set_transform(Vector2.ZERO)
	var _unused := asc


func _emblem_small(p: Painter, k: int) -> void:
	p.draw_set_transform(Vector2.ZERO, 0.0, Vector2(0.5, 0.5))
	_emblem(p, k)
	p.draw_set_transform(Vector2.ZERO)


## A faction's emblem engraved for the roundel (52 x 52, in colour: the faction's metal, one touch of its accent):
## Ossuren a rib arch cradling a rayed star, Vael a drop holding a crescent in a ring of moon phases, Karst an anvil
## under a radiant forge sun, Nacre a spiral shell unfolding among dots like a star chart, the joker a mask.
func _seal(p: Painter, k: int) -> void:
	var m: Color = GoodsCard.SUITS[k].metal.lightened(0.15)
	var a: Color = GoodsCard.SUITS[k].accent
	var dark := Color(0.02, 0.025, 0.05, 1.0)
	var c := Vector2(26, 26)
	match k:
		0: # Ossuren
			var ac := Vector2(26, 36)
			for r in [23.0, 16.5]:
				p.draw_arc(ac, r, PI, TAU, 32, m, 2.6, true)
				p.draw_arc(ac, r - 3.0, PI + 0.12, TAU - 0.12, 32, m, 1.0, true)
				p.draw_circle(ac + Vector2(-r + 1.5, 0), 1.6, m, true, -1.0, true)
				p.draw_circle(ac + Vector2(r - 1.5, 0), 1.6, m, true, -1.0, true)
			p.draw_line(Vector2(2, 37), Vector2(50, 37), m, 2.0, true)
			p.draw_line(Vector2(8, 41), Vector2(44, 41), m, 1.0, true)
			for i in 9:
				var t := PI + PI * (i + 0.5) / 9.0
				p.draw_line(ac + Vector2(cos(t), sin(t)) * 7.0, ac + Vector2(cos(t), sin(t)) * 10.5, m, 1.0, true)
			_star8(p, ac + Vector2(0, -2), 6.5, a)
			for q in [Vector2(10, 46), Vector2(26, 47), Vector2(42, 46)]:
				p.draw_circle(q, 1.1, m, true, -1.0, true)
		1: # Vael
			for i in 8:
				var t := -PI * 0.5 + TAU * i / 8.0
				var q := c + Vector2(cos(t), sin(t)) * 21.0
				p.draw_circle(q, 3.4, m, true, -1.0, true)
				var ph := float(i) / 8.0 # a phase: the dark disc slides across
				if i != 0:
					p.draw_circle(q + Vector2((ph - 0.5) * 2.0 * 6.0 * (1.0 if i < 4 else 1.0), 0), 3.0, dark, true, -1.0, true)
			p.draw_arc(c, 15.5, 0, TAU, 40, m, 1.0, true)
			var drop := PackedVector2Array([Vector2(26, 11)])
			for i in 21:
				var t := -PI * 0.2 + (PI * 1.4) * i / 20.0
				drop.append(Vector2(26, 31) + Vector2(cos(t), sin(t)) * 9.0)
			drop.append(Vector2(26, 11))
			p.draw_polyline(drop, m, 2.6, true)
			# a crescent inside it
			p.draw_circle(Vector2(26, 30), 5.0, a, true, -1.0, true)
			p.draw_circle(Vector2(28.5, 28.5), 4.2, dark, true, -1.0, true)
		2: # Karst
			var sc := Vector2(26, 22)
			for i in 11:
				var t := PI + PI * (i + 0.5) / 11.0
				p.draw_line(sc + Vector2(cos(t), sin(t)) * 9.5, sc + Vector2(cos(t), sin(t)) * (19.0 if i % 2 == 0 else 15.0), m, 1.4 if i % 2 == 0 else 1.0, true)
			p.draw_arc(sc, 7.0, PI, TAU, 20, m, 1.4, true)
			var sun := PackedVector2Array([sc + Vector2(-5.5, 0)])
			for i in 13:
				var t := PI + PI * i / 12.0
				sun.append(sc + Vector2(cos(t), sin(t)) * 5.5)
			p.draw_colored_polygon(sun, a)
			var anvil := PackedVector2Array([Vector2(5, 25), Vector2(47, 25), Vector2(47, 31), Vector2(37, 32),
					Vector2(35, 39), Vector2(42, 44), Vector2(42, 48), Vector2(10, 48), Vector2(10, 44), Vector2(17, 39),
					Vector2(15, 32), Vector2(9, 31), Vector2(5, 25)])
			p.draw_colored_polygon(anvil, GoodsCard.SUITS[2].deep)
			p.draw_polyline(anvil, m, 2.4, true)
			p.draw_line(Vector2(9, 28), Vector2(43, 28), m, 1.0, true)
			for i in 3:
				p.draw_line(Vector2(16 + i * 8, 47), Vector2(20 + i * 8, 44), m, 1.0, true)
		3: # Nacre
			var sc := Vector2(27, 28)
			var spiral := PackedVector2Array()
			var inner := PackedVector2Array()
			for i in 81:
				var th := 3.3 * PI * i / 80.0
				var r := 1.8 * exp(0.24 * th)
				var d := Vector2(cos(th + 2.4), sin(th + 2.4))
				spiral.append(sc + d * r)
				if th > PI:
					inner.append(sc + d * r * 0.78)
			p.draw_polyline(spiral, m, 2.6, true)
			p.draw_polyline(inner, m, 1.0, true)
			for i in range(24, 80, 8): # chamber walls
				var th := 3.3 * PI * i / 80.0
				var r := 1.8 * exp(0.24 * th)
				var d := Vector2(cos(th + 2.4), sin(th + 2.4))
				p.draw_line(sc + d * r * 0.55, sc + d * r, m, 1.0, true)
			# a star chart round it: dots joined by fine lines
			var chart := [Vector2(6, 8), Vector2(14, 4), Vector2(24, 6), Vector2(44, 10), Vector2(48, 20)]
			for i in chart.size() - 1:
				if i != 2:
					p.draw_line(chart[i], chart[i + 1], m, 0.8, true)
			for q in chart:
				p.draw_circle(q, 1.5, m, true, -1.0, true)
			p.draw_circle(sc, 2.6, a, true, -1.0, true)
			_star4(p, Vector2(44, 10), 4.0, a)
		4: # the joker
			for sx in [-1.0, 1.0]:
				var e := c + Vector2(sx * 11.0, 2.0)
				var lens := PackedVector2Array()
				for i in 25:
					var t := TAU * i / 24.0
					lens.append(e + Vector2(cos(t) * 11.0, sin(t) * 7.5))
				p.draw_polyline(lens, m, 2.4, true)
				p.draw_circle(e, 3.2, a, true, -1.0, true)
			for i in 7:
				var t := PI + PI * (i + 0.5) / 7.0
				p.draw_line(c + Vector2(cos(t), sin(t)) * 17.0, c + Vector2(cos(t), sin(t)) * 23.0, m, 1.0, true)
			_star4(p, Vector2(26, 42), 4.0, m)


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

func _scene(p: Painter, name: String) -> void:
	match name:
		"Water": _water(p)
		"Ochre": _spice(p, 1)
		"Ore": _ore(p)
		"Silk": _silk(p)
		"Parts": _parts(p)
		"Glass": _glass(p)
		"Relics": _relics(p)
		"Amaranth": _spice(p, 2)
		"Cerule": _spice(p, 3)
		"Joker": _joker(p)
		"Salt": _salt(p)
		"Labor": _labor(p)
		"Grain": _grain_field(p)
		"Medicine": _medicine(p)
		"Gold": _gold(p)
		"Organics": _organics(p)
		"Xenon": _xenon(p)
		"Solferine": _carmine(p)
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


# ---------------------------------------------------------------- the four goods added for the deck (2026-12-23)
const SALT := Color(1.0, 0.86, 0.88)
const WHEAT := Color(1.0, 0.84, 0.4)
const LEAF := Color(0.5, 0.88, 0.38)
const TONIC := Color(0.35, 1.0, 0.72)
const GOLDEN := Color(1.0, 0.8, 0.3)


## Salt: a cut crystal cube over a salt pan of cracked cells, small cubes about it.
func _salt(p: Painter) -> void:
	_sky_stars(p, 10)
	_cube(p, Vector2(92, 46), 24.0, true)
	for i in 8:
		var a := TAU * i / 8.0 + 0.2
		var c := Vector2(92, 46)
		p.draw_line(c + Vector2(cos(a), sin(a)) * 36.0, c + Vector2(cos(a), sin(a)) * (46.0 if i % 2 == 0 else 41.0), E, 1.6, true)
	_cube(p, Vector2(26, 132), 9.0, false)
	_cube(p, Vector2(160, 120), 11.0, false)
	_cube(p, Vector2(150, 150), 6.0, false)
	# the pan: rows of cracked cells, smaller toward the horizon
	p.draw_line(Vector2(0, 166), Vector2(184, 166), E, 1.6, true)
	var ys := [166.0, 176.0, 190.0, 208.0, 230.0]
	for j in ys.size() - 1:
		var y0: float = ys[j]
		var y1: float = ys[j + 1]
		var n := 6 + (ys.size() - j) * 2
		var pts := PackedVector2Array()
		for i in n + 1:
			var x := -8.0 + 200.0 * i / n
			pts.append(Vector2(x, y1 - (3.0 if i % 2 == 0 else 0.0)))
			if i < n:
				p.draw_line(Vector2(x + (100.0 / n) * (1 if j % 2 == 0 else -1) * 0.5, y0), Vector2(x, y1 - 3.0 if i % 2 == 0 else y1), SALT if j % 2 else E, 1.4, true)
		p.draw_polyline(pts, E if j % 2 == 0 else SALT, 1.6, true)


## Labor (2026-12-23, the user's new good; the coordinator: "a mine's mouth under a black sun, with ladders or stepped
## terraces"): a black sun with a thin ember corona up top (where the model leaves it seen), an open pit cut in steps
## below it, ladders down the risers, the mine's mouth at the foot with a lamp's glow inside.
const EMBER := Color(1.0, 0.6, 0.28)


func _labor(p: Painter) -> void:
	_sky_stars(p, 8)
	var sun := Vector2(92, 44)
	for i in 16:
		var a := TAU * i / 16.0
		p.draw_line(sun + Vector2(cos(a), sin(a)) * 27.0, sun + Vector2(cos(a), sin(a)) * (40.0 if i % 2 == 0 else 33.0), E, 1.6, true)
	p.draw_arc(sun, 23.5, 0, TAU, 40, EMBER, 2.4, true)
	p.draw_circle(sun, 21.0, Color(0.02, 0.02, 0.04), true, -1.0, true)
	p.draw_arc(sun, 21.0, 0, TAU, 40, E, 1.8, true)
	# the pit's light: a soft warm glow where the hologram stands, so its dark worker reads against it
	for k in 14:
		var r := 78.0 - k * 5.0
		p.draw_circle(Vector2(92, 168), r, Color(EMBER.r, EMBER.g * 0.85, EMBER.b * 0.6, 0.035 + k * 0.006), true, -1.0, true)
	# the pit: steps cut down and inward from the rim to the floor
	var rim := 100.0
	var steps := 5
	var dy := 21.0
	var dx := 13.0
	p.draw_line(Vector2(-4, rim), Vector2(188, rim), E, 1.8, true)
	for k in steps:
		var y0 := rim + k * dy
		var y1 := y0 + dy
		var xl := 2.0 + k * dx
		var xr := 182.0 - k * dx
		# risers, then the tread at their foot
		p.draw_line(Vector2(xl, y0), Vector2(xl + dx * 0.35, y1), E, 1.6, true)
		p.draw_line(Vector2(xr, y0), Vector2(xr - dx * 0.35, y1), E, 1.6, true)
		p.draw_line(Vector2(xl + dx * 0.35, y1), Vector2(xl + dx, y1), EMBER if k % 2 else E, 1.4, true)
		p.draw_line(Vector2(xr - dx * 0.35, y1), Vector2(xr - dx, y1), EMBER if k % 2 else E, 1.4, true)
		# strata on the tread's face, dashed
		var x := xl + dx + 4.0
		while x < xr - dx - 4.0:
			p.draw_line(Vector2(x, y0 + dy * 0.5), Vector2(minf(x + 6.0, xr - dx - 4.0), y0 + dy * 0.5), E * Color(1, 1, 1, 0.45), 1.0, true)
			x += 12.0
		# a ladder down every other riser, sides alternating
		if k < steps - 1:
			var lx := (xl + dx * 0.9) if k % 2 == 0 else (xr - dx * 0.9)
			for sx in [-3.0, 3.0]:
				p.draw_line(Vector2(lx + sx, y1 - 2.0), Vector2(lx + sx, y1 + dy + 1.0), E, 1.2, true)
			for r in 4:
				var ry := y1 + 2.0 + r * dy / 4.0
				p.draw_line(Vector2(lx - 3.0, ry), Vector2(lx + 3.0, ry), E, 1.0, true)
	# the mine's mouth on the floor: a heavy timbered arch, dark, a lamp's glow deep inside
	var m := Vector2(92, 228)
	var arch := PackedVector2Array()
	for i in 13:
		var a := PI + PI * i / 12.0
		arch.append(m + Vector2(cos(a) * 20.0, -16.0 + sin(a) * 18.0))
	arch.append(m + Vector2(20, 0))
	arch.insert(0, m + Vector2(-20, 0))
	p.draw_colored_polygon(arch, Color(0.02, 0.02, 0.04))
	p.draw_circle(m + Vector2(0, -12), 6.0, EMBER * Color(1, 1, 1, 0.35), true, -1.0, true)
	p.draw_circle(m + Vector2(0, -12), 2.6, EMBER, true, -1.0, true)
	p.draw_polyline(arch, E, 2.4, true)
	p.draw_line(m + Vector2(-25, -34), m + Vector2(25, -34), E, 2.4, true) # the lintel
	for sx in [-23.0, 23.0]:
		p.draw_line(m + Vector2(sx, -34), m + Vector2(sx, 0), E, 2.0, true)


func _cube(p: Painter, c: Vector2, s: float, big: bool) -> void:
	var top := PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.87, -s * 0.5), c, c + Vector2(-s * 0.87, -s * 0.5)])
	var left := PackedVector2Array([c + Vector2(-s * 0.87, -s * 0.5), c, c + Vector2(0, s), c + Vector2(-s * 0.87, s * 0.5)])
	var right := PackedVector2Array([c, c + Vector2(s * 0.87, -s * 0.5), c + Vector2(s * 0.87, s * 0.5), c + Vector2(0, s)])
	p.draw_colored_polygon(top, SALT)
	p.draw_colored_polygon(left, SALT * Color(0.8, 0.72, 0.76))
	p.draw_colored_polygon(right, SALT * Color(0.55, 0.48, 0.55))
	for f in [top, left, right]:
		var q: PackedVector2Array = f.duplicate()
		q.append(f[0])
		p.draw_polyline(q, E, 2.2 if big else 1.4, true)
	if big:
		_star4(p, c + Vector2(-s * 0.3, -s * 0.55), 4.0, Color(1, 1, 1))


## Grain: three ears fanned before a ring of the sun, furrows running to the horizon, stalks at the sides.
func _grain_field(p: Painter) -> void:
	_sky_stars(p, 8)
	var c := Vector2(92, 48)
	p.draw_arc(c, 30.0, 0, TAU, 48, WHEAT, 2.0, true)
	for i in 16:
		var a := TAU * i / 16.0
		p.draw_line(c + Vector2(cos(a), sin(a)) * 34.0, c + Vector2(cos(a), sin(a)) * (42.0 if i % 2 == 0 else 38.0), E, 1.4, true)
	for k in [-1, 0, 1]:
		_ear(p, Vector2(92, 84), -PI * 0.5 + k * 0.5, 52.0 if k == 0 else 44.0, true)
	# furrows to a point on the horizon
	var vp := Vector2(92, 150)
	p.draw_line(Vector2(0, 158), Vector2(184, 158), E, 1.6, true)
	for i in 11:
		var x := -60.0 + 304.0 * i / 10.0
		var from := vp.lerp(Vector2(x, 228), 0.08)
		p.draw_line(from, Vector2(x, 228), LEAF if i % 2 else E, 1.5, true)
	# stalks at the sides
	for sx in [16.0, 30.0, 154.0, 168.0]:
		_ear(p, Vector2(sx, 228), -PI * 0.5 + (0.08 if sx > 92.0 else -0.08), 90.0, false)


func _ear(p: Painter, foot: Vector2, a: float, length: float, big: bool) -> void:
	var d := Vector2(cos(a), sin(a))
	var n := Vector2(-d.y, d.x)
	var tip := foot + d * length
	p.draw_line(foot, tip, LEAF if not big else E, 1.8 if big else 1.4, true)
	var k0 := 0.45 if big else 0.72
	var kernels := 6 if big else 4
	for i in kernels:
		var t := k0 + (1.0 - k0) * (i + 0.5) / kernels
		var q := foot + d * length * t
		for sd in [-1.0, 1.0]:
			var kc: Vector2 = q + n * sd * (3.2 if big else 2.2) - d * 1.5
			var pts := PackedVector2Array()
			for j in 12:
				var b := TAU * j / 12.0
				pts.append(kc + d * cos(b) * (4.0 if big else 2.8) + n * sin(b) * (2.2 if big else 1.5))
			p.draw_colored_polygon(pts, WHEAT)
	p.draw_line(tip, tip + d * (8.0 if big else 5.0), WHEAT, 1.2, true)


## Medicine: a round flask of glowing tonic between two laurel branches, drops falling at the sides.
func _medicine(p: Painter) -> void:
	_sky_stars(p, 10)
	var bc := Vector2(92, 58)
	var r := 18.0
	# the tonic: the flask's lower part, glowing
	var liquid := PackedVector2Array()
	for i in 25:
		var a := -0.25 + (PI + 0.5) * i / 24.0
		liquid.append(bc + Vector2(cos(a), sin(a)) * r)
	p.draw_colored_polygon(liquid, TONIC)
	p.draw_line(liquid[0], liquid[liquid.size() - 1], Color(0.8, 1.0, 0.9), 1.6, true)
	# the flask: body, neck, lip
	var body := PackedVector2Array()
	for i in 41:
		var a := -PI * 0.5 + 0.38 + (TAU - 0.76) * i / 40.0
		body.append(bc + Vector2(cos(a), sin(a)) * r)
	p.draw_polyline(body, E, 2.4, true)
	var nl := bc + Vector2(cos(-PI * 0.5 - 0.38), sin(-PI * 0.5 - 0.38)) * r
	var nr := bc + Vector2(cos(-PI * 0.5 + 0.38), sin(-PI * 0.5 + 0.38)) * r
	p.draw_line(nl, Vector2(nl.x, 20), E, 2.4, true)
	p.draw_line(nr, Vector2(nr.x, 20), E, 2.4, true)
	p.draw_line(Vector2(nl.x - 3, 20), Vector2(nr.x + 3, 20), E, 2.6, true)
	for i in 3: # bubbles
		p.draw_circle(bc + Vector2(-6 + i * 6, 6 - i * 3), 1.6 + i * 0.4, Color(0.85, 1.0, 0.95), true, -1.0, true)
	# laurel either side
	for sx in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		for i in 13:
			var t := float(i) / 12.0
			pts.append(bc + Vector2(sx * (30.0 + sin(t * PI) * 6.0), 30.0 - t * 58.0))
		p.draw_polyline(pts, E, 1.6, true)
		for i in range(1, 12, 2):
			var q: Vector2 = pts[i]
			var d: Vector2 = (pts[i + 1] - pts[i - 1]).normalized()
			for side in [-1.0, 1.0]:
				var lc: Vector2 = q + Vector2(-d.y, d.x) * side * 5.0 + d * 2.0
				var leaf := PackedVector2Array()
				for j in 12:
					var b := TAU * j / 12.0
					leaf.append(lc + d * cos(b) * 5.0 + Vector2(-d.y, d.x) * sin(b) * 2.2)
				p.draw_colored_polygon(leaf, LEAF)
	# drops falling at the sides
	var r2 := RandomNumberGenerator.new()
	r2.seed = 77
	for i in 8:
		var q := Vector2(r2.randf_range(10, 174), r2.randf_range(110, 200))
		if absf(q.x - 92.0) < 46.0:
			continue
		var drop := PackedVector2Array([q + Vector2(0, -6)])
		for j in 9:
			var b := -0.3 + (PI + 0.6) * j / 8.0
			drop.append(q + Vector2(cos(b), sin(b)) * 3.2)
		p.draw_colored_polygon(drop, TONIC)
	p.draw_line(Vector2(0, 214), Vector2(184, 214), E, 2.0, true)
	p.draw_line(Vector2(14, 222), Vector2(170, 222), E, 1.4, true)


## Gold: the grandest of the plain ranks: a great sun with long rays in a dotted ring, fluted pillars either side, bars
## stacked at the foot.
func _gold(p: Painter) -> void:
	_sky_stars(p, 12)
	var c := Vector2(92, 52)
	for i in 28:
		var a := TAU * i / 28.0
		var long := 44.0 if i % 2 == 0 else 31.0
		p.draw_line(c + Vector2(cos(a), sin(a)) * 21.0, c + Vector2(cos(a), sin(a)) * long, GOLDEN if i % 2 == 0 else E, 2.0 if i % 2 == 0 else 1.4, true)
	p.draw_circle(c, 17.0, GOLDEN, true, -1.0, true)
	p.draw_circle(c, 17.0, E, false, 2.2, true)
	p.draw_circle(c, 11.0, Color(1.0, 0.92, 0.6), false, 1.6, true)
	_star8(p, c, 8.0, Color(1.0, 0.97, 0.85))
	for i in 36:
		var a := TAU * i / 36.0
		p.draw_circle(c + Vector2(cos(a), sin(a)) * 50.0, 1.3, E, true, -1.0, true)
	# pillars
	for x in [20.0, 164.0]:
		p.draw_line(Vector2(x - 8, 104), Vector2(x + 8, 104), E, 2.2, true)
		p.draw_line(Vector2(x - 10, 99), Vector2(x + 10, 99), GOLDEN, 2.0, true)
		for f in 3:
			p.draw_line(Vector2(x - 5 + f * 5, 106), Vector2(x - 5 + f * 5, 210), E if f != 1 else GOLDEN, 1.4, true)
		p.draw_line(Vector2(x - 10, 212), Vector2(x + 10, 212), E, 2.2, true)
	# bars stacked at the foot
	for row in 2:
		var n := 4 - row
		for i in n:
			var x := 92.0 + (i - (n - 1) * 0.5) * 34.0
			var y := 216.0 - row * 13.0
			var bar := PackedVector2Array([Vector2(x - 15, y), Vector2(x + 15, y), Vector2(x + 11, y - 11), Vector2(x - 11, y - 11), Vector2(x - 15, y)])
			p.draw_colored_polygon(bar, GOLDEN * Color(0.75, 0.6, 0.35))
			p.draw_polyline(bar, GOLDEN, 1.6, true)


## A suit's emblem (64 x 64, in colour, bold: told apart by shape and colour at phone size), by GoodsCard.SUITS
## index (the four houses, after DESIGN.md's emblems): Ossuren a rib arch over a star, Vael a drop in a ring, Karst an
## anvil, Nacre a spiral shell; the joker a mask. Change a suit here and in GoodsCard.SUITS together.
func _emblem(p: Painter, k: int) -> void:
	var c := Vector2(32, 32)
	var ink := E
	var dark := Color(0.02, 0.025, 0.06)
	var acc: Color = GoodsCard.SUITS[k].accent
	match k:
		0: # Ossuren: bone ribs arched over a gold star
			var bone: Color = GoodsCard.SUITS[0].metal
			var ac := Vector2(32, 50)
			for r in [28.0, 19.0]:
				p.draw_arc(ac, r, PI, TAU, 28, ink, 6.0, true)
				p.draw_arc(ac, r, PI, TAU, 28, bone, 3.6, true)
			p.draw_line(Vector2(2, 51), Vector2(62, 51), ink, 4.4, true)
			p.draw_line(Vector2(3, 51), Vector2(61, 51), bone, 2.2, true)
			_star4(p, Vector2(32, 40), 14.0, ink)
			_star4(p, Vector2(32, 40), 11.0, acc)
		1: # Vael: a sapphire drop inside a silver ring
			var silver: Color = GoodsCard.SUITS[1].accent
			p.draw_arc(c, 27.0, 0, TAU, 48, ink, 7.0, true)
			p.draw_arc(c, 27.0, 0, TAU, 48, silver, 4.4, true)
			var drop := PackedVector2Array([Vector2(32, 10)])
			for i in 25:
				var a := -PI * 0.18 + (PI * 1.36) * i / 24.0
				drop.append(Vector2(32, 37) + Vector2(cos(a), sin(a)) * 12.0)
			drop.append(Vector2(32, 10))
			p.draw_colored_polygon(drop, GoodsCard.SUITS[1].deep.lerp(GoodsCard.SUITS[1].metal, 0.45))
			p.draw_polyline(drop, ink, 2.4, true)
			p.draw_arc(Vector2(32, 37), 6.5, PI * 0.15, PI * 0.85, 10, Color(0.85, 0.92, 1.0), 2.0, true)
		2: # Karst: a square black-steel anvil gone maroon, its face garnet, ember stripes on the foot
			var steel := Color(0.3, 0.17, 0.19)
			var anvil := PackedVector2Array([Vector2(4, 16), Vector2(58, 16), Vector2(58, 27), Vector2(44, 29),
					Vector2(42, 40), Vector2(52, 48), Vector2(52, 56), Vector2(12, 56), Vector2(12, 48), Vector2(22, 40),
					Vector2(20, 29), Vector2(12, 27), Vector2(4, 16)])
			p.draw_colored_polygon(anvil, steel)
			p.draw_polyline(anvil, ink, 2.6, true)
			p.draw_colored_polygon(PackedVector2Array([Vector2(7, 18), Vector2(56, 18), Vector2(56, 23), Vector2(9, 23)]), GoodsCard.SUITS[2].metal)
			for i in 4: # hazard stripes on the foot
				var x := 16.0 + i * 9.0
				p.draw_line(Vector2(x, 54), Vector2(x + 6, 49), acc, 2.4, true)
		3: # Nacre: a spiral shell in amethyst, the spiral deep purple, chambers in pearl
			var pearl: Color = GoodsCard.SUITS[3].metal
			var sea: Color = GoodsCard.SUITS[3].accent
			var sc := Vector2(34, 33)
			var spiral := PackedVector2Array()
			var outer := PackedVector2Array([sc])
			var n := 90
			for i in n + 1:
				var th := 3.4 * PI * i / n
				var r := 2.2 * exp(0.235 * th)
				var q := sc + Vector2(cos(th + 2.2), sin(th + 2.2)) * r
				spiral.append(q)
				if th >= 1.4 * PI:
					outer.append(q)
			p.draw_colored_polygon(outer, pearl)
			for i in range(30, n, 6): # chamber walls between the turns
				var th := 3.4 * PI * i / n
				var r := 2.2 * exp(0.235 * th)
				var d := Vector2(cos(th + 2.2), sin(th + 2.2))
				p.draw_line(sc + d * r * 0.25, sc + d * r * 0.98, sea, 1.6, true)
			p.draw_polyline(spiral, GoodsCard.SUITS[3].deep, 3.4, true)
			outer.append(sc)
			p.draw_polyline(outer, ink, 2.2, true)
		GoodsCard.SUIT_JOKER:
			for sx in [-1.0, 1.0]:
				var e := c + Vector2(sx * 13.5, 0)
				var lens := PackedVector2Array()
				for i in 21:
					var a := TAU * i / 20.0
					lens.append(e + Vector2(cos(a) * 14.5, sin(a) * 10.5))
				p.draw_colored_polygon(lens, CRIMSON)
				p.draw_polyline(lens, ink, 2.6, true)
				p.draw_circle(e, 4.2, dark, true, -1.0, true)


## A court's head piece (80 x 56, white: tinted with the frame), standing on the canopy's point and rising past the
## card's top: J a lancet spire, Q crescent horns, K a crown of five starred points, A a radiant halo.
func _crown(p: Painter, k: int) -> void:
	var mid := 40.0
	var by := 36.0 # the band
	p.draw_line(Vector2(14, by), Vector2(66, by), W, 2.4, true)
	p.draw_line(Vector2(18, by + 5), Vector2(62, by + 5), W, 1.4, true)
	match k:
		0: # J: a lancet spire, side prongs
			var sp := PackedVector2Array([Vector2(30, by), Vector2(31, 18), Vector2(mid, 3), Vector2(49, 18), Vector2(50, by)])
			p.draw_polyline(sp, W, 2.4, true)
			p.draw_polyline(PackedVector2Array([Vector2(34, by), Vector2(35, 20), Vector2(mid, 10), Vector2(45, 20), Vector2(46, by)]), W, 1.2, true)
			_diamond(p, Vector2(mid, 24), 4.0, W)
			for sx in [-1.0, 1.0]:
				p.draw_polyline(PackedVector2Array([Vector2(mid + sx * 14, by), Vector2(mid + sx * 20, 24), Vector2(mid + sx * 19, 16)]), W, 2.0, true)
				p.draw_circle(Vector2(mid + sx * 19, 14.5), 2.0, W, true, -1.0, true)
		1: # Q: crescent horns cradling an orb
			for sx in [-1.0, 1.0]:
				var pts := PackedVector2Array()
				for i in 13:
					var t := float(i) / 12.0
					pts.append(Vector2(mid + sx * (6.0 + 22.0 * sin(t * PI * 0.55)), by - t * 30.0 + pow(t, 3.0) * 6.0))
				p.draw_polyline(pts, W, 3.0, true)
				_star4(p, pts[pts.size() - 1] + Vector2(-sx * 1.5, -3.0), 4.0, W)
			p.draw_circle(Vector2(mid, 22), 7.0, W, false, 2.2, true)
			p.draw_circle(Vector2(mid, 22), 2.6, W, true, -1.0, true)
		2: # K: five points, stars on them
			var tops := [Vector2(16, 18), Vector2(28, 10), Vector2(mid, 2), Vector2(52, 10), Vector2(64, 18)]
			var pts := PackedVector2Array([Vector2(14, by)])
			for i in tops.size():
				pts.append(tops[i] + Vector2(0, 6))
				if i < tops.size() - 1:
					pts.append(Vector2((tops[i].x + tops[i + 1].x) * 0.5, by - 12.0))
			pts.append(Vector2(66, by))
			p.draw_polyline(pts, W, 2.4, true)
			for i in tops.size():
				if i % 2 == 0:
					_star4(p, tops[i], 5.0 if i == 2 else 3.6, W)
				else:
					p.draw_circle(tops[i] + Vector2(0, 2), 2.4, W, true, -1.0, true)
			for i in 4:
				_diamond(p, Vector2(22 + i * 12.0, by - 5.0), 2.4, W)
		3: # A: a halo of rays and an eight-pointed star
			var hc := Vector2(mid, by - 4.0)
			for i in 15:
				var a := PI + PI * (i + 0.5) / 15.0
				var long := 30.0 if i % 2 == 0 else 22.0
				p.draw_line(hc + Vector2(cos(a), sin(a)) * 13.0, hc + Vector2(cos(a), sin(a)) * long, W, 1.8 if i % 2 == 0 else 1.2, true)
			p.draw_arc(hc, 16.0, PI, TAU, 24, W, 1.4, true)
			_star8(p, hc + Vector2(0, -4), 10.0, W)


func _crate(p: Painter) -> void:
	_sky_stars(p, 16)
	var pts := [Vector2(30, 60), Vector2(62, 36), Vector2(98, 52), Vector2(140, 30), Vector2(156, 78)]
	for i in pts.size() - 1:
		p.draw_line(pts[i], pts[i + 1], E, 1.4, true)
	for q in pts:
		_star4(p, q, 5.0, E)
	p.draw_line(Vector2(0, 214), Vector2(184, 214), E, 2.4, true)


# ---------------------------------------------------------------- ship part symbols

## A quadratic curve a -> b bent toward c, as points (ends included).
func _qb(a: Vector2, c: Vector2, b: Vector2, n := 12) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		var t := float(i) / n
		pts.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
	return pts


func _join(parts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: PackedVector2Array in parts:
		for v in q:
			if out.is_empty() or out[out.size() - 1].distance_to(v) > 0.01:
				out.append(v)
	return out


func _rect_pts(r: Rect2, rot := 0.0) -> PackedVector2Array:
	var c := r.get_center()
	var h := r.size * 0.5
	var pts := PackedVector2Array()
	for q in [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y), Vector2(-h.x, -h.y)]:
		pts.append(c + (q as Vector2).rotated(rot))
	return pts


## A pointed arch from base y0 up: sides at x0 and x1 to y_side, meeting at y_top.
func _ogee(x0: float, x1: float, y0: float, y_side: float, y_top: float) -> PackedVector2Array:
	var cx := (x0 + x1) * 0.5
	return _join([PackedVector2Array([Vector2(x0, y0), Vector2(x0, y_side)]),
		_qb(Vector2(x0, y_side), Vector2(x0, y_top + (y_side - y_top) * 0.25), Vector2(cx, y_top)),
		_qb(Vector2(cx, y_top), Vector2(x1, y_top + (y_side - y_top) * 0.25), Vector2(x1, y_side)),
		PackedVector2Array([Vector2(x1, y0)])])


## The cloak of the Fence (its outline, closed), shared by its drawing and the hole it cuts in the card behind it.
func _cloak() -> PackedVector2Array:
	return _join([_qb(Vector2(8, 58), Vector2(9, 22), Vector2(26, 5)), _qb(Vector2(26, 5), Vector2(44, 14), Vector2(46, 58)),
		PackedVector2Array([Vector2(8, 58)])])


## What the front layer of a symbol covers in its back layer (64-texel space).
func _symbol_holes(part: String) -> Array:
	match part:
		"fence":
			return [_cloak()]
		"collector":
			var out := []
			for c: Vector2 in [Vector2(32, 15), Vector2(48, 42), Vector2(16, 42)]:
				out.append(_rect_pts(Rect2(c - Vector2(9, 12), Vector2(18, 24))))
			return out
		"charter":
			var disc := PackedVector2Array()
			for i in 32:
				disc.append(Vector2(32, 36) + Vector2.from_angle(TAU * i / 32.0) * 17.0)
			return [disc]
	return []


## A ship part's engraved symbol, 64 x 64, white on clear, bold enough for a 25 px roundel. Layer 0 is drawn first
## and cut by `_symbol_holes`; layer 1 goes over it. Each says what the part does (the coordinator's list).
func _symbol(p: Painter, part: String, layer: int) -> void:
	var b := 3.2 # main stroke
	var f := 1.6 # fine stroke
	var front := layer == 1
	match part:
		"feeder": # spice falling from a hopper into a flame
			if front:
				return
			p.draw_polyline(PackedVector2Array([Vector2(18, 4), Vector2(46, 4), Vector2(36, 14), Vector2(28, 14), Vector2(18, 4)]), W, b, true)
			p.draw_line(Vector2(22, 8), Vector2(42, 8), W, f, true)
			for g in [[Vector2(32, 19), 2.4], [Vector2(31, 24), 2.0], [Vector2(33, 28.5), 1.7]]:
				_diamond(p, g[0], g[1], W)
			var flame := _join([_qb(Vector2(32, 33), Vector2(44, 42), Vector2(42, 52)),
				_qb(Vector2(42, 52), Vector2(32, 64), Vector2(22, 52)), _qb(Vector2(22, 52), Vector2(20, 42), Vector2(32, 33))])
			p.draw_polyline(flame, W, b, true)
			var inner := _join([_qb(Vector2(32, 42), Vector2(38, 48), Vector2(36, 54)),
				_qb(Vector2(36, 54), Vector2(32, 58), Vector2(28, 54)), _qb(Vector2(28, 54), Vector2(26, 48), Vector2(32, 42))])
			p.draw_colored_polygon(inner, W)
			_star4(p, Vector2(13, 40), 4.5, W)
			_star4(p, Vector2(52, 34), 3.5, W)
		"wheel": # the run closed into a wheel, the Ace joining its ends at the top
			if front:
				return
			var c := Vector2(32, 35)
			p.draw_arc(c, 23.0, -PI * 0.5 + 0.42, PI * 1.5 - 0.42, 40, W, b, true)
			p.draw_arc(c, 6.0, 0, TAU, 20, W, f * 1.4, true)
			for k in 6:
				var d := Vector2.from_angle(PI * 0.5 + k * TAU / 6.0)
				if k != 3: # (the top spoke would cross the A)
					p.draw_line(c + d * 6.0, c + d * 23.0, W, f, true)
					_diamond(p, c + d * 23.0, 3.2, W)
			var fs := 24
			var w := cinzel.get_string_size("A", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			p.draw_string(cinzel, Vector2(32 - w * 0.5, 21), "A", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, W)
		"haggler": # the scale tipped: the price weighed down
			if front:
				return
			p.draw_line(Vector2(32, 14), Vector2(32, 55), W, b, true)
			p.draw_line(Vector2(20, 57), Vector2(44, 57), W, b, true)
			p.draw_line(Vector2(26, 53), Vector2(38, 53), W, f, true)
			_diamond(p, Vector2(32, 9), 3.6, W)
			var l := Vector2(11, 23)
			var r := Vector2(53, 13)
			p.draw_line(l, r, W, b, true)
			for e in [[l, 44.0], [r, 33.0]]:
				var top: Vector2 = e[0]
				var y: float = e[1]
				p.draw_line(top, Vector2(top.x - 8, y), W, f, true)
				p.draw_line(top, Vector2(top.x + 8, y), W, f, true)
				p.draw_arc(Vector2(top.x, y), 8.5, 0, PI, 14, W, b, true)
			p.draw_arc(Vector2(11, 40), 3.6, 0, TAU, 14, W, f * 1.4, true)
		"fence": # a card changing hands behind a cloak
			if not front:
				var rc := Rect2(Vector2(44, 27), Vector2(15, 21))
				p.draw_polyline(_rect_pts(rc, 0.42), W, b * 0.85, true)
				_diamond(p, rc.get_center() + Vector2(1, 0), 3.4, W)
				return
			p.draw_polyline(_cloak(), W, b, true)
			p.draw_polyline(_qb(Vector2(18, 22), Vector2(26, 15), Vector2(34, 20)), W, f, true) # the hood's rim
			p.draw_line(Vector2(20, 28), Vector2(15, 56), W, f, true)
			p.draw_line(Vector2(29, 28), Vector2(29, 56), W, f, true)
			p.draw_line(Vector2(37, 28), Vector2(40, 56), W, f, true)
		"collector": # three alike in a ring
			if not front:
				p.draw_arc(Vector2(32, 34), 23.0, 0, TAU, 48, W, f * 1.4, true)
				for a in [PI * 0.5, -PI / 6.0, PI * 7.0 / 6.0]:
					_diamond(p, Vector2(32, 34) + Vector2.from_angle(a + PI) * 23.0, 2.6, W)
				return
			for c: Vector2 in [Vector2(32, 15), Vector2(48, 42), Vector2(16, 42)]:
				p.draw_polyline(_rect_pts(Rect2(c - Vector2(7, 10), Vector2(14, 20))), W, b * 0.8, true)
				_diamond(p, c, 4.2, W)
		"berths": # three empty niches, glowing
			if front:
				return
			for x in [12.0, 32.0, 52.0]:
				p.draw_polyline(_ogee(x - 8, x + 8, 50, 31, 14), W, b * 0.9, true)
				for a in [-PI * 0.5, -PI * 0.5 - 0.55, -PI * 0.5 + 0.55]:
					var d := Vector2.from_angle(a)
					p.draw_line(Vector2(x, 47) + d * 4.0, Vector2(x, 47) + d * 11.0, W, f, true)
				p.draw_circle(Vector2(x, 47), 1.8, W, true, -1.0, true)
			p.draw_line(Vector2(2, 54), Vector2(62, 54), W, b, true)
			p.draw_line(Vector2(8, 59), Vector2(56, 59), W, f, true)
		"broker": # clasped hands under a star
			if front:
				return
			_star8(p, Vector2(32, 11), 10.0, W)
			for s in [-1.0, 1.0]:
				p.draw_line(Vector2(32 + (3 - 32) * s, 50), Vector2(32 + (21 - 32) * s, 34), W, b, true)
				p.draw_line(Vector2(32 + (12 - 32) * s, 61), Vector2(32 + (27 - 32) * s, 46), W, b, true)
				p.draw_line(Vector2(32 + (5 - 32) * s, 53), Vector2(32 + (14 - 32) * s, 60), W, f, true) # the cuff
			p.draw_arc(Vector2(32, 39), 10.5, 0, TAU, 28, W, b, true)
			for x in [27.0, 32.0, 37.0]:
				p.draw_line(Vector2(x, 32), Vector2(x, 46), W, f, true)
			p.draw_polyline(_qb(Vector2(24, 33), Vector2(30, 26), Vector2(36, 31)), W, f * 1.3, true) # the thumb
		"mill": # a millstone and its grains
			if front:
				return
			var c := Vector2(32, 27)
			p.draw_arc(c, 23.0, 0, TAU, 48, W, b, true)
			p.draw_arc(c, 19.0, 0, TAU, 48, W, f * 0.8, true)
			p.draw_polyline(_rect_pts(Rect2(c - Vector2(4.5, 4.5), Vector2(9, 9))), W, f * 1.4, true)
			for k in 8:
				var a := k * TAU / 8.0 + 0.2
				p.draw_line(c + Vector2.from_angle(a) * 7.5, c + Vector2.from_angle(a + 0.5) * 18.0, W, f, true)
			for g in [[Vector2(12, 57), 2.6], [Vector2(21, 60), 2.4], [Vector2(31, 56), 2.8], [Vector2(41, 60), 2.4], [Vector2(51, 57), 2.6], [Vector2(26, 53), 1.8], [Vector2(38, 53), 1.8]]:
				_diamond(p, g[0], g[1], W)
		"reliquary": # an eye in a shrine
			if front:
				return
			p.draw_polyline(_ogee(13, 51, 55, 30, 9), W, b, true)
			p.draw_polyline(_ogee(17.5, 46.5, 55, 31, 15), W, f * 0.8, true)
			_diamond(p, Vector2(32, 4.5), 3.2, W)
			p.draw_line(Vector2(6, 58), Vector2(58, 58), W, b, true)
			var e := Vector2(32, 38)
			p.draw_polyline(_qb(e + Vector2(-12, 0), e + Vector2(0, -11), e + Vector2(12, 0)), W, b * 0.8, true)
			p.draw_polyline(_qb(e + Vector2(-12, 0), e + Vector2(0, 11), e + Vector2(12, 0)), W, b * 0.8, true)
			p.draw_circle(e, 3.4, W, true, -1.0, true)
			for a in [-PI * 0.5, -PI * 0.5 - 0.6, -PI * 0.5 + 0.6]:
				var d := Vector2.from_angle(a)
				p.draw_line(e + d * 9.5, e + d * 13.5, W, f, true)
		"mirror": # one card reflected as two
			if front:
				return
			p.draw_line(Vector2(32, 8), Vector2(32, 56), W, b, true)
			_diamond(p, Vector2(32, 5), 3.0, W)
			_diamond(p, Vector2(32, 59), 3.0, W)
			for s in [-1.0, 1.0]:
				var col: Color = W if s < 0 else Color(1, 1, 1, 0.62)
				var cx: float = 32 + s * 16
				var rc := Rect2(Vector2(cx - 8, 19), Vector2(16, 26))
				p.draw_polyline(_rect_pts(rc), col, b * 0.85, true)
				_diamond(p, rc.get_center(), 4.2, col)
				_diamond(p, Vector2(cx - s * 4.5, 23.5), 1.8, col) # the corner mark, mirrored
		"patron": # an ear, and the rays of what it hears
			if front:
				return
			var outer := _join([_qb(Vector2(32, 13), Vector2(40, 5), Vector2(50, 14)),
				_qb(Vector2(50, 14), Vector2(58, 26), Vector2(46, 40)), _qb(Vector2(46, 40), Vector2(40, 46), Vector2(41, 52)),
				_qb(Vector2(41, 52), Vector2(39, 60), Vector2(31, 55))])
			p.draw_polyline(outer, W, b, true)
			var inner := _join([_qb(Vector2(36, 19), Vector2(44, 15), Vector2(47, 24)),
				_qb(Vector2(47, 24), Vector2(48, 32), Vector2(40, 35)), _qb(Vector2(40, 35), Vector2(35, 36), Vector2(37, 30))])
			p.draw_polyline(inner, W, b * 0.7, true)
			var c := Vector2(36, 32)
			for k in 5:
				var a := PI * 0.72 + k * 0.2
				var d := Vector2.from_angle(a)
				p.draw_line(c + d * (17.0 if k % 2 == 0 else 19.0), c + d * (29.0 if k % 2 == 0 else 25.0), W, f * 1.3, true)
		"charter": # a scroll under a wax seal; the seal's middle is left for the faction's emblem
			if not front:
				p.draw_line(Vector2(9, 9), Vector2(55, 9), W, b, true)
				p.draw_line(Vector2(9, 55), Vector2(55, 55), W, b, true)
				for y in [9.0, 55.0]:
					p.draw_arc(Vector2(7, y + 2.5), 3.0, 0, TAU, 12, W, f * 1.2, true)
					p.draw_arc(Vector2(57, y + 2.5), 3.0, 0, TAU, 12, W, f * 1.2, true)
				p.draw_line(Vector2(12, 11), Vector2(12, 53), W, f * 1.3, true)
				p.draw_line(Vector2(52, 11), Vector2(52, 53), W, f * 1.3, true)
				for y in [15.0, 19.0]:
					p.draw_line(Vector2(17, y), Vector2(47, y), W, f * 0.8, true)
				return
			var c := Vector2(32, 36)
			var seal := PackedVector2Array()
			for i in 49:
				var a := TAU * i / 48.0
				seal.append(c + Vector2.from_angle(a) * (14.5 + 1.2 * cos(a * 16.0)))
			p.draw_polyline(seal, W, b * 0.8, true)
			p.draw_arc(c, 11.5, 0, TAU, 36, W, f * 0.8, true)
			for s in [-1.0, 1.0]:
				var top := c + Vector2(4.0 * s, 14.0)
				var foot := c + Vector2(9.0 * s, 26.0)
				p.draw_polyline(PackedVector2Array([top, foot, foot + Vector2(-2.5 * s, -2.5), foot + Vector2(-4.0 * s, 1.0), top + Vector2(-4.0 * s, 1.0)]), W, f * 1.3, true)
		"empty": # a free socket: a ring with its four clamps, nothing in it
			if front:
				return
			var c := Vector2(32, 32)
			p.draw_arc(c, 22.0, 0, TAU, 48, W, b * 0.8, true)
			for k in 4:
				var d := Vector2.from_angle(PI * 0.25 + k * PI * 0.5)
				p.draw_line(c + d * 18.0, c + d * 27.0, W, b * 1.4, true)
			for k in 12:
				var a0 := k * TAU / 12.0
				p.draw_arc(c, 12.0, a0, a0 + TAU / 26.0, 4, Color(1, 1, 1, 0.6), f, true)


# ---------------------------------------------------------------- the four faction arcana (FactionPick)

## The faction cards for the choosing screen into their own picture (FactionPick.ARCANA_PATH), in full colour: each
## faction's logo large in a pointed arch under the stars, its numeral, its name, and its trait's symbol. The logo is
## the one the user approved (art/logos/logos_v1_sheet.jpeg), its shapes traced by tools/bake_logos.gd -- --scenes and
## painted here in the card's colours (2026-12-26, the user: "Do the faction cards use our new art for the factions?").
## The scenes drawn by hand before the logos were approved are _arc_scene_v1, kept, not baked.
func _arcana_run() -> void:
	var c := FactionPick.CARD
	var sheet := Image.create(c.x * 2, c.y * 2, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0, 0, 0, 0))
	cinzel = FontVariation.new()
	var ff := FontFile.new()
	ff.load_dynamic_font(ProjectSettings.globalize_path("res://art/fonts/Cinzel.ttf"))
	cinzel.base_font = ff
	cinzel.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
	for f in 4:
		var card: Image = await _render(c.x, c.y, _arc_ground.bind(f))
		var sc: Image = await _render(c.x, c.y, _arc_scene.bind(f))
		_logo_scene(sc, f)
		_keep_inside(sc, _arc_window(-1.5))
		card.blend_rect(sc, Rect2i(Vector2i.ZERO, c), Vector2i.ZERO)
		var fr: Image = await _render(c.x, c.y, _arc_frame.bind(f))
		card.blend_rect(fr, Rect2i(Vector2i.ZERO, c), Vector2i.ZERO)
		var r := FactionPick.card_rect(f)
		sheet.blit_rect(card, Rect2i(Vector2i.ZERO, c), r.position)
		print("ARCANA ", GoodsCard.SUITS[f].name)
	sheet.save_png(FactionPick.ARCANA_PATH)
	print("ARCANA done ", FactionPick.ARCANA_PATH)
	quit()


func _keep_inside(img: Image, shape: PackedVector2Array) -> void:
	for y in img.get_height():
		for x in img.get_width():
			if not Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), shape):
				img.set_pixel(x, y, Color(0, 0, 0, 0))


## The arch window (card texels), grown by g.
func _arc_window(g := 0.0) -> PackedVector2Array:
	var pts := _ogee(30 - g, 258 + g, 338 + g, 132, 62 - g * 1.6)
	pts.append(pts[0])
	return pts


func _arc_cols(f: int) -> Array:
	var m: Color = GoodsCard.SUITS[f].metal
	return [m.lerp(Color.WHITE, 0.12), GoodsCard.SUITS[f].deep, GoodsCard.SUITS[f].accent, m]


func _arc_ground(p: Painter, f: int) -> void:
	var d: Color = _arc_cols(f)[1]
	var top := Color(0.035, 0.035, 0.055).lerp(d, 0.3)
	var foot := Color(0.02, 0.02, 0.035).lerp(d, 0.12)
	var pts := _round_rect(Rect2(4, 4, 280, 472), 16)
	var cols := PackedColorArray()
	for q in pts:
		cols.append(top.lerp(foot, q.y / 480.0))
	p.draw_polygon(pts, cols)
	# the window's sky, a little lighter toward its horizon
	var win := _arc_window(1.0)
	var wc := PackedColorArray()
	for q in win:
		wc.append(Color(0.02, 0.02, 0.04).lerp(d, 0.25 + 0.3 * (q.y - 62.0) / 276.0))
	p.draw_polygon(win, wc)


func _spaced(p: Painter, text: String, cx: float, base: float, fs: int, track: float, col: Color) -> void:
	var w := 0.0
	for ch in text:
		w += cinzel.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + track
	w -= track
	var x := cx - w * 0.5
	for ch in text:
		p.draw_string(cinzel, Vector2(x, base), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		x += cinzel.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + track


## The grander frame: three borders, rosettes in the corners, pillars by the arch, a numeral cartouche, rays over the
## arch, the name plate and the trait's roundel.
func _arc_frame(p: Painter, f: int) -> void:
	var cl: Array = _arc_cols(f)
	var L: Color = cl[0]
	var d: Color = cl[1]
	var a: Color = cl[2]
	var base := Color(0.03, 0.03, 0.05).lerp(d, 0.25)
	p.draw_polyline(_closed(_round_rect(Rect2(7, 7, 274, 466), 13)), L, 3.4, true)
	p.draw_polyline(_closed(_round_rect(Rect2(14, 14, 260, 452), 8)), L, 1.2, true)
	var thin := Color(L, 0.55)
	p.draw_polyline(_closed(_round_rect(Rect2(19, 19, 250, 442), 5)), thin, 1.0, true)
	for y in range(40, 452, 14): # beads down the sides between the borders
		p.draw_circle(Vector2(16.5, y), 0.9, thin, true, -1.0, true)
		p.draw_circle(Vector2(271.5, y), 0.9, thin, true, -1.0, true)
	for q in [Vector2(19, 19), Vector2(269, 19), Vector2(19, 461), Vector2(269, 461)]:
		p.draw_circle(q, 8.5, base, true, -1.0, true)
		_star8(p, q, 9.0, L)
		p.draw_circle(q, 1.8, a, true, -1.0, true)
	# the arch, doubled, and rays fanning over it
	p.draw_polyline(_arc_window(0.0), L, 2.8, true)
	p.draw_polyline(_arc_window(5.0), L, 1.0, true)
	var hub := Vector2(144, 150)
	for i in 23:
		var ang := PI + PI * (i + 0.5) / 23.0
		if absf(ang - PI * 1.5) < 0.22:
			continue
		var dir := Vector2.from_angle(ang)
		var r0 := 0.0
		for t in 60: # out from the hub until clear of the outer arch line
			r0 = 40.0 + t * 2.0
			if not Geometry2D.is_point_in_polygon(hub + dir * r0, _arc_window(8.0)):
				break
		var r1 := r0 + (14.0 if i % 2 == 0 else 8.0)
		var tip := hub + dir * r1
		if tip.x < 26 or tip.x > 262 or tip.y < 26:
			continue
		p.draw_line(hub + dir * r0, tip, Color(L, 0.75), 1.1 if i % 2 == 0 else 0.8, true)
	# pillars beside the arch
	for x in [24.0, 264.0]:
		p.draw_line(Vector2(x, 150), Vector2(x, 336), L, 1.6, true)
		p.draw_line(Vector2(x - 2.5, 150), Vector2(x + 2.5, 150), L, 1.6, true)
		p.draw_line(Vector2(x - 2.5, 336), Vector2(x + 2.5, 336), L, 1.6, true)
		_diamond(p, Vector2(x, 143), 3.2, L)
	# the numeral's cartouche
	var nc := Vector2(144, 38)
	var cart := PackedVector2Array([nc + Vector2(-34, 0), nc + Vector2(-24, -14), nc + Vector2(24, -14), nc + Vector2(34, 0),
		nc + Vector2(24, 14), nc + Vector2(-24, 14), nc + Vector2(-34, 0)])
	p.draw_colored_polygon(cart, Color(d, 0.85))
	p.draw_polyline(cart, L, 1.8, true)
	for s in [-1.0, 1.0]:
		p.draw_line(nc + Vector2(40 * s, 0), nc + Vector2(80 * s, 0), L, 1.0, true)
		_diamond(p, nc + Vector2(84 * s, 0), 2.6, L)
	_spaced(p, ["I", "II", "III", "IV"][f], nc.x, nc.y + 8.5, 22, 1.0, L)
	# the name plate
	var pc := Vector2(144, 368)
	var plate := PackedVector2Array([pc + Vector2(-116, 0), pc + Vector2(-100, -19), pc + Vector2(100, -19), pc + Vector2(116, 0),
		pc + Vector2(100, 19), pc + Vector2(-100, 19), pc + Vector2(-116, 0)])
	p.draw_colored_polygon(plate, Color(d, 0.9))
	p.draw_polyline(plate, L, 2.2, true)
	var inner := PackedVector2Array()
	for q in plate:
		inner.append(pc + (q - pc) * Vector2(0.94, 0.78))
	p.draw_polyline(inner, Color(L, 0.6), 1.0, true)
	_spaced(p, String(GoodsCard.SUITS[f].name).to_upper(), pc.x, pc.y + 9.0, 25, 3.0, L)
	# the trait's roundel
	var tc := Vector2(144, 427)
	for s in [-1.0, 1.0]:
		p.draw_line(tc + Vector2(30 * s, 0), tc + Vector2(100 * s, 0), L, 1.2, true)
		_diamond(p, tc + Vector2(104 * s, 0), 3.0, L)
		_star4(p, tc + Vector2(66 * s, 0), 5.0, L)
	p.draw_circle(tc, 25.0, base, true, -1.0, true)
	p.draw_arc(tc, 25.0, 0, TAU, 48, L, 2.6, true)
	p.draw_arc(tc, 20.5, 0, TAU, 48, Color(L, 0.6), 1.0, true)
	_trait(p, f, tc, 13.0, L, a)
	_diamond(p, Vector2(144, 462), 3.0, L)


## The faction's trait as a symbol (afd3's draft traits, 2026-12-23): Ossuren a card more in the hold, Vael a quarter
## less fuel, Karst cheaper parts and a tougher hull, Nacre demands paying far more.
func _trait(p: Painter, f: int, c: Vector2, s: float, L: Color, a: Color) -> void:
	var w := 2.2
	match f:
		0: # a card carried far (a long dotted path behind it) and a rising chevron: worth more the farther it goes
			for k in 6:
				var t := k / 5.0
				p.draw_circle(c + Vector2(-14 + t * 14.0, 11.0 - t * 9.0 - sin(t * PI) * 4.0), 0.9 + t * 0.6, a, true, -1.0, true)
			p.draw_polyline(_rect_pts(Rect2(c + Vector2(1, -9), Vector2(11, 16)), 0.18), L, w, true)
			p.draw_polyline(PackedVector2Array([c + Vector2(-8, -6), c + Vector2(-3, -12), c + Vector2(2, -6)]), a, w * 1.1, true)
		1: # a fuel vial and a falling chevron
			p.draw_polyline(_join([PackedVector2Array([c + Vector2(-7, -12), c + Vector2(1, -12)]),
				PackedVector2Array([c + Vector2(-1, -12), c + Vector2(-1, -7)]),
				_qb(c + Vector2(-1, -7), c + Vector2(4, -3), c + Vector2(3, 6)), _qb(c + Vector2(3, 6), c + Vector2(-3, 14), c + Vector2(-9, 6)),
				_qb(c + Vector2(-9, 6), c + Vector2(-10, -3), c + Vector2(-5, -7)), PackedVector2Array([c + Vector2(-5, -12)])]), L, w, true)
			for g in [Vector2(-3, 4), Vector2(-6, 7), Vector2(0, 8)]:
				_diamond(p, c + g, 1.8, a)
			p.draw_polyline(PackedVector2Array([c + Vector2(7, 0), c + Vector2(11, 5), c + Vector2(15, 0)]), a, w, true)
			p.draw_polyline(PackedVector2Array([c + Vector2(7, 5), c + Vector2(11, 10), c + Vector2(15, 5)]), a, w, true)
		2: # a shield with a cog in it
			var sh := _join([PackedVector2Array([c + Vector2(-11, -12), c + Vector2(11, -12)]), _qb(c + Vector2(11, -12), c + Vector2(11, 6), c + Vector2(0, 14)),
				_qb(c + Vector2(0, 14), c + Vector2(-11, 6), c + Vector2(-11, -12))])
			p.draw_polyline(sh, L, w, true)
			_cog(p, c + Vector2(0, -1), 6.5, 4.5, 8, a, 1.8)
		3: # a coin rayed: demands pay more
			p.draw_arc(c, 7.5, 0, TAU, 24, a, w, true)
			p.draw_arc(c, 4.0, 0, TAU, 16, a, 1.2, true)
			for k in 8:
				var dir := Vector2.from_angle(k * TAU / 8.0)
				p.draw_line(c + dir * 10.0, c + dir * (14.5 if k % 2 == 0 else 12.5), L, 1.6, true)


const LOGO_BOX := Rect2(37, 96, 214, 236) # the room a logo fills in the arch, card texels: as large as fits, on its floor


## The sky's stars behind the logo.
func _arc_scene(p: Painter, f: int) -> void:
	var L: Color = _arc_cols(f)[0]
	rng.seed = 77 + f
	for i in 40:
		var q := Vector2(rng.randf_range(34, 254), rng.randf_range(66, 250))
		p.draw_circle(q, rng.randf_range(0.5, 1.2), Color(L, rng.randf_range(0.3, 0.8)), true, -1.0, true)


## Lays faction f's traced logo over img in the card's colours, with a little dark round it to clear the stars.
func _logo_scene(img: Image, f: int) -> void:
	var cl: Array = _arc_cols(f)
	var L: Color = cl[0]
	var d: Color = cl[1]
	var a: Color = cl[2]
	var pal: Array = [[L], [L, a.lerp(Color.WHITE, 0.4)], [d.lerp(L, 0.3), L, a], [d.lerp(L, 0.25), Color.WHITE.lerp(L, 0.25)]][f]
	var map := Image.load_from_file(ProjectSettings.globalize_path("res://art/logos/scene_%d.png" % f))
	var w := map.get_width()
	var h := map.get_height()
	var k := minf(LOGO_BOX.size.x / w, LOGO_BOX.size.y / h)
	var pad := ceili(6.0 / k)
	var src := Image.create(w + pad * 2, h + pad * 2, false, Image.FORMAT_RGBAF)
	src.fill(Color(0, 0, 0, 0))
	for y in h:
		for x in w:
			var i := roundi(map.get_pixel(x, y).r * 255.0 / 60.0) - 1
			if i >= 0:
				src.set_pixel(x + pad, y + pad, pal[mini(i, pal.size() - 1)])
	for pass_ in 2: # (the sorted texels' stair steps smoothed out before it is made smaller)
		var hard := src.duplicate() as Image
		for y in range(1, src.get_height() - 1):
			for x in range(1, src.get_width() - 1):
				var sum := hard.get_pixel(x, y) * 4.0
				sum += (hard.get_pixel(x - 1, y) + hard.get_pixel(x + 1, y) + hard.get_pixel(x, y - 1) + hard.get_pixel(x, y + 1)) * 2.0
				sum += hard.get_pixel(x - 1, y - 1) + hard.get_pixel(x + 1, y - 1) + hard.get_pixel(x - 1, y + 1) + hard.get_pixel(x + 1, y + 1)
				src.set_pixel(x, y, sum / 16.0)
	src.resize(roundi(src.get_width() * k), roundi(src.get_height() * k), Image.INTERPOLATE_LANCZOS)
	var soft := src.duplicate() as Image # (the same shape spread: the dark round it)
	soft.resize(maxi(1, src.get_width() / 7), maxi(1, src.get_height() / 7), Image.INTERPOLATE_BILINEAR)
	soft.resize(src.get_width(), src.get_height(), Image.INTERPOLATE_CUBIC)
	var o := Vector2i(roundi(LOGO_BOX.get_center().x - src.get_width() * 0.5), roundi(LOGO_BOX.end.y + 6.0 - src.get_height()))
	for y in src.get_height():
		for x in src.get_width():
			var q := o + Vector2i(x, y)
			if not Rect2i(Vector2i.ZERO, img.get_size()).has_point(q):
				continue
			var c := src.get_pixel(x, y)
			var al := clampf(c.a, 0.0, 1.0)
			var under := img.get_pixelv(q)
			under.a *= 1.0 - clampf(soft.get_pixel(x, y).a * 1.6, 0.0, 1.0)
			if al > 0.004:
				var top := Color(clampf(c.r / al, 0, 1), clampf(c.g / al, 0, 1), clampf(c.b / al, 0, 1), al)
				img.set_pixelv(q, under.blend(top))
			else:
				img.set_pixelv(q, under)


## Retired 2026-12-26: the faction's emblem as a scene drawn by hand, before the logos (card texels; masked afterwards).
func _arc_scene_v1(p: Painter, f: int) -> void:
	var cl: Array = _arc_cols(f)
	var L: Color = cl[0]
	var d: Color = cl[1]
	var a: Color = cl[2]
	rng.seed = 77 + f
	for i in 40: # the sky's stars
		var q := Vector2(rng.randf_range(34, 254), rng.randf_range(66, 250))
		p.draw_circle(q, rng.randf_range(0.5, 1.2), Color(L, rng.randf_range(0.3, 0.8)), true, -1.0, true)
	match f:
		0: # Ossuren: a rib arch over dunes, cradling a rayed star
			var c := Vector2(144, 236)
			for i in 16: # the star's long rays
				var dir := Vector2.from_angle(i * TAU / 16.0)
				p.draw_line(c + dir * 20.0, c + dir * (58.0 if i % 2 == 0 else 38.0), Color(a, 0.55), 1.0, true)
			_star8(p, c, 30.0, a)
			p.draw_circle(c, 4.0, Color(1, 1, 0.9), true, -1.0, true)
			var ac := Vector2(144, 318)
			for r in [122.0, 98.0]:
				p.draw_arc(ac, r, PI, TAU, 64, L, 3.2, true)
				p.draw_arc(ac, r - 5.0, PI + 0.04, TAU - 0.04, 64, Color(L, 0.6), 1.0, true)
			for i in 19: # the ribs' vertebrae
				var ang := PI + PI * (i + 0.5) / 19.0
				var dir := Vector2.from_angle(ang)
				_diamond(p, ac + dir * 110.0, 3.4, L)
				p.draw_line(ac + dir * 102.0, ac + dir * 118.0, Color(L, 0.5), 1.0, true)
			for k in 3: # dunes
				var y0 := 292.0 + k * 16.0
				var pts := PackedVector2Array()
				for x in range(26, 264, 4):
					pts.append(Vector2(x, y0 + sin(x * 0.035 + k * 1.7) * (8.0 - k * 2.0) + sin(x * 0.11 + k) * 1.5))
				var fill := pts.duplicate()
				fill.append(Vector2(262, 344))
				fill.append(Vector2(26, 344))
				p.draw_colored_polygon(fill, Color(d.lerp(L, 0.12 + k * 0.08), 0.92))
				p.draw_polyline(pts, L, 1.8 - k * 0.3, true)
		1: # Vael: a drop holding a crescent moon over ice, the moon's phases round it
			for i in 7:
				var ang := PI + PI * (i + 1) / 8.0
				var q := Vector2(144, 222) + Vector2.from_angle(ang) * 96.0
				p.draw_circle(q, 7.5, L, true, -1.0, true)
				if i != 3:
					p.draw_circle(q + Vector2((float(i) / 6.0 - 0.5) * 2.0 * 11.0, 0), 7.0, Color(0.03, 0.04, 0.09), true, -1.0, true)
			var drop := _join([_qb(Vector2(144, 132), Vector2(150, 160), Vector2(184, 210)),
				_qb(Vector2(184, 210), Vector2(206, 276), Vector2(144, 286)), _qb(Vector2(144, 286), Vector2(82, 276), Vector2(104, 210)),
				_qb(Vector2(104, 210), Vector2(138, 160), Vector2(144, 132))])
			p.draw_colored_polygon(drop, Color(d, 0.85))
			p.draw_polyline(drop, L, 3.2, true)
			var inner := PackedVector2Array()
			for q in drop:
				inner.append(Vector2(144, 240) + (q - Vector2(144, 240)) * 0.86)
			p.draw_polyline(inner, Color(L, 0.5), 1.0, true)
			p.draw_circle(Vector2(144, 240), 22.0, a, true, -1.0, true)
			p.draw_circle(Vector2(154, 233), 19.0, d.lerp(Color.BLACK, 0.3), true, -1.0, true)
			_star4(p, Vector2(128, 210), 5.0, a)
			for k in 4: # the ice: floes in rows
				var y := 300.0 + k * 11.0
				var x := 26.0 - k * 9.0
				while x < 264.0:
					var wdt := rng.randf_range(26, 48)
					var fl := PackedVector2Array([Vector2(x + 3, y), Vector2(x + wdt - 4, y + rng.randf_range(-2, 1)),
						Vector2(x + wdt, y + 9), Vector2(x + 1, y + 9), Vector2(x + 3, y)])
					p.draw_colored_polygon(fl, Color(d.lerp(L, 0.25 + k * 0.08), 0.9))
					p.draw_polyline(fl, Color(L, 0.9), 1.1, true)
					x += wdt + 3.0
		2: # Karst: an anvil before a rising forge sun
			var sc := Vector2(144, 272)
			for i in 25:
				var ang := PI + PI * (i + 0.5) / 25.0
				var dir := Vector2.from_angle(ang)
				p.draw_line(sc + dir * 98.0, sc + dir * (156.0 if i % 2 == 0 else 128.0), L, 1.8 if i % 2 == 0 else 1.0, true)
			var sun := PackedVector2Array([sc + Vector2(-90, 0)])
			for i in 33:
				sun.append(sc + Vector2.from_angle(PI + PI * i / 32.0) * 90.0)
			p.draw_colored_polygon(sun, Color(d.lerp(a, 0.25), 0.95))
			p.draw_arc(sc, 90.0, PI, TAU, 48, L, 2.6, true)
			p.draw_arc(sc, 80.0, PI, TAU, 48, Color(a, 0.6), 1.0, true)
			var ground := PackedVector2Array()
			for x in range(26, 266, 8):
				ground.append(Vector2(x, 272 + rng.randf_range(-6, 4)))
			var gf := ground.duplicate()
			gf.append(Vector2(262, 344))
			gf.append(Vector2(26, 344))
			p.draw_colored_polygon(gf, Color(0.07, 0.05, 0.06))
			p.draw_polyline(ground, L, 1.6, true)
			var k := 2.0
			var o := Vector2(144 - 26 * k, 338 - 56 * k)
			var anvil := PackedVector2Array()
			for q in [Vector2(4, 16), Vector2(48, 16), Vector2(48, 27), Vector2(36, 29), Vector2(34, 40), Vector2(42, 48),
					Vector2(42, 56), Vector2(10, 56), Vector2(10, 48), Vector2(18, 40), Vector2(16, 29), Vector2(4, 27), Vector2(4, 16)]:
				anvil.append(o + q * k)
			p.draw_colored_polygon(anvil, Color(0.13, 0.09, 0.1))
			p.draw_polyline(anvil, L, 3.0, true)
			p.draw_line(o + Vector2(7, 19) * k, o + Vector2(45, 19) * k, a, 2.4, true)
			for i in 9: # sparks
				var q := Vector2(144, 262) + Vector2(rng.randf_range(-80, 80), rng.randf_range(-70, -10))
				_star4(p, q, rng.randf_range(2.5, 5.0), a if i % 2 == 0 else L)
		3: # Nacre: a spiral shell opening among stars and grown fronds
			var chart := [Vector2(52, 104), Vector2(86, 84), Vector2(120, 96), Vector2(196, 92), Vector2(232, 118), Vector2(222, 160)]
			for i in chart.size() - 1:
				if i != 2:
					p.draw_line(chart[i], chart[i + 1], Color(L, 0.6), 0.9, true)
			for q in chart:
				_star4(p, q, 4.0, L)
			var sc := Vector2(138, 208)
			var spiral := PackedVector2Array()
			var n := 140
			for i in n + 1:
				var th := 3.5 * PI * i / n
				var r := 9.2 * exp(0.218 * th)
				var q := sc + Vector2.from_angle(th + 2.2) * r
				spiral.append(q)
			for i in n: # the shell filled between each turn and the one inside it, a quad a step
				var q4 := PackedVector2Array()
				for k in [i, i + 1, i + 1, i]:
					var th: float = 3.5 * PI * k / n
					var in_turn: bool = q4.size() >= 2
					var rr: float = 9.2 * exp(0.218 * (th - TAU)) if th >= TAU else 9.2 * th / TAU
					q4.append(sc + Vector2.from_angle(th + 2.2) * (rr if in_turn else 9.2 * exp(0.218 * th)))
				p.draw_colored_polygon(q4, Color(d, 0.85))
			for i in range(40, n, 7):
				var th := 3.5 * PI * i / n
				var r := 9.2 * exp(0.218 * th)
				var dir := Vector2.from_angle(th + 2.2)
				p.draw_line(sc + dir * r * 0.3, sc + dir * r * 0.97, Color(L, 0.55), 1.1, true)
			p.draw_polyline(spiral, L, 3.2, true)
			var lip := Vector2.from_angle(3.5 * PI + 2.2) # the shell's open lip, outer turn to the one inside
			p.draw_line(sc + lip * 9.2 * exp(0.218 * 3.5 * PI), sc + lip * 9.2 * exp(0.218 * 1.5 * PI), L, 2.4, true)
			p.draw_circle(sc + Vector2(2, 1), 4.5, a, true, -1.0, true)
			for s in [-1.0, 1.0]: # fronds rising from the floor
				for j in 3:
					var x0: float = 144.0 + s * (58.0 + j * 30.0)
					var stem := _qb(Vector2(x0, 340), Vector2(x0 - s * 6, 310), Vector2(x0 + s * 10, 306 + j * 6))
					p.draw_polyline(stem, L, 1.6, true)
					for t in range(2, stem.size() - 1, 2):
						var q: Vector2 = stem[t]
						p.draw_line(q, q + Vector2(-9, -6), Color(L, 0.8), 1.0, true)
						p.draw_line(q, q + Vector2(9, -6), Color(L, 0.8), 1.0, true)
					p.draw_circle(stem[stem.size() - 1], 2.4, a, true, -1.0, true)
			p.draw_line(Vector2(26, 338), Vector2(262, 338), L, 1.4, true)


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out


# ---------------------------------------------------------------- the deck's final three (2026-12-23)
# The user: "Instead of medicine it should be organics, and instead of gold it should be xenon or some other more fun
# exoctic element", and Carmine, Karst's spice, the Ace. Medicine's and Gold's scenes are retired (kept above, not
# baked: not in GoodsCard.SCENES).
const BIO := Color(0.5, 1.0, 0.56)
const PALE := Color(0.9, 1.0, 0.82)
const XE := Color(0.82, 0.68, 1.0) # lilac, kept off Azure's blue-teal and lighter than Nacre's amethyst
const XE_HOT := Color(0.96, 0.92, 1.0)
const CARMINE := Color(0.95, 0.08, 0.16)
const CARMINE_DEEP := Color(0.42, 0.0, 0.05)


## Organics: a seed opening into roots and spirals under a small ringed moon, cells about it like a star chart.
func _organics(p: Painter) -> void:
	_sky_stars(p, 6)
	# the ringed moon
	var mc := Vector2(92, 30)
	p.draw_circle(mc, 11.0, Color(0.03, 0.04, 0.07), true, -1.0, true)
	p.draw_arc(mc, 11.0, 0, TAU, 32, E, 2.0, true)
	p.draw_arc(mc + Vector2(3, -2), 7.0, PI * 0.9, PI * 1.6, 12, PALE, 1.4, true)
	var ring := PackedVector2Array()
	for i in 41:
		var a := TAU * i / 40.0
		ring.append(mc + Vector2(cos(a) * 21.0, sin(a) * 5.0).rotated(-0.25))
	p.draw_polyline(ring, BIO, 1.6, true)
	# cells like a star chart: rings with a nucleus, joined by fine lines
	var cells := [Vector2(22, 34), Vector2(44, 60), Vector2(24, 92), Vector2(150, 28), Vector2(166, 66), Vector2(140, 90)]
	for i in [0, 1, 3, 4]:
		p.draw_line(cells[i], cells[i + 1], Color(E, 0.7), 1.0, true)
	for i in cells.size():
		var r := 5.0 + (i % 3)
		p.draw_arc(cells[i], r, 0, TAU, 18, E, 1.4, true)
		p.draw_circle(cells[i] + Vector2(1, -1), 1.8, BIO, true, -1.0, true)
	# the seed, split open
	var sc := Vector2(92, 120)
	for sx in [-1.0, 1.0]:
		var half := PackedVector2Array()
		for i in 13:
			var t := float(i) / 12.0
			half.append(sc + Vector2(sx * (4.0 + sin(t * PI) * 13.0), -14.0 + t * 30.0))
		p.draw_colored_polygon(half + PackedVector2Array([sc + Vector2(sx * 4.0, 16.0)]), Color(0.04, 0.05, 0.06))
		p.draw_polyline(half, E, 2.2, true)
	# the shoot rising to the moon, and spirals unfurling from it
	var stem := _qb(sc + Vector2(0, 2), sc + Vector2(-8, -36), sc + Vector2(0, -66))
	p.draw_polyline(stem, BIO, 2.4, true)
	for sx in [-1.0, 1.0]:
		for k in 2:
			var o: Vector2 = stem[4 + k * 4]
			var sp := PackedVector2Array()
			for i in 26:
				var th := 2.6 * PI * i / 25.0
				var r := 15.0 * exp(-0.3 * th) - (2.0 if k else 0.0)
				sp.append(o + Vector2(sx * (16.0 - cos(th) * r), -sin(th) * r * 0.9) * (0.9 - k * 0.2))
			p.draw_polyline(sp, BIO if k == 0 else E, 1.8, true)
	_star4(p, sc + Vector2(0, -68), 4.0, PALE)
	# roots spreading down to the foot, branching
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 512
	for k in 7:
		var t := (k - 3.0) / 3.0
		var a := sc + Vector2(t * 6.0, 14.0)
		var b := Vector2(92 + t * 88.0, 226)
		var pts := _qb(a, Vector2(92 + t * 20.0, 190), b)
		p.draw_polyline(pts, E if k % 2 == 0 else BIO, 1.8 - absf(t) * 0.5, true)
		for j in [4, 7]:
			var q: Vector2 = pts[j]
			var tip := q + Vector2((rnd.randf() - 0.5) * 24.0 + t * 10.0, rnd.randf_range(10, 20))
			p.draw_line(q, tip, Color(E, 0.8), 1.0, true)
			p.draw_circle(tip, 1.4, BIO, true, -1.0, true)
	p.draw_line(Vector2(0, 150), Vector2(184, 150), E, 1.4, true)


## Xenon: an atom drawn as a solar system, the grandest of the plain cards after Relics: a lilac nucleus in a burst of
## rays, three tilted orbits with their electrons, a dotted ring, and lilac discharge arcing between two coils below.
func _xenon(p: Painter) -> void:
	_sky_stars(p, 12)
	var c := Vector2(92, 56)
	for i in 32:
		var a := TAU * i / 32.0
		var long := 50.0 if i % 4 == 0 else (40.0 if i % 2 == 0 else 33.0)
		p.draw_line(c + Vector2(cos(a), sin(a)) * 18.0, c + Vector2(cos(a), sin(a)) * long, XE if i % 4 == 0 else E, 1.8 if i % 4 == 0 else 1.1, true)
	for k in 3:
		var rot := -0.5 + k * PI / 3.0
		var orb := PackedVector2Array()
		for i in 49:
			var a := TAU * i / 48.0
			orb.append(c + Vector2(cos(a) * 38.0, sin(a) * 12.0).rotated(rot))
		p.draw_polyline(orb, E, 1.6, true)
		var e: Vector2 = c + Vector2(cos(1.1 + k * 2.2) * 38.0, sin(1.1 + k * 2.2) * 12.0).rotated(rot)
		p.draw_circle(e, 3.6, XE, true, -1.0, true)
		p.draw_circle(e, 1.6, XE_HOT, true, -1.0, true)
	p.draw_circle(c, 13.0, Color(0.05, 0.03, 0.1), true, -1.0, true)
	p.draw_circle(c, 13.0, E, false, 2.2, true)
	p.draw_circle(c, 8.5, XE, true, -1.0, true)
	_star8(p, c, 7.0, XE_HOT)
	for i in 40:
		var a := TAU * i / 40.0
		p.draw_circle(c + Vector2(cos(a), sin(a)) * 56.0, 1.2, E, true, -1.0, true)
	# two coils at the foot and the discharge between them
	for sx in [-1.0, 1.0]:
		var x: float = 92.0 + sx * 70.0
		p.draw_line(Vector2(x, 140), Vector2(x, 226), E, 2.4, true)
		for j in 6:
			var y := 150.0 + j * 9.0
			p.draw_arc(Vector2(x, y), 7.0, PI * (0.0 if sx < 0 else 1.0) - 0.4, PI * (1.0 if sx < 0 else 2.0) + 0.4, 10, XE, 1.6, true)
		p.draw_circle(Vector2(x, 140), 4.0, XE_HOT, true, -1.0, true)
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 54
	for k in 2:
		var bolt := PackedVector2Array([Vector2(26, 140)])
		for i in range(1, 12):
			var t := float(i) / 12.0
			bolt.append(Vector2(lerpf(26, 158, t), 140.0 - sin(t * PI) * (16.0 + k * 10.0) + rnd.randf_range(-5, 5)))
		bolt.append(Vector2(158, 140))
		p.draw_polyline(bolt, XE if k == 0 else Color(XE, 0.6), 1.8 - k * 0.6, true)
	p.draw_line(Vector2(0, 214), Vector2(184, 214), E, 2.0, true)


## Carmine: the summit of the spice suite (after _spice's sun and grains): a crowned black sun in eclipse, its crimson
## corona flaring, the grains rising from the dunes as a storm wound round toward it.
func _carmine(p: Painter) -> void:
	_sky_stars(p, 20)
	var c := Vector2(92, 54)
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 1313
	for i in 40: # the corona: uneven flames of crimson, longer on the long rays
		var a := TAU * i / 40.0
		var long := 22.0 + (18.0 if i % 4 == 0 else 6.0) + rnd.randf_range(0, 8)
		p.draw_line(c + Vector2(cos(a), sin(a)) * 18.0, c + Vector2(cos(a), sin(a)) * long, CARMINE if i % 2 == 0 else E, 2.0 if i % 4 == 0 else 1.2, true)
	p.draw_circle(c, 21.0, CARMINE_DEEP, true, -1.0, true)
	p.draw_circle(c, 21.0, CARMINE, false, 2.6, true)
	p.draw_circle(c, 17.0, Color(0.01, 0.0, 0.01), true, -1.0, true)
	p.draw_arc(c, 17.0, -2.4, -0.7, 16, Color(1.0, 0.6, 0.6), 1.2, true) # the last bright edge
	# the crown over it: five points with stars
	for k in 5:
		var a := -PI * 0.5 + (k - 2) * 0.34
		var base := c + Vector2(cos(a), sin(a)) * 23.0
		var tip := c + Vector2(cos(a), sin(a)) * (38.0 if k == 2 else 33.0)
		p.draw_line(base, tip, E, 2.0, true)
		_star4(p, tip, 3.6 if k == 2 else 2.8, CARMINE)
	for k in 4: # the grade's stars, one more than Azure's
		_star4(p, Vector2(92 + (k - 1.5) * 16.0, 10.0), 5.0, E)
	# the storm: grains wound in two arms from the dunes up round the sun
	for side in [-1.0, 1.0]:
		for i in 34:
			var t := float(i) / 33.0
			var a: float = side * (PI * 0.5 + t * 3.0) + PI * 0.5
			var rr := 86.0 * (1.0 - t * 0.72)
			var q := c + Vector2(cos(a) * rr, sin(a) * rr * 0.62 + (1.0 - t) * 96.0)
			var r := 2.6 * (1.0 - t * 0.5)
			p.draw_circle(q, r, CARMINE if i % 3 else Color(1.0, 0.5, 0.45), true, -1.0, true)
			if i % 2 == 0:
				p.draw_circle(q + Vector2(side * 6.0, 5.0), r * 0.55, CARMINE_DEEP.lerp(CARMINE, 0.5), true, -1.0, true)
	# wind lines in the storm
	for k in 3:
		var pts := PackedVector2Array()
		for i in 17:
			var t := float(i) / 16.0
			pts.append(Vector2(lerpf(4, 180, t), 176.0 - k * 22.0 - sin(t * PI) * (14.0 + k * 6.0)))
		p.draw_polyline(pts, Color(E, 0.55), 1.0, true)
	_dunes(p, E)
	for i in 26:
		var q := Vector2(rnd.randf_range(6, 178), rnd.randf_range(196, 226))
		p.draw_circle(q, 1.4, CARMINE, true, -1.0, true)
