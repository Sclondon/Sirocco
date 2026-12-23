extends SceneTree
## The title, v2 (the coordinator's brief, 2026-12-23, after the user picked the card back and logo): the Gust mark
## above SIROCCO, the lettering redrawn elegant, flared and engraved like the cards' numerals (Cinzel, OFL,
## art/fonts/, used only by bakers), in the cards' old gold. The letters are set from the font, then carved: height
## rises with distance from the edge up to a bevel, so the faces meet in a ridge down each stroke (a V-cut, as the v1
## stone letters, tools/build_title.py), lit low from the upper left, a fine bright rim and a dark outline as on the
## numerals, and a soft dark halo so it reads over any sky.
## Writes art/title_v2/title.png (mark and word) and word.png (the word alone), for review; when approved it is
## copied over assets/ui/title/title.png (v1 kept as art/title_v2/retired_v1_title.png).
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 640x480 --path . -s res://tools/bake_title.gd

const OUT := "res://art/title_v2"
const WORD := "SIROCCO"
const FS := 300 # font size, px
const TRACK := 64 # extra px between letters (wide set, as on the card backs)
const BEVEL := 26.0 # px: the chamfer's width (over half the thickest stroke, so the faces meet in a ridge)
const GOLD := Color(0.95, 0.77, 0.42)
const GOLD_HI := Color(1.0, 0.93, 0.72)
const GOLD_LO := Color(0.36, 0.22, 0.07)
const MARK := "res://art/cards/backs_v1/mark_1.png" # Gust
const MARK_PX := 380 # the mark's height over the word
const GAP := 40 # px between mark and word
const PAD := 40 # px round everything (the halo)
const MARK_OUT := "res://assets/ui/title/mark.png" # (written straight away: the mark is the approved logo)
const ICON_OUT := "res://assets/ui/icon.png" # 512, the mark on a night tile: the web page's icon
const NIGHT := Color(0.035, 0.055, 0.14)

var vp: SubViewport
var painter: Painter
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
	vp.add_child(painter)
	cinzel = FontVariation.new()
	var ff := FontFile.new()
	ff.load_dynamic_font(ProjectSettings.globalize_path("res://art/fonts/Cinzel.ttf"))
	cinzel.base_font = ff
	cinzel.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 820}
	cinzel.spacing_glyph = TRACK
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var w := int(cinzel.get_string_size(WORD, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x) + PAD * 4
	var cap := FS * 0.7 # Cinzel's capitals
	var h := int(cap) + PAD * 2
	vp.size = Vector2i(w, h)
	painter.fn = func(p: Node2D) -> void:
		p.draw_string(cinzel, Vector2(PAD, PAD + cap), WORD, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, Color.WHITE)
	painter.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var mask := vp.get_texture().get_image()
	mask.convert(Image.FORMAT_RGBA8)
	var word := _carve(mask)
	word.save_png(ProjectSettings.globalize_path(OUT + "/word.png"))
	# the mark above, carved and lit the same way
	var m := Image.load_from_file(ProjectSettings.globalize_path(MARK))
	m.resize(MARK_PX, MARK_PX, Image.INTERPOLATE_LANCZOS)
	var mm := Image.create(MARK_PX + PAD * 2, MARK_PX + PAD * 2, false, Image.FORMAT_RGBA8)
	mm.blit_rect(m, Rect2i(0, 0, MARK_PX, MARK_PX), Vector2i(PAD, PAD))
	var mark := _carve(mm)
	mark.save_png(ProjectSettings.globalize_path(MARK_OUT)) # the logo alone: faction screen, loading picture
	_icon(mark).save_png(ProjectSettings.globalize_path(ICON_OUT))
	var full := Image.create(w, mark.get_height() + h - PAD * 2 + GAP, false, Image.FORMAT_RGBA8)
	full.blend_rect(mark, Rect2i(Vector2i.ZERO, mark.get_size()), Vector2i((w - mark.get_width()) / 2, 0))
	full.blend_rect(word, Rect2i(Vector2i.ZERO, word.get_size()), Vector2i(0, mark.get_height() - PAD * 2 + GAP))
	full = full.get_region(full.get_used_rect())
	full.save_png(ProjectSettings.globalize_path(OUT + "/title.png"))
	print("TITLE done ", full.get_size())
	quit()


## Chamfer distance to the nearest pixel where `zero` is true (two passes).
static func _dist(w: int, h: int, zero: PackedByteArray) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(w * h)
	for i in w * h:
		d[i] = 0.0 if zero[i] else 1e6
	for y in h:
		for x in w:
			var i := y * w + x
			var v := d[i]
			if v == 0.0:
				continue
			if x > 0: v = minf(v, d[i - 1] + 1.0)
			if y > 0:
				v = minf(v, d[i - w] + 1.0)
				if x > 0: v = minf(v, d[i - w - 1] + 1.4142)
				if x < w - 1: v = minf(v, d[i - w + 1] + 1.4142)
			d[i] = v
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			var v := d[i]
			if v == 0.0:
				continue
			if x < w - 1: v = minf(v, d[i + 1] + 1.0)
			if y < h - 1:
				v = minf(v, d[i + w] + 1.0)
				if x < w - 1: v = minf(v, d[i + w + 1] + 1.4142)
				if x > 0: v = minf(v, d[i + w - 1] + 1.4142)
			d[i] = v
	return d


## A white-on-clear mask to carved gold with a rim, an outline and a halo.
func _carve(mask: Image) -> Image:
	var w := mask.get_width()
	var h := mask.get_height()
	var a := PackedFloat32Array()
	a.resize(w * h)
	var outside := PackedByteArray()
	outside.resize(w * h)
	var inside := PackedByteArray()
	inside.resize(w * h)
	for y in h:
		for x in w:
			var v := mask.get_pixel(x, y).a
			a[y * w + x] = v
			outside[y * w + x] = 1 if v <= 0.5 else 0
			inside[y * w + x] = 1 if v > 0.5 else 0
	var d := _dist(w, h, outside) # inside: distance to the edge
	var o := _dist(w, h, inside) # outside: distance to the letter
	var light := Vector3(-0.55, -0.6, 0.58).normalized() # from the upper left, low
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var i := y * w + x
			var col := Color(0, 0, 0, 0)
			if a[i] > 0.02:
				var gx := 0.0
				var gy := 0.0
				if x > 0 and x < w - 1:
					gx = (minf(d[i + 1], BEVEL) - minf(d[i - 1], BEVEL)) / (2.0 * BEVEL)
				if y > 0 and y < h - 1:
					gy = (minf(d[i + w], BEVEL) - minf(d[i - w], BEVEL)) / (2.0 * BEVEL)
				var n := Vector3(-gx * 2.6, -gy * 2.6, 1.0).normalized()
				var lit := n.dot(light)
				var c := GOLD_LO.lerp(GOLD, clampf(lit * 1.25, 0.0, 1.0))
				c = c.lerp(GOLD_HI, clampf((lit - 0.72) * 3.5, 0.0, 1.0)) # lit faces flash pale
				c = c.lerp(GOLD_HI, clampf(1.0 - d[i] / 1.6, 0.0, 1.0) * 0.7) # a fine bright rim
				if d[i] >= BEVEL: # flat tops a little darker
					c = c.darkened(0.08)
				col = Color(c, a[i])
			var ink := 0.0
			if a[i] <= 0.98:
				var od := o[i]
				ink = clampf(clampf(3.5 - od, 0.0, 1.0) * 0.95 + clampf(1.0 - od / 40.0, 0.0, 1.0) * 0.72, 0.0, 0.95)
			out.set_pixel(x, y, Color(0.02, 0.02, 0.05, ink).blend(col))
	return out


## The web icon: the carved mark on a rounded night tile with a thin gold line inside its edge.
func _icon(mark: Image) -> Image:
	var n := 512
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rad := 96.0
	for y in n:
		for x in n:
			var q := Vector2(absf(x + 0.5 - n * 0.5), absf(y + 0.5 - n * 0.5)) - Vector2(n * 0.5 - rad, n * 0.5 - rad)
			var sd := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - rad
			var a := clampf(0.5 - sd, 0.0, 1.0)
			var c := NIGHT.lerp(Color(0.012, 0.02, 0.06), float(y) / n)
			var line := clampf(1.5 - absf(sd + 22.0), 0.0, 1.0) * 0.8
			c = c.lerp(GOLD, line)
			img.set_pixel(x, y, Color(c, a))
	var m := mark.duplicate() as Image
	var s := int(n * 0.86)
	m.resize(s, s, Image.INTERPOLATE_LANCZOS)
	img.blend_rect(m, Rect2i(0, 0, s, s), Vector2i((n - s) / 2, (n - s) / 2))
	return img
