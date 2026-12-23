extends SceneTree
## RETIRED (2026-12-23): throne.png now holds the Emperor's logo figure, written by tools/bake_logos.gd. Kept for the
## record; running it would put the old sun crown back.
## The Emperor's emblem (the user, 2026-12-23: "Sol should have its own territory as the emperor"): the throne is a
## fifth holder on the map, not a side you play and not a card suit, so it has no cards, only this mark, in the
## family of the four faction emblems (tools/bake_cards.gd `_emblem` bold, `_seal` engraved). A rayed sun crown: a
## sun on a circlet, its rays standing up as the crown's points. One colour, white-gold; apart from Ossuren's arch
## over a star and Karst's anvil. Writes assets/ui/cards/throne.png (GoodsCard.throne_tex(): the engraved one at
## THRONE_BIG, the bold one at THRONE_SMALL, the same sizes as the faction emblems in the cards atlas) and
## art/cards/throne_512.png (both at 256, for checking and for anything that wants it large).
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 640x480 --path . -s res://tools/bake_throne.gd

const WG := Color(1.0, 0.92, 0.7) # white-gold
const INK := Color(0.02, 0.025, 0.05)

var vp: SubViewport
var painter: Painter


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
	var big: Image = await _render(GoodsCard.THRONE_BIG.size, 52.0, engraved)
	var small: Image = await _render(GoodsCard.THRONE_SMALL.size, 64.0, bold)
	var out := Image.create(GoodsCard.THRONE_SIZE.x, GoodsCard.THRONE_SIZE.y, false, Image.FORMAT_RGBA8)
	out.blit_rect(big, Rect2i(Vector2i.ZERO, big.get_size()), GoodsCard.THRONE_BIG.position)
	out.blit_rect(small, Rect2i(Vector2i.ZERO, small.get_size()), GoodsCard.THRONE_SMALL.position)
	out.save_png(GoodsCard.THRONE_PATH)
	var sheet := Image.create(512, 256, false, Image.FORMAT_RGBA8)
	var b2: Image = await _render(Vector2i(256, 256), 52.0, engraved)
	var s2: Image = await _render(Vector2i(256, 256), 64.0, bold)
	sheet.blit_rect(b2, Rect2i(0, 0, 256, 256), Vector2i(0, 0))
	sheet.blit_rect(s2, Rect2i(0, 0, 256, 256), Vector2i(256, 0))
	sheet.save_png(ProjectSettings.globalize_path("res://art/cards/throne_512.png"))
	print("THRONE done")
	quit()


## Draws fn in a box `units` across into an image of size sz (at 4x, filtered down).
func _render(sz: Vector2i, units: float, fn: Callable) -> Image:
	vp.size = sz * 4
	painter.scale = Vector2.ONE * (sz.x * 4.0 / units)
	painter.fn = fn
	painter.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(sz.x, sz.y, Image.INTERPOLATE_LANCZOS)
	return img


static func _ray(c: Vector2, a: float, r0: float, r1: float, w: float) -> PackedVector2Array:
	var d := Vector2(cos(a), sin(a))
	var n := Vector2(-d.y, d.x)
	return PackedVector2Array([c + d * r0 + n * w, c + d * r1, c + d * r0 - n * w])


## Bold, for 12-24 px (64 units): seven wedge rays standing up from a sun that sits on a heavy circlet.
static func bold(p: Node2D) -> void:
	var c := Vector2(32, 39)
	for pass_ink in [true, false]:
		var col := INK if pass_ink else WG
		var grow := 1.6 if pass_ink else 0.0
		for i in 7:
			var a := PI + PI * (i + 0.5) / 7.0
			var long := (27.0 if i % 2 == 1 else 22.0) if i != 3 else 31.0
			var ray := _ray(c, a, 13.0, long + grow, 3.9 + grow)
			p.draw_colored_polygon(ray, col)
		p.draw_circle(c, 10.0 + grow, col, true, -1.0, false)
		# the circlet: a band under the sun, its ends turned up
		var band := PackedVector2Array([Vector2(7, 49), Vector2(57, 49), Vector2(55, 57), Vector2(9, 57)])
		if pass_ink:
			band = PackedVector2Array([Vector2(5.4, 47.4), Vector2(58.6, 47.4), Vector2(56.4, 58.6), Vector2(7.6, 58.6)])
		p.draw_colored_polygon(band, col)
	p.draw_line(Vector2(9, 47.2), Vector2(55, 47.2), INK, 1.6, false) # the band parted from the sun
	for x in [18.0, 32.0, 46.0]: # three set stones, cut out
		p.draw_circle(Vector2(x, 53), 1.7, INK, true, -1.0, false)


## Engraved, for the 40-unit roundels and pages (52 units): a ringed sun, eleven rays long and short, a circlet of two
## lines with stones between, a four-pointed star cut in the sun.
static func engraved(p: Node2D) -> void:
	var c := Vector2(26, 30)
	for i in 11:
		var a := PI + PI * (i + 0.5) / 11.0 - 0.02
		var long := 24.0 if i % 2 == 0 else 18.0
		if i == 5:
			long = 27.0
		p.draw_colored_polygon(_ray(c, a, 10.5, long, 2.2 if i % 2 == 0 else 1.5), WG)
	for i in 10: # fine rays between
		var a := PI + PI * (i + 1.0) / 11.0 - 0.02
		var d := Vector2(cos(a), sin(a))
		p.draw_line(c + d * 11.0, c + d * 15.0, WG, 0.8, false)
	p.draw_circle(c, 7.8, WG, true, -1.0, false)
	p.draw_arc(c, 9.6, 0.0, TAU, 40, WG, 1.0, false)
	var st := PackedVector2Array()
	for i in 8:
		var a := -PI * 0.5 + TAU * i / 8.0
		st.append(c + Vector2(cos(a), sin(a)) * (4.6 if i % 2 == 0 else 1.5))
	p.draw_colored_polygon(st, INK)
	p.draw_line(Vector2(5, 40.5), Vector2(47, 40.5), WG, 2.0, false)
	p.draw_line(Vector2(7, 47.5), Vector2(45, 47.5), WG, 1.4, false)
	p.draw_line(Vector2(5, 40.5), Vector2(7, 47.5), WG, 1.4, false)
	p.draw_line(Vector2(47, 40.5), Vector2(45, 47.5), WG, 1.4, false)
	for i in 5:
		var x := 12.0 + i * 7.0
		if i % 2 == 0:
			var dm := PackedVector2Array([Vector2(x, 41.9), Vector2(x + 1.9, 44.0), Vector2(x, 46.1), Vector2(x - 1.9, 44.0)])
			p.draw_colored_polygon(dm, WG)
		else:
			p.draw_circle(Vector2(x, 44.0), 1.1, WG, true, -1.0, false)
