extends SceneTree
## Bakes the destinations' textures once (colour lives in textures, not shaders), into assets/fx/ so they are drawn
## with Fx's two shared additive setups (card_mat flat, sprite_mat billboard) and the galaxy's star shader:
##   bh_disc.png    512  the accretion disc seen from above: white-hot inside, orange, deep red at the edge, streaked
##   bh_lens.png    512  the black hole's billboard: the photon ring hugging the shadow and the far side of the disc
##                       bent up over the top and under the bottom (the Interstellar look), glow round it
##   beam.png       128x512  a pulsar beam: v along (0 at the star), u across
##   neb_puff.png   256  a soft wispy cloud puff, grey (tinted per puff)
##   comet_tail.png 128x512  a comet's tails: v along (0 at the head): a straight blue ion tail and a broad
##                       curved pale dust tail
##   cats_eye.png   512  a dying star's shells: a bright teal inner shell, pink-red outer rings and filaments
## "$G" --headless --path . --audio-driver Dummy -s res://tools/bake_wonders.gd </dev/null   then   --import
## All Claude's picks (2026-12-21).

const OUT := "res://assets/fx/"


func _initialize() -> void:
	_disc()
	_lens()
	_beam()
	_puff()
	_tail()
	_cats_eye()
	quit()


func _save(img: Image, name: String) -> void:
	img.save_png(OUT + name)
	print("wrote ", name)


# smooth value noise in 2D (repeats every 256)
func _h(x: int, y: int) -> float:
	var n := (x & 255) * 374761393 + (y & 255) * 668265263
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


func _vn(p: Vector2) -> float:
	var i := Vector2i(floori(p.x), floori(p.y))
	var f := p - Vector2(i)
	var u := f * f * (Vector2(3, 3) - f * 2.0)
	var a := _h(i.x, i.y)
	var b := _h(i.x + 1, i.y)
	var c := _h(i.x, i.y + 1)
	var d := _h(i.x + 1, i.y + 1)
	return lerpf(lerpf(a, b, u.x), lerpf(c, d, u.x), u.y)


func _fbm(p: Vector2, oct := 4) -> float:
	var v := 0.0
	var amp := 0.5
	for k in oct:
		v += _vn(p) * amp
		p = p * 2.03 + Vector2(17.1, 9.3)
		amp *= 0.5
	return v


func _heat(t: float) -> Color:
	# 0 hottest (white) .. 1 coolest (deep red)
	if t < 0.3:
		return Color(1.0, 0.96, 0.86).lerp(Color(1.0, 0.78, 0.45), t / 0.3)
	if t < 0.7:
		return Color(1.0, 0.78, 0.45).lerp(Color(1.0, 0.45, 0.14), (t - 0.3) / 0.4)
	return Color(1.0, 0.45, 0.14).lerp(Color(0.55, 0.1, 0.04), (t - 0.7) / 0.3)


func _disc() -> void:
	var n := 512
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5) / (n * 0.5)
			var r := p.length()
			var a := atan2(p.y, p.x)
			var inner := smoothstep(0.22, 0.27, r)
			var outer := 1.0 - smoothstep(0.62, 1.0, r)
			var fall := pow(0.25 / maxf(r, 0.25), 1.6)
			# streaks wound into a spiral, as gas spirals in
			var tw := a + log(maxf(r, 0.05)) * 2.5 # wound into a spiral; read round a circle, so no seam
			var s := _fbm(Vector2(cos(tw), sin(tw)) * 3.0 + Vector2(r * 28.0, r * 9.0), 4)
			var streak := 0.55 + 0.9 * s
			var v := inner * outer * fall * streak
			var c := _heat(clampf((r - 0.24) / 0.7, 0.0, 1.0)) * v * 1.3
			img.set_pixel(x, y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)))
	_save(img, "bh_disc.png")


func _lens() -> void:
	var n := 512
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var shadow := 0.28
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5 - n * 0.5, n * 0.5 - (y + 0.5)) / (n * 0.5) # y up
			var r := p.length()
			var c := Color(0, 0, 0)
			# the photon ring: a thin bright circle just outside the shadow
			c += Color(1.0, 0.9, 0.72) * exp(-pow((r - shadow * 1.05) / 0.012, 2.0)) * 1.2
			# the far side of the disc, bent up over the top (broad) and under the bottom (thin)
			var up := clampf(p.y / maxf(r, 0.001), -1.0, 1.0)
			var top := maxf(up, 0.0)
			var band := smoothstep(shadow, shadow * 1.12, r) * (1.0 - smoothstep(shadow * 1.25, shadow * 2.1, r))
			var s := 0.6 + 0.8 * _fbm(p / maxf(r, 0.001) * 3.0 + Vector2(r * 25.0, 0.0), 3)
			c += _heat(clampf((r - shadow) / 0.35, 0.0, 1.0)) * band * pow(top, 0.7) * s * 0.9
			var bot := maxf(-up, 0.0)
			var band2 := smoothstep(shadow, shadow * 1.06, r) * (1.0 - smoothstep(shadow * 1.1, shadow * 1.45, r))
			c += _heat(0.4) * band2 * pow(bot, 1.2) * 0.45 * s
			# a soft warm glow outside it all
			c += Color(1.0, 0.6, 0.3) * 0.12 * exp(-pow(maxf(r - shadow, 0.0) / 0.35, 2.0)) * smoothstep(shadow * 0.98, shadow * 1.05, r)
			c *= clampf((1.0 - r) / 0.15, 0.0, 1.0)
			img.set_pixel(x, y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)))
	_save(img, "bh_lens.png")


func _beam() -> void:
	var w := 128
	var h := 512
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var u := (x + 0.5) / w * 2.0 - 1.0
			var v := (y + 0.5) / h
			var along := pow(1.0 - v, 1.4) * smoothstep(0.0, 0.03, v)
			var core := exp(-pow(u / 0.07, 2.0))
			var soft := 0.35 * exp(-pow(u / 0.35, 2.0))
			var c := (Color(0.95, 0.98, 1.0) * core + Color(0.45, 0.65, 1.0) * soft) * along
			img.set_pixel(x, y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)))
	_save(img, "beam.png")


func _puff() -> void:
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5) / (n * 0.5)
			var r := p.length()
			var wisp := _fbm(p * 3.0 + Vector2(40, 40), 5)
			var body := exp(-pow(r / 0.55, 2.0))
			var v := body * clampf(0.2 + 1.4 * (wisp - 0.3), 0.0, 1.3) * clampf((1.0 - r) / 0.2, 0.0, 1.0)
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	_save(img, "neb_puff.png")


func _tail() -> void:
	var w := 128
	var h := 512
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var u := (x + 0.5) / w * 2.0 - 1.0
			var v := (y + 0.5) / h
			var start := smoothstep(0.0, 0.02, v)
			# the ion tail: narrow, straight, blue
			var ion := exp(-pow(u / (0.03 + 0.08 * v), 2.0)) * pow(1.0 - v, 1.1) * (0.8 + 0.4 * _fbm(Vector2(u * 6.0, v * 20.0), 3))
			# the dust tail: broad, bowed to one side, pale yellow
			var cx := 0.35 * v * v
			var dust := exp(-pow((u - cx) / (0.06 + 0.32 * v), 2.0)) * pow(1.0 - v, 1.5) * 1.3
			var c := Color(0.45, 0.72, 1.0) * ion + Color(1.0, 0.9, 0.7) * dust
			c *= start
			c *= clampf((1.0 - absf(u)) / 0.15, 0.0, 1.0)
			img.set_pixel(x, y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)))
	_save(img, "comet_tail.png")


func _cats_eye() -> void:
	var n := 512
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5) / (n * 0.5)
			var r := p.length()
			var c := Color(0, 0, 0)
			# the bright inner shell, an ellipse turned a little, edged brighter
			var q := p.rotated(0.5) * Vector2(1.0, 1.6)
			var rq := q.length()
			var fil := 0.6 + 0.8 * _fbm(p * 9.0, 4)
			c += Color(0.35, 0.95, 0.8) * (exp(-pow((rq - 0.26) / 0.05, 2.0)) * 0.9 + 0.25 * (1.0 - smoothstep(0.0, 0.26, rq))) * fil
			# a second crossed shell
			var q2 := p.rotated(-0.6) * Vector2(1.0, 1.4)
			c += Color(0.5, 0.85, 1.0) * exp(-pow((q2.length() - 0.3) / 0.04, 2.0)) * 0.5 * fil
			# pink-red outer rings, broken up
			for k in 3:
				var rr := 0.48 + 0.13 * k
				c += Color(1.0, 0.35, 0.45) * exp(-pow((r - rr) / 0.025, 2.0)) * 0.5 * clampf(_fbm(p * 5.0 + Vector2(k * 13, 0), 4) * 2.2 - 0.55, 0.0, 1.5)
			c += Color(1.0, 0.4, 0.5) * 0.08 * exp(-pow(r / 0.6, 2.0)) * fil
			c *= clampf((1.0 - r) / 0.12, 0.0, 1.0)
			img.set_pixel(x, y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)))
	_save(img, "cats_eye.png")
