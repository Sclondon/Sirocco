extends SceneTree
## Bakes the effect textures once (colour lives in textures and data, not shader maths). All are drawn additive,
## so black is see-through. White ones are tinted by the colour in Data (engine rows) or Fx (laser colours).
##   glow       128 px soft round glow (engine halos, bolt heads, sparks)
##   jet        64x256 tight plume, nozzle at the top row (v = 0), tail at the bottom
##   flare      64x256 wide short fan with flicker streaks
##   pulse      64x256 plume of bright knots (shock diamonds), for the throbbing twin pulses
##   ring       128 px glowing ring (ring drives, shield shimmer)
##   flash      128 px star-shaped burst (muzzle and hit flashes, the fold's start)
##   bolt_mine / bolt_theirs  32x256 laser bolts: white-hot core inside the side's colour, head at v = 0
##   wake_tunnel  256x512 tiling colour streaks lining the fold tunnel (u round, v along)
##   wake_ribbon  64x256 tiling ribbon: bright edges, colour cycling along
##   streak     16x128 starlight streak, blue-white
## "$G" --headless --path . --audio-driver Dummy -s res://tools/bake_fx.gd </dev/null   then   "$G" --headless --path . --import

const OUT := "res://assets/fx"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	_glow()
	_plume("jet")
	_plume("flare")
	_plume("pulse")
	_ring()
	_flash()
	_bolt("bolt_mine", Fx.MINE_COL)
	_bolt("bolt_theirs", Fx.THEIRS_COL)
	_wake_tunnel()
	_wake_ribbon()
	_streak()
	quit()


func _save(img: Image, name: String) -> void:
	img.save_png("%s/%s.png" % [OUT, name])
	print("wrote ", name)


func _glow() -> void:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var v := exp(-pow(d / 0.2, 2.0)) + 0.35 * exp(-pow(d / 0.5, 2.0))
			v *= clampf((1.0 - d) / 0.2, 0.0, 1.0)
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	_save(img, "glow")


func _plume(kind: String) -> void:
	var w := 64
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var streak := PackedFloat32Array()
	for i in w:
		streak.append(r.randf())
	for y in h:
		var v := (y + 0.5) / h
		for x in w:
			var u := (x + 0.5) / w * 2.0 - 1.0 # -1..1 across
			var k := 0.0
			match kind:
				"jet":
					var wd := 0.5 * pow(1.0 - v, 0.7) + 0.04
					k = exp(-pow(u / wd, 2.0)) * pow(1.0 - v, 1.6)
					k += 0.5 * exp(-pow(u / (wd * 0.35), 2.0)) * pow(1.0 - v, 3.0)
				"flare":
					var wd := 0.45 + 0.35 * v
					var fl := 0.7 + 0.3 * lerpf(streak[x], streak[(x + 1) % w], 0.5)
					k = exp(-pow(u / wd, 2.0)) * pow(1.0 - v, 2.4) * fl
					k += 0.6 * exp(-pow(u / 0.22, 2.0)) * pow(1.0 - v, 5.0)
				"pulse":
					var knots := pow(0.5 + 0.5 * cos(v * TAU * 4.0), 3.0)
					var wd := 0.22 + 0.12 * cos(v * TAU * 4.0)
					k = exp(-pow(u / maxf(wd, 0.06), 2.0)) * pow(1.0 - v, 1.1) * (0.3 + 0.9 * knots)
			# fade into the nozzle so the top edge never shows a hard line
			k *= smoothstep(0.0, 0.04, v) * 0.5 + 0.5
			k = clampf(k, 0.0, 1.0)
			img.set_pixel(x, y, Color(k, k, k))
	_save(img, kind)


func _ring() -> void:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var v := exp(-pow((d - 0.66) / 0.09, 2.0)) + 0.18 * exp(-pow(d / 0.55, 2.0))
			v *= clampf((1.0 - d) / 0.12, 0.0, 1.0)
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	_save(img, "ring")


func _flash() -> void:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5) / (n * 0.5)
			var d := p.length()
			var a := atan2(p.y, p.x)
			var v := exp(-pow(d / 0.16, 2.0)) + 0.3 * exp(-pow(d / 0.4, 2.0))
			# four long spikes and four short ones between
			var s4 := pow(absf(cos(a * 2.0)), 40.0) * exp(-d / 0.45)
			var s8 := pow(absf(sin(a * 2.0)), 60.0) * exp(-d / 0.2) * 0.6
			v += s4 + s8
			v *= clampf((1.0 - d) / 0.15, 0.0, 1.0)
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	_save(img, "flash")


func _bolt(name: String, col: Color) -> void:
	var w := 32
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var v := (y + 0.5) / h
		# bright head, long fading tail
		var along := smoothstep(0.0, 0.06, v) * pow(1.0 - v, 0.8)
		for x in w:
			var u := (x + 0.5) / w * 2.0 - 1.0
			var core := exp(-pow(u / 0.14, 2.0)) * along
			var halo := exp(-pow(u / 0.5, 2.0)) * along
			var c := col * halo * 0.9 + Color(1, 1, 1) * core
			img.set_pixel(x, y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)))
	_save(img, name)


func _wake_tunnel() -> void:
	var w := 256
	var h := 512
	var acc := PackedColorArray()
	acc.resize(w * h)
	var pal := [Color(0.55, 0.3, 1.0), Color(0.2, 0.85, 1.0), Color(1.0, 0.35, 0.8), Color(1.0, 0.75, 0.35),
		Color(0.75, 0.85, 1.0), Color(0.3, 0.45, 1.0)]
	# a faint base: slow bands of violet and teal round the tunnel
	for y in h:
		for x in w:
			var u := float(x) / w
			var v := float(y) / h
			var b := 0.5 + 0.5 * sin(u * TAU * 3.0 + sin(v * TAU * 2.0) * 1.5)
			acc[y * w + x] = Color(0.12, 0.05, 0.25).lerp(Color(0.02, 0.18, 0.25), b) * 0.8
	var r := RandomNumberGenerator.new()
	r.seed = 17
	# streaks of light running along the tunnel, wrapping both ways so the texture tiles
	for i in 520:
		var cx := r.randf() * w
		var cy := r.randf() * h
		var ln := r.randf_range(30.0, 220.0)
		var wd := r.randf_range(0.6, 2.6)
		var c: Color = pal[r.randi_range(0, pal.size() - 1)] * r.randf_range(0.35, 1.0)
		for dy in int(ln):
			var t := dy / ln
			var k := sin(t * PI)
			var yy := posmod(int(cy) + dy, h)
			for dx in range(-4, 5):
				var xx := posmod(int(cx) + dx, w)
				var f := exp(-pow((dx + cx - floorf(cx)) / wd, 2.0)) * k
				acc[yy * w + xx] += c * f
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var c := acc[y * w + x]
			img.set_pixel(x, y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)))
	_save(img, "wake_tunnel")


func _wake_ribbon() -> void:
	var w := 64
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var pal := [Color(0.25, 0.9, 1.0), Color(0.6, 0.35, 1.0), Color(1.0, 0.45, 0.85), Color(1.0, 0.8, 0.4)]
	for y in h:
		var v := float(y) / h * pal.size()
		var i := int(v) % pal.size()
		var c: Color = (pal[i] as Color).lerp(pal[(i + 1) % pal.size()], smoothstep(0.0, 1.0, v - floorf(v)))
		for x in w:
			var u := (x + 0.5) / w * 2.0 - 1.0
			# bright edges, a soft middle
			var k := 0.25 + 0.75 * pow(absf(u), 6.0)
			k *= clampf((1.0 - absf(u)) / 0.08, 0.0, 1.0)
			var cc := c * k
			img.set_pixel(x, y, Color(minf(cc.r, 1.0), minf(cc.g, 1.0), minf(cc.b, 1.0)))
	_save(img, "wake_ribbon")


func _streak() -> void:
	var w := 16
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var v := (y + 0.5) / h
		var along := sin(v * PI) * (0.4 + 0.6 * (1.0 - v))
		for x in w:
			var u := (x + 0.5) / w * 2.0 - 1.0
			var k := exp(-pow(u / 0.35, 2.0)) * along
			var c := Color(0.75, 0.88, 1.0) * k + Color(1, 1, 1) * exp(-pow(u / 0.12, 2.0)) * along * 0.6
			img.set_pixel(x, y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)))
	_save(img, "streak")
