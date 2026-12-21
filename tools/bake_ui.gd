extends SceneTree
## Bakes the trade screens' skin textures once: for each local skin (desert, glass, iron) a 9-patch frame, a stall
## bay, three button plates (plain, buy, sell), a tiling background pattern and a valance strip for the top of the
## header, into assets/ui/skins/<skin>/. Colour lives in these pictures; the game only stretches them.
##   "$G" --headless --path . -s res://tools/bake_ui.gd   then   "$G" --headless --path . --import

const OUT := "res://assets/ui/skins/"

var nz := FastNoiseLite.new()
var nz2 := FastNoiseLite.new()


func _initialize() -> void:
	nz.seed = 3
	nz.frequency = 0.04
	nz.fractal_octaves = 4
	nz2.seed = 9
	nz2.frequency = 0.15
	for s in ["desert", "glass", "iron"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + s))
		call("_" + s)
		print("SKIN ", s)
	quit()


func _save(img: Image, skin: String, name: String) -> void:
	img.save_png(OUT + skin + "/" + name + ".png")


# ---- painting helpers ----

## Signed distance to a rounded rectangle inset by m from the image edge (negative inside).
func _sdf(x: float, y: float, w: float, h: float, r: float, m := 1.0) -> float:
	var cx := w * 0.5
	var cy := h * 0.5
	var qx := absf(x + 0.5 - cx) - (cx - m - r)
	var qy := absf(y + 0.5 - cy) - (cy - m - r)
	return Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length() + minf(maxf(qx, qy), 0.0) - r


## A plate: a bevelled rim `rim` px wide round a filled middle, lit from the top left.
## fill(x, y) -> Color paints the middle; rim_col(x, y, t) the rim (t 0 outer .. 1 inner).
func _plate(w: int, h: int, r: float, rim: float, fill: Callable, rim_col: Callable) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var d := _sdf(x, y, w, h, r)
			if d > 0.5:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var a := clampf(0.5 - d, 0.0, 1.0)
			var c: Color
			var depth := -d
			if depth < rim:
				var t := depth / rim
				c = rim_col.call(x, y, t)
				var lx := float(x) / w - 0.5
				var ly := float(y) / h - 0.5
				var lit := -(lx + ly) * (1.0 - absf(t * 2.0 - 1.0)) * 0.9
				c = c.lightened(clampf(lit, 0.0, 1.0) * 0.5) if lit > 0 else c.darkened(clampf(-lit, 0.0, 1.0) * 0.5)
				if t > 0.82:
					c = c.darkened(0.35)
			else:
				c = fill.call(x, y)
				var s := clampf(1.0 - (depth - rim) / 10.0, 0.0, 1.0)
				c = c.darkened(s * 0.35)
			c.a *= a
			img.set_pixel(x, y, c)
	return img


func _n(x: float, y: float, amt: float, base: Color) -> Color:
	var v := nz.get_noise_2d(x, y) * amt
	var c := base.lightened(v) if v > 0 else base.darkened(-v)
	c.a = base.a
	return c


func _grain(x: float, y: float, base: Color) -> Color:
	var v := nz.get_noise_2d(x * 0.25, y * 3.0) * 0.6 + sin((x * 0.05 + nz2.get_noise_2d(x, y) * 2.0) * 9.0) * 0.08
	var c := base.lightened(v) if v > 0 else base.darkened(-v)
	c.a = base.a
	return c


func _rivet(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	for y in range(int(cy - r - 1), int(cy + r + 2)):
		for x in range(int(cx - r - 1), int(cx + r + 2)):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy)
			var a := clampf(r - d.length() + 0.5, 0.0, 1.0)
			if a <= 0.0:
				continue
			var lit := clampf(-(d.x + d.y) / (r * 1.4), -1.0, 1.0)
			var rc := c.lightened(lit * 0.6) if lit > 0 else c.darkened(-lit * 0.6)
			var under := img.get_pixel(x, y)
			var out := under.lerp(rc, a)
			out.a = maxf(under.a, a)
			img.set_pixel(x, y, out)


func _stripes(img: Image, rect: Rect2i, a: Color, b: Color, period := 24.0) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var on := fmod(float(x + y) + 1000.0, period) < period * 0.5
			img.set_pixel(x, y, _n(x, y, 0.12, a if on else b))


func _tile(w: int, h: int, f: Callable) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, f.call(x, y))
	return img


## Seamless noise for tiles: sampled on a torus.
func _tn(x: float, y: float, w: float, h: float, n: FastNoiseLite, s := 40.0) -> float:
	var ax := TAU * x / w
	var ay := TAU * y / h
	return n.get_noise_3d(cos(ax) * s, sin(ax) * s + cos(ay) * s, sin(ay) * s)


func _lattice(img: Image, rect: Rect2i, c: Color) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var u := absf(fmod(x + 32.0, 32.0) - 16.0) + absf(fmod(y + 32.0, 32.0) - 16.0)
			if absf(u - 12.0) < 1.2:
				img.set_pixel(x, y, img.get_pixel(x, y).blend(c))


func _caustic(x: float, y: float, base: Color, amt: float) -> Color:
	var v := clampf(1.0 - absf(nz.get_noise_2d(x * 1.2, y * 1.2)) * 5.0, 0.0, 1.0)
	var c := base.lightened(pow(v, 3.0) * amt * 3.0)
	c.a = base.a
	return c


# ---- desert bazaar: carved wood, gold inlay, carpets, a cloth awning ----

func _desert() -> void:
	var wood := Color(0.42, 0.25, 0.13)
	var gold := Color(0.86, 0.66, 0.3)
	var dark := Color(0.16, 0.09, 0.05, 0.95)
	_save(_plate(192, 192, 22, 34,
		func(x, y): return _n(x * 2, y * 2, 0.1, dark),
		func(x, y, t): return gold if absf(t - 0.5) < 0.12 else _grain(x, y, wood)), "desert", "frame")
	var bay := _plate(160, 160, 16, 14,
		func(x, y): return _n(x * 3, y * 3, 0.12, Color(0.22, 0.13, 0.07, 0.96)),
		func(x, y, t): return gold.darkened(0.15) if t < 0.45 else _grain(x, y, wood))
	_lattice(bay, Rect2i(16, 16, 128, 128), Color(0.45, 0.26, 0.12, 0.3))
	_save(bay, "desert", "bay")
	_save(_plate(128, 128, 18, 16, func(x, y): return _grain(x, y, Color(0.5, 0.31, 0.16)),
		func(x, y, t): return _grain(x, y, wood.darkened(0.2))), "desert", "btn")
	_save(_plate(128, 128, 18, 16, func(x, y): return _n(x * 3, y * 3, 0.15, Color(0.86, 0.64, 0.24)),
		func(x, y, t): return _n(x, y, 0.1, Color(0.6, 0.4, 0.13))), "desert", "btn_buy")
	_save(_plate(128, 128, 18, 16, func(x, y): return _grain(x, y, Color(0.58, 0.34, 0.19)),
		func(x, y, t): return _n(x, y, 0.1, Color(0.34, 0.19, 0.09))), "desert", "btn_sell")
	_save(_tile(128, 128, func(x, y):
		var u := absf(fmod(x + 64.0, 64.0) - 32.0) + absf(fmod(y + 64.0, 64.0) - 32.0)
		var c := Color(0.3, 0.1, 0.07)
		if u < 6.0:
			c = Color(0.75, 0.55, 0.25)
		elif u < 14.0:
			c = Color(0.18, 0.2, 0.36)
		elif absf(u - 24.0) < 2.5:
			c = Color(0.7, 0.38, 0.16)
		var v := _tn(x, y, 128, 128, nz) * 0.18
		c = c.lightened(v) if v > 0 else c.darkened(-v)
		return c.darkened(0.5)), "desert", "pattern")
	var val := Image.create(256, 72, false, Image.FORMAT_RGBA8)
	for y in 72:
		for x in 256:
			var ph := fmod(x, 64.0) / 64.0
			var edge := 40.0 + sin(ph * PI) * 16.0
			var c := Color(0, 0, 0, 0)
			if y < edge:
				c = _n(x * 2, y * 2, 0.08, Color(0.92, 0.84, 0.66))
				c = c.darkened(absf(ph - 0.5) * 0.4)
				if y > 8 and y < 16:
					c = _n(x, y, 0.1, Color(0.66, 0.18, 0.12))
				if y > edge - 4.0:
					c = gold
			elif absf(ph - 0.5) < 0.035 and y < edge + 16:
				c = gold.darkened(float(y - edge) / 30.0)
			val.set_pixel(x, y, c)
	_save(val, "desert", "valance")


# ---- glass and water: silver rims, teal glass, pearl beads, caustics ----

func _glass() -> void:
	var silver := Color(0.78, 0.84, 0.88)
	var teal := Color(0.06, 0.26, 0.3, 0.94)
	var frame := _plate(192, 192, 30, 30,
		func(x, y): return _caustic(x, y, teal, 0.12),
		func(x, y, t): return silver.lerp(Color(0.55, 0.85, 0.85), 0.4) if absf(t - 0.5) < 0.18 else _n(x, y, 0.08, silver))
	for p in [Vector2(30, 30), Vector2(162, 30), Vector2(30, 162), Vector2(162, 162)]:
		_rivet(frame, p.x, p.y, 9, Color(0.85, 0.97, 0.96))
	_save(frame, "glass", "frame")
	_save(_plate(160, 160, 22, 12,
		func(x, y): return _caustic(x, y, Color(0.05, 0.2, 0.24, 0.94), 0.16),
		func(x, y, t): return _n(x, y, 0.08, silver.darkened(0.1))), "glass", "bay")
	_save(_plate(128, 128, 40, 14, func(x, y): return _caustic(x, y, Color(0.14, 0.38, 0.42), 0.15),
		func(x, y, t): return _n(x, y, 0.06, silver)), "glass", "btn")
	_save(_plate(128, 128, 40, 14, func(x, y): return _caustic(x, y, Color(0.16, 0.6, 0.62), 0.2),
		func(x, y, t): return _n(x, y, 0.06, silver)), "glass", "btn_buy")
	_save(_plate(128, 128, 40, 14,
		func(x, y): return _n(x * 2, y * 2, 0.08, Color(0.62, 0.66, 0.72)).lerp(Color(0.72, 0.6, 0.72), clampf(_tn(x, y, 128, 128, nz2) * 0.5 + 0.3, 0.0, 1.0)),
		func(x, y, t): return _n(x, y, 0.06, silver.darkened(0.1))), "glass", "btn_sell")
	_save(_tile(128, 128, func(x, y):
		var v := clampf(1.0 - absf(_tn(x, y, 128, 128, nz, 30.0)) * 4.0, 0.0, 1.0)
		return Color(0.03, 0.12, 0.15).lerp(Color(0.14, 0.38, 0.4), pow(v, 3.0))), "glass", "pattern")
	var val := Image.create(256, 72, false, Image.FORMAT_RGBA8)
	for y in 72:
		for x in 256:
			var ph := fmod(x, 64.0) / 64.0
			var arc := 30.0 + sin(ph * PI) * 18.0
			var c := Color(0, 0, 0, 0)
			if y < arc:
				c = _caustic(x, y, Color(0.3, 0.7, 0.72, 0.75), 0.25)
				if y < 6:
					c = silver
			if absf(y - arc) < 3.0:
				c = silver.lightened(0.2 * (1.0 - absf(y - arc) / 3.0))
			val.set_pixel(x, y, c)
	for k in 5:
		_rivet(val, k * 64.0, 30, 7, Color(0.7, 0.95, 0.95))
	_save(val, "glass", "valance")


# ---- black industrial: dark steel, rivets, hazard orange ----

func _iron() -> void:
	var steel := Color(0.2, 0.2, 0.21)
	var orange := Color(0.95, 0.52, 0.1)
	var frame := _plate(192, 192, 8, 32,
		func(x, y): return _n(x * 2, y * 2, 0.14, Color(0.07, 0.07, 0.075, 0.96)),
		func(x, y, t): return _n(x * 2, y * 2, 0.2, steel))
	_stripes(frame, Rect2i(56, 4, 80, 10), Color(0.95, 0.72, 0.1), Color(0.08, 0.08, 0.08), 16.0)
	for p in [Vector2(16, 16), Vector2(176, 16), Vector2(16, 176), Vector2(176, 176)]:
		_rivet(frame, p.x, p.y, 5, Color(0.45, 0.45, 0.46))
	_save(frame, "iron", "frame")
	var bay := _plate(160, 160, 6, 12,
		func(x, y): return _n(x * 2, y * 2, 0.15, Color(0.09, 0.09, 0.095, 0.96)),
		func(x, y, t): return orange.darkened(0.25) if t > 0.55 else _n(x, y, 0.2, steel))
	for p in [Vector2(10, 10), Vector2(150, 10), Vector2(10, 150), Vector2(150, 150)]:
		_rivet(bay, p.x, p.y, 4, Color(0.5, 0.5, 0.5))
	_save(bay, "iron", "bay")
	_save(_plate(128, 128, 8, 14, func(x, y): return _n(x * 3, y * 3, 0.15, Color(0.24, 0.24, 0.25)),
		func(x, y, t): return _n(x, y, 0.15, steel.darkened(0.3))), "iron", "btn")
	_save(_plate(128, 128, 8, 14, func(x, y): return _n(x * 3, y * 3, 0.15, orange),
		func(x, y, t): return _n(x, y, 0.15, steel.darkened(0.2))), "iron", "btn_buy")
	_save(_plate(128, 128, 8, 14, func(x, y): return _n(x * 3, y * 3, 0.15, Color(0.5, 0.28, 0.08)),
		func(x, y, t): return _n(x, y, 0.15, steel.darkened(0.2))), "iron", "btn_sell")
	_save(_tile(128, 128, func(x, y):
		var c := Color(0.08, 0.08, 0.09)
		var cx := fmod(x, 32.0) - 16.0
		var cy := fmod(y, 32.0) - 16.0
		var ok := fmod(floorf(x / 32.0) + floorf(y / 32.0), 2.0) == 0.0
		var dx := Vector2(cx, cy).rotated(PI / 4 if ok else -PI / 4)
		if absf(dx.x) < 9.0 and absf(dx.y) < 2.2:
			c = Color(0.16, 0.16, 0.17).lightened(clampf(-dx.y * 0.08, 0.0, 0.2))
		var v := _tn(x, y, 128, 128, nz) * 0.12
		return c.lightened(v) if v > 0 else c.darkened(-v)), "iron", "pattern")
	var val := Image.create(256, 72, false, Image.FORMAT_RGBA8)
	for y in 72:
		for x in 256:
			var c := Color(0, 0, 0, 0)
			if y < 40:
				var g := fmod(x + y, 12.0) < 2.0 or fmod(x - y + 512.0, 12.0) < 2.0
				c = _n(x, y, 0.2, Color(0.28, 0.28, 0.3)) if g else Color(0.05, 0.05, 0.05, 0.9)
				if y < 5 or x % 64 < 6:
					c = _n(x, y, 0.2, steel.lightened(0.1))
			elif y < 58:
				c = _n(x, y, 0.15, Color(0.95, 0.72, 0.1) if fmod(x + y, 28.0) < 14.0 else Color(0.07, 0.07, 0.07))
			elif y < 62:
				c = steel
			val.set_pixel(x, y, c)
	_save(val, "iron", "valance")
