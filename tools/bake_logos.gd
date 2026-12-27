extends SceneTree
## Bakes the faction logos into assets/ui/logos/logos.png (GoodsCard.logo_tex(): crests at GoodsCard.crest_rect(k),
## figures at figure_rect(k); k 0-3 the factions, GoodsCard.LOGO_EMPEROR the Emperor), then writes the figures into
## the small places that already read emblems: the cards atlas's emblem slots (GoodsCard.emblem_rect /
## emblem_small_rect, k 0-3; the joker's mask stays) and the Emperor's throne.png (THRONE_BIG / THRONE_SMALL).
## tools/bake_cards.gd copies the same figures when it rebakes the atlas.
## The shapes are TRACED from the sheet the user approved (2026-12-23), kept at art/logos/logos_v1_sheet.jpeg (a copy
## of art/concept/logos/logos_v1_gemini.jpeg): each tile's pixels sorted into the sheet's few flat colours, then
## painted again in ours (the coordinator, after a first redraw by formula drifted: "Trace the sheet's shapes ... they
## are the user's approved art"; colours a third of the way from the sheet's toward lighter: Karst maroon-crimson,
## never pink, Vael sapphire, Nacre amethyst, each with a thin lighter edge so it reads on black). The crest is the
## whole tile, its field inside the frame filled near-black; the figure is the tile without its frame (Nacre: the
## shell alone, no constellation), cropped to fill its square. Vael's figure is drawn (tools/logo_art.gd: the drop
## and its crescent, filled), as the sheet has only an outlined drop in a ring of moons.
## Check sheet art/concept/logos/logos_v2_sizes.png (git-ignored): crests at 160, 96, 64, 48 and figures at 48, 32,
## 24, 20, 16 on the cards' dark.
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 640x480 --path . -s res://tools/bake_logos.gd   then   "$G" --headless --path . --import
## With -- --scenes it only writes art/logos/scene_0..3.png for the faction cards (tools/bake_cards.gd --arcana): the traced
## logo without its frame, stars and moons included, each texel its colour's place in PAL (0 nothing, 60 the first, 120 ...).

const Art := preload("res://tools/logo_art.gd")
const SHEET := "res://art/logos/logos_v1_sheet.jpeg"
const TILE_X := [80, 659, 1239, 1819, 2398] # each tile's left edge in the sheet (2986 x 1280), inset from its border
const TILE_Y := 346
const TILE := Vector2i(509, 587)
const BG := [Color(0.07, 0.07, 0.08), Color(0.1, 0.1, 0.11), Color(0.05, 0.05, 0.06)]
const FIELD := Color(0.03, 0.03, 0.045, 0.92)
## Per logo: the sheet's colours [source, ours, lighter edge (a = 0: none)]; the first is the frame's.
const PAL := [
	[[Color(0.84, 0.66, 0.22), Color(0.9, 0.7, 0.24), Color(0, 0, 0, 0)]],
	[[Color(0.17, 0.32, 0.67), Color(0.21, 0.38, 0.79), Color(0.42, 0.58, 0.95)],
		[Color(0.86, 0.88, 0.95), Color(0.88, 0.91, 1.0), Color(0, 0, 0, 0)]],
	[[Color(0.47, 0.07, 0.13), Color(0.55, 0.09, 0.15), Color(0.74, 0.17, 0.23)],
		[Color(0.76, 0.33, 0.37), Color(0.8, 0.23, 0.27), Color(0, 0, 0, 0)],
		[Color(0.97, 0.45, 0.15), Color(1.0, 0.5, 0.17), Color(0, 0, 0, 0)]],
	[[Color(0.45, 0.22, 0.6), Color(0.52, 0.27, 0.71), Color(0.7, 0.48, 0.9)],
		[Color(0.92, 0.9, 0.93), Color(0.95, 0.93, 1.0), Color(0, 0, 0, 0)]],
	[[Color(0.92, 0.89, 0.7), Color(0.95, 0.91, 0.72), Color(0, 0, 0, 0)]],
]
const EDGE := 3 # the lighter edge's width, in sheet pixels

var vp: SubViewport
var painter: Painter
var scenes := false
var crests: Array[Image] = [] # premultiplied RGBAF at the sheet's size, square
var figures: Array[Image] = []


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
	var sheet := Image.load_from_file(ProjectSettings.globalize_path(SHEET))
	sheet.convert(Image.FORMAT_RGB8)
	scenes = "--scenes" in OS.get_cmdline_user_args()
	for k in 4 if scenes else 5:
		_trace(sheet, k)
		print("TRACED ", k)
	if scenes:
		quit()
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/logos"))
	var atlas := Image.create(GoodsCard.LOGO_ATLAS.x, GoodsCard.LOGO_ATLAS.y, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	for k in 5:
		var cr := crest(k, GoodsCard.CREST_PX)
		atlas.blit_rect(cr, Rect2i(Vector2i.ZERO, cr.get_size()), GoodsCard.crest_rect(k).position)
		var fg: Image = figure(k, GoodsCard.FIGURE_PX)
		atlas.blit_rect(fg, Rect2i(Vector2i.ZERO, fg.get_size()), GoodsCard.figure_rect(k).position)
	atlas.save_png(GoodsCard.LOGO_PATH)
	var cards := Image.load_from_file(ProjectSettings.globalize_path(GoodsCard.PATH))
	cards.convert(Image.FORMAT_RGBA8)
	for k in 4:
		for r: Rect2i in [GoodsCard.emblem_rect(k), GoodsCard.emblem_small_rect(k)]:
			cards.fill_rect(r, Color(0, 0, 0, 0))
			cards.blit_rect(figure(k, r.size.x), Rect2i(Vector2i.ZERO, r.size), r.position)
	cards.save_png(ProjectSettings.globalize_path(GoodsCard.PATH))
	var th := Image.create(GoodsCard.THRONE_SIZE.x, GoodsCard.THRONE_SIZE.y, false, Image.FORMAT_RGBA8)
	th.fill(Color(0, 0, 0, 0))
	for r: Rect2i in [GoodsCard.THRONE_BIG, GoodsCard.THRONE_SMALL]:
		th.blit_rect(figure(GoodsCard.LOGO_EMPEROR, r.size.x), Rect2i(Vector2i.ZERO, r.size), r.position)
	th.save_png(ProjectSettings.globalize_path(GoodsCard.THRONE_PATH))
	await _sheet()
	print("LOGOS done")
	quit()


## Sorts tile k into the sheet's colours, finds the frame, and keeps the crest and the figure at the sheet's size.
func _trace(sheet: Image, k: int) -> void:
	var w := TILE.x
	var h := TILE.y
	var img := sheet.get_region(Rect2i(TILE_X[k], TILE_Y, w, h))
	var pal: Array = PAL[k]
	var cls := PackedInt32Array()
	cls.resize(w * h)
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			var best := -1
			var bd := 1e9
			for b: Color in BG:
				var d := _d2(c, b)
				if d < bd:
					bd = d
			for i in pal.size():
				var d := _d2(c, pal[i][0])
				if d < bd:
					bd = d
					best = i
			cls[y * w + x] = best
	# a 3x3 majority pass (the sheet is a JPEG: stray texels at edges)
	var cl2 := cls.duplicate()
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var counts := {}
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var v := cls[(y + dy) * w + x + dx]
					counts[v] = int(counts.get(v, 0)) + 1
			var me := cls[y * w + x]
			if int(counts[me]) <= 2:
				var top := me
				var tn := 0
				for v: int in counts:
					if int(counts[v]) > tn:
						tn = counts[v]
						top = v
				cl2[y * w + x] = top
	cls = cl2
	# connected parts of everything drawn
	var part := PackedInt32Array()
	part.resize(w * h)
	part.fill(-1)
	var sizes: Array[int] = []
	for i in w * h:
		if cls[i] < 0 or part[i] >= 0:
			continue
		var id := sizes.size()
		var n := 0
		var stack: Array[int] = [i]
		part[i] = id
		while not stack.is_empty():
			var j: int = stack.pop_back()
			n += 1
			var jx := j % w
			var jy := j / w
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var qx := jx + o.x
				var qy := jy + o.y
				if qx < 0 or qy < 0 or qx >= w or qy >= h:
					continue
				var q := qy * w + qx
				if cls[q] >= 0 and part[q] < 0:
					part[q] = id
					stack.append(q)
		sizes.append(n)
	# the frame: the first thing met coming down the middle from the top
	var frame := -1
	for y in h:
		if cls[y * w + w / 2] >= 0:
			frame = part[y * w + w / 2]
			break
	# outside: background reached from the tile's border
	var outside := PackedByteArray()
	outside.resize(w * h)
	var st: Array[int] = []
	for x in w:
		st.append(x)
		st.append((h - 1) * w + x)
	for y in h:
		st.append(y * w)
		st.append(y * w + w - 1)
	while not st.is_empty():
		var j: int = st.pop_back()
		if outside[j] == 1 or cls[j] >= 0:
			continue
		outside[j] = 1
		var jx := j % w
		var jy := j / w
		if jx > 0: st.append(j - 1)
		if jx < w - 1: st.append(j + 1)
		if jy > 0: st.append(j - w)
		if jy < h - 1: st.append(j + w)
	# what the figure keeps: all but the frame (Nacre: its largest part, the shell)
	var keep := {}
	var largest := -1
	for id in sizes.size():
		if id == frame or sizes[id] < 12:
			continue
		if largest < 0 or sizes[id] > sizes[largest]:
			largest = id
		keep[id] = true
	if k == 3 and not scenes:
		keep = {largest: true}
	# the colour of each drawn texel, with the lighter edge where it meets the background
	var col := func(i: int) -> Color:
		var e: Color = pal[cls[i]][2]
		if e.a > 0.0:
			var ix := i % w
			var iy := i / w
			for r in range(1, EDGE + 1):
				for o: Vector2i in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r)]:
					var qx := ix + o.x
					var qy := iy + o.y
					if qx >= 0 and qy >= 0 and qx < w and qy < h and cls[qy * w + qx] < 0:
						return e
		return pal[cls[i]][1]
	# bounds: the crest's (everything drawn), the figure's (what it keeps)
	var cb := Rect2i()
	var fb := Rect2i()
	var cf := true
	var ff := true
	for i in w * h:
		if cls[i] < 0:
			continue
		var p := Vector2i(i % w, i / w)
		cb = Rect2i(p, Vector2i.ONE) if cf else cb.expand(p).expand(p + Vector2i.ONE)
		cf = false
		if keep.has(part[i]):
			fb = Rect2i(p, Vector2i.ONE) if ff else fb.expand(p).expand(p + Vector2i.ONE)
			ff = false
	crests.append(_square(w, cb, func(i: int) -> Color:
		if cls[i] >= 0:
			return col.call(i)
		return Color(0, 0, 0, 0) if outside[i] == 1 else FIELD, 0.01))
	# (Karst's anvil stands on the frame's foot, so it is the frame's own part: keep what of the frame lies within the
	# bounds of the rest, the rays, sun and the anvil's light lines)
	var inner := Rect2i()
	var ring_t := 0
	if k == 2: # down to the frame's inner edge at its foot (the ring as thick there as at its top)
		var top := 0
		while cls[top * w + w / 2] < 0:
			top += 1
		var t := 0
		while part[(top + t) * w + w / 2] == frame:
			t += 1
		var bot := h - 1
		while cls[bot * w + w / 2] < 0:
			bot -= 1
		ring_t = t
		inner = Rect2i(0, fb.position.y, w, bot - t - fb.position.y) # (the full width: the horn and the far end)
	# the ring: frame texels within its thickness (8-way steps) of the outside
	var ring_d := PackedInt32Array()
	if k == 2:
		ring_d.resize(w * h)
		ring_d.fill(1 << 20)
		var q: Array[int] = []
		for i in w * h:
			if outside[i] == 1:
				ring_d[i] = 0
				q.append(i)
		var head := 0
		while head < q.size():
			var j: int = q[head]
			head += 1
			if ring_d[j] >= ring_t + 3:
				continue
			var jx := j % w
			var jy := j / w
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var qx: int = jx + dx
					var qy: int = jy + dy
					if qx < 0 or qy < 0 or qx >= w or qy >= h:
						continue
					var n := qy * w + qx
					if part[n] == frame and ring_d[n] > ring_d[j] + 1:
						ring_d[n] = ring_d[j] + 1
						q.append(n)
	var ring := func(i: int) -> bool:
		return ring_d[i] <= ring_t + 3
	var in_fig := func(i: int) -> bool:
		return cls[i] >= 0 and (keep.has(part[i]) or (part[i] == frame and inner.has_point(Vector2i(i % w, i / w)) and not ring.call(i)))
	if k == 2: # the bounds of all it keeps, the anvil included
		var first := true
		for i in w * h:
			if in_fig.call(i):
				var p := Vector2i(i % w, i / w)
				fb = Rect2i(p, Vector2i.ONE) if first else fb.expand(p).expand(p + Vector2i.ONE)
				first = false
	if scenes:
		if k == 2: # (a sliver of the frame's foot is left under the anvil's: up to the foot's full width)
			var wide: Array[int] = []
			for y in 40:
				var n := 0
				for x in fb.size.x:
					n += int(in_fig.call((fb.end.y - 1 - y) * w + fb.position.x + x))
				wide.append(n)
			var y0 := 0
			while wide[y0] < wide.max() * 0.93:
				y0 += 1
			fb.size.y -= y0
		var y1 := fb.size.y * 0.535 # (Ossuren's foot rounded from here down, clear of the bites its frame takes out of the dunes)
		var map := Image.create(fb.size.x, fb.size.y, false, Image.FORMAT_L8)
		for y in fb.size.y:
			for x in fb.size.x:
				var i := (fb.position.y + y) * w + fb.position.x + x
				var cut := k == 0 and Vector2(x / (fb.size.x * 0.5) - 1.0, maxf(y - y1, 0.0) / (fb.size.y - y1)).length() > 1.0
				map.set_pixel(x, y, Color8((cls[i] + 1) * 60, 0, 0) if in_fig.call(i) and not cut else Color(0, 0, 0))
		map.save_png(ProjectSettings.globalize_path("res://art/logos/scene_%d.png" % k))
		return
	# Ossuren: the dunes run into the frame's lower corners; round those off as a clean edge
	var cr := fb.size.x * 0.3
	var lc := Vector2(fb.position.x + cr, fb.end.y - cr)
	var rc := Vector2(fb.end.x - cr, fb.end.y - cr)
	figures.append(_square(w, fb, func(i: int) -> Color:
		if not in_fig.call(i):
			return Color(0, 0, 0, 0)
		if k == 0:
			var p := Vector2(i % w, i / w) + Vector2(0.5, 0.5)
			if (p.x < lc.x and p.y > lc.y and p.distance_to(lc) > cr) or (p.x > rc.x and p.y > rc.y and p.distance_to(rc) > cr):
				return Color(0, 0, 0, 0)
		return col.call(i), 0.04))


## A square premultiplied picture of bounds b (a margin of `pad` of its size round it), texel i of the tile by fn.
func _square(w: int, b: Rect2i, fn: Callable, pad: float) -> Image:
	var side := int(maxf(b.size.x, b.size.y) * (1.0 + pad * 2.0))
	var o := b.get_center() - Vector2i(side, side) / 2
	var img := Image.create(side, side, false, Image.FORMAT_RGBAF)
	img.fill(Color(0, 0, 0, 0))
	for y in side:
		for x in side:
			var p := o + Vector2i(x, y)
			if not b.has_point(p):
				continue
			var c: Color = fn.call(p.y * w + p.x)
			img.set_pixel(x, y, Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a))
	return img


static func _d2(a: Color, b: Color) -> float:
	return (a.r - b.r) * (a.r - b.r) + (a.g - b.g) * (a.g - b.g) + (a.b - b.b) * (a.b - b.b)


## A premultiplied picture filtered down to px, straightened.
static func _down(src: Image, px: int) -> Image:
	var pm := src.duplicate() as Image
	pm.resize(px, px, Image.INTERPOLATE_LANCZOS)
	var res := Image.create(px, px, false, Image.FORMAT_RGBA8)
	for y in px:
		for x in px:
			var c := pm.get_pixel(x, y)
			var a := clampf(c.a, 0.0, 1.0)
			if a > 0.004:
				res.set_pixel(x, y, Color(clampf(c.r / a, 0, 1), clampf(c.g / a, 0, 1), clampf(c.b / a, 0, 1), a))
	return res


func crest(k: int, px: int) -> Image:
	return _down(crests[k], px)


func figure(k: int, px: int) -> Image:
	if k == 1: # Vael: drawn, the drop filled
		return _vael(px)
	return _down(figures[k], px)


## Vael's figure worked out per texel at 4x (crisp round moon and its dark ring): the sapphire drop with a lighter
## edge, a clear ring round the moon, the pale moon with its crescent bite.
func _vael(px: int) -> Image:
	var big := px * 4
	var tip := Vector2(50, 23)
	var cc := Vector2(50, 57)
	var r := 17.0
	var drop := Art._drop(tip, cc, r)
	var moon := cc + Vector2(-1.5, 1.5)
	var mr := r * 0.58
	var bite := moon + Vector2(3.8, -3.4)
	var br := mr * 0.84
	var pal: Array = PAL[1]
	var s := 92.0 / 52.0 # (the drop's bounds, 23..74 high, filling 4..96)
	var o := Vector2(50, 50) - Vector2(50, 48.5) * s
	var img := Image.create(big, big, false, Image.FORMAT_RGBAF)
	img.fill(Color(0, 0, 0, 0))
	var edge := 1.1 # units of the lighter edge
	for y in big:
		for x in big:
			var p := (Vector2(x + 0.5, y + 0.5) * 100.0 / big - o) / s
			if not Geometry2D.is_point_in_polygon(p, drop):
				continue
			var dm := p.distance_to(moon)
			var c: Color
			if dm < mr and p.distance_to(bite) >= br:
				c = pal[1][1]
			elif dm < mr + 2.2:
				continue
			else:
				var dc := p.distance_to(cc)
				var near := (dc > r - edge and dc <= r + 0.01 and p.y > cc.y - r * 0.5) or (p.y < cc.y and Geometry2D.get_closest_point_to_segment(p, tip, drop[1]).distance_to(p) < edge) \
						or (p.y < cc.y and Geometry2D.get_closest_point_to_segment(p, tip, drop[drop.size() - 1]).distance_to(p) < edge)
				c = pal[0][2] if near else pal[0][1]
			img.set_pixel(x, y, c)
	return _down(img, px)


## Logo k's drawn figure (tools/logo_art.gd) at px: the passes at 4x, joined (ink, cut, ink, cut), filtered down.
func _drawn(k: int, px: int) -> Image:
	var big := px * 4
	vp.size = Vector2i(big, big)
	painter.scale = Vector2.ONE * (big / 100.0)
	var acc := PackedFloat32Array()
	acc.resize(big * big * 4)
	for p in Art.PASSES:
		painter.fn = func(ci: CanvasItem) -> void: Art.draw(ci, k, false, p)
		painter.queue_redraw()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		var data := img.get_data()
		for i in big * big:
			var a := data[i * 4 + 3] / 255.0
			if a <= 0.0:
				continue
			if p % 2 == 1:
				for j in 4:
					acc[i * 4 + j] *= 1.0 - a
			else: # (a transparent viewport's colours come out premultiplied)
				for j in 3:
					acc[i * 4 + j] = data[i * 4 + j] / 255.0 + acc[i * 4 + j] * (1.0 - a)
				acc[i * 4 + 3] = a + acc[i * 4 + 3] * (1.0 - a)
	var pm := Image.create_from_data(big, big, false, Image.FORMAT_RGBAF, acc.to_byte_array())
	return _down(pm, px)


## The check sheet: crests at 160, 96, 64, 48 and figures at 48, 32, 24, 20, 16, on the cards' dark.
func _sheet() -> void:
	var crest_sizes := [160, 96, 64, 48]
	var fig_sizes := [48, 32, 24, 20, 16]
	var w := 20 + 40
	for s: int in crest_sizes:
		w += s + 12
	for s: int in fig_sizes:
		w += s + 12
	var sheet := Image.create(w, 5 * 176 + 20, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.035, 0.035, 0.055))
	for k in 5:
		var x := 10
		var y := 10 + k * 176
		for s: int in crest_sizes:
			var im := crest(k, s)
			sheet.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(x, y + (160 - s) / 2))
			x += s + 12
		x += 40
		for s: int in fig_sizes:
			var im: Image = figure(k, s)
			sheet.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(x, y + (160 - s) / 2))
			x += s + 12
	sheet.save_png(ProjectSettings.globalize_path("res://art/concept/logos/logos_v2_sizes.png"))
