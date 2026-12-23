extends SceneTree
## Bakes the galaxy's two textures, once (colour lives in textures and data, not shaders):
##   assets/galaxy/star_glow.png  64 px soft round glow every star is drawn with (tinted by its instance colour)
##   assets/galaxy/haze.png       1024 px top view of the core glow and the coloured haze along the arms,
##                                laid on one flat quad through the disc (Galaxy.HAZE_HALF * 2 across, centred
##                                Galaxy.HAZE_MID toward the Sun from the core)
## "$G" --headless --path . --audio-driver Dummy -s res://tools/bake_galaxy.gd </dev/null   then   "$G" --headless --path . --import
## The arms come from scripts/galaxy.gd (Galaxy.arm_point), so the haze lies along the stars.

const OUT := "res://assets/galaxy"
const GalaxyScript := preload("res://scripts/galaxy.gd")
const ARM_FADE := 17000.0 # light years along an arm's real radius for its haze to fall to a third


func _initialize() -> void:
	_glow()
	_haze()
	quit()


func _glow() -> void:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			# a hot point and a soft skirt, reaching black at the edge
			var v := exp(-pow(d / 0.13, 2.0)) + 0.22 * exp(-pow(d / 0.42, 2.0))
			v *= clampf((1.0 - d) / 0.25, 0.0, 1.0)
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	img.save_png(OUT + "/star_glow.png")
	print("wrote star_glow.png")


func _haze() -> void:
	var n := 1024
	var half: float = GalaxyScript.HAZE_HALF
	var mid: float = GalaxyScript.HAZE_MID
	var px := n / (half * 2.0) # pixels per world unit
	var core := Vector2(n * 0.5, n * 0.5 - mid * px) # the core (map origin) in pixels
	var acc := PackedColorArray()
	acc.resize(n * n)
	acc.fill(Color(0, 0, 0))
	# the core: a yellow-white glow and a wider warm one; a faint violet disc, thinning with the real distance from
	# the centre (the map squeezes the far side)
	var dust := PackedFloat32Array()
	dust.resize(n * n)
	dust.fill(0.0)
	for y in n:
		for x in n:
			var w := Vector2((x + 0.5 - core.x) / px, (y + 0.5 - core.y) / px)
			var r := w.length()
			var real_r := Data.to_core(Vector3(w.x, 0.0, w.y)).length()
			var c := Color(1.0, 0.88, 0.66) * (0.8 * exp(-pow(r / 650.0, 2.0)))
			c += Color(1.0, 0.66, 0.4) * (0.12 * exp(-r / 900.0))
			c += Color(0.32, 0.22, 0.55) * (0.05 * exp(-real_r / 14000.0) * clampf((55000.0 - real_r) / 8000.0, 0.0, 1.0))
			# the inner disc: warm light out of the bulge into violet, so the arms grow out of the middle with no dark
			# moat round it (the coordinator, 2026-12-22, of the view from above: "rings round a detached centre")
			c += Color(0.78, 0.52, 0.55) * (0.42 * exp(-r / 1900.0)) + Color(0.45, 0.35, 0.7) * (0.14 * exp(-r / 3600.0))
			# the bar as one long soft glow (puffs alone drew a square), so the bulge is lens-shaped along it
			var ba := deg_to_rad(GalaxyScript.MW_BAR_ANGLE)
			var bx := w.dot(Vector2(-sin(ba), cos(ba)))
			var by := w.dot(Vector2(cos(ba), sin(ba)))
			c += Color(1.0, 0.8, 0.55) * (0.35 * exp(-pow(bx / 1100.0, 2.0) - pow(by / 420.0, 2.0)))
			acc[y * n + x] = c
	# the bar: a warm glow along it
	for i in 500:
		var a: Dictionary = GalaxyScript.arm_sample(rng0(), 0.6, true)
		var q: Vector2 = a["p"]
		_puff(acc, n, core + q * px, rng0().randf_range(180.0, 320.0) * px, Color(1.0, 0.75, 0.45) * 0.007)
	# the arms: overlapping soft puffs of violet and blue, with pink and teal knots
	var rng := RandomNumberGenerator.new()
	rng.seed = GalaxyScript.SEED + 1
	var cols := [Color(0.42, 0.3, 0.95), Color(0.3, 0.45, 1.0), Color(0.62, 0.26, 0.8), Color(1.0, 0.32, 0.6), Color(0.2, 0.7, 0.75)]
	var odds := [0.32, 0.3, 0.2, 0.12, 0.06]
	for i in 3600:
		var p: Vector3 = GalaxyScript.arm_point(rng, 0.7)
		var R := half * 1.6
		var u := rng.randf()
		var k := 0
		while k < odds.size() - 1 and u > odds[k]:
			u -= odds[k]
			k += 1
		var knot := k >= 3
		var rad := (rng.randf_range(90.0, 180.0) if knot else rng.randf_range(170.0, 400.0)) * px
		# brightest where the arms leave the bar, fading along them toward the rim (a ragged outer edge, and the far
		# wraps of the arms faint, so from above they read as a spiral, not rings)
		var gain := (rng.randf_range(0.06, 0.12) if knot else rng.randf_range(0.03, 0.062)) * exp(-maxf(GalaxyScript._s_real_r - 14000.0, 0.0) / ARM_FADE)
		_puff(acc, n, core + Vector2(p.x, p.z) * px, rad, cols[k] * gain)
	# dust lanes: dark streaks along the arms' inner edges, taken out of the haze
	for i in 3500:
		var a: Dictionary = GalaxyScript.arm_sample(rng, 0.25)
		if absf(float(a["off"])) > 1.2:
			continue
		var q: Vector2 = a["p"]
		# moved to the inner edge: across, toward the core, by about half the arm's width
		var to_core := -q.normalized()
		var at := q + to_core * rng.randf_range(30.0, 90.0)
		# soft streaks, not dots: wider and fainter (small ones drew dotted chains from above)
		_dust(dust, n, core + at * px, rng.randf_range(60.0, 130.0) * px, rng.randf_range(0.03, 0.06))
	_blur(dust, n, 5)
	_blur(dust, n, 5)
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var c := acc[y * n + x] * (1.0 - clampf(dust[y * n + x], 0.0, 0.85))
			# soft roll-off so overlaps never clip hard; and fade to black well before the quad's edge
			var r := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var edge := clampf((1.0 - r) / 0.12, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0 - exp(-c.r), 1.0 - exp(-c.g), 1.0 - exp(-c.b)) * edge)
	img.resize(1024, 1024, Image.INTERPOLATE_CUBIC)
	img.save_png(OUT + "/haze.png")
	print("wrote haze.png")


var _r0: RandomNumberGenerator
func rng0() -> RandomNumberGenerator:
	if _r0 == null:
		_r0 = RandomNumberGenerator.new()
		_r0.seed = 77
	return _r0


func _dust(dust: PackedFloat32Array, n: int, at: Vector2, rad: float, k: float) -> void:
	var x0 := maxi(0, int(at.x - rad * 2.0))
	var x1 := mini(n - 1, int(at.x + rad * 2.0))
	var y0 := maxi(0, int(at.y - rad * 2.0))
	var y1 := mini(n - 1, int(at.y + rad * 2.0))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d2 := (Vector2(x + 0.5, y + 0.5) - at).length_squared() / (rad * rad)
			if d2 < 4.0:
				dust[y * n + x] += k * exp(-d2 * 1.5)


func _puff(acc: PackedColorArray, n: int, at: Vector2, rad: float, c: Color) -> void:
	var x0 := maxi(0, int(at.x - rad * 2.0))
	var x1 := mini(n - 1, int(at.x + rad * 2.0))
	var y0 := maxi(0, int(at.y - rad * 2.0))
	var y1 := mini(n - 1, int(at.y + rad * 2.0))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d2 := (Vector2(x + 0.5, y + 0.5) - at).length_squared() / (rad * rad)
			if d2 < 4.0:
				acc[y * n + x] += c * exp(-d2 * 1.5)


## Box blur in place, both ways (the dust lanes as soft streaks, not a chain of dots).
func _blur(buf: PackedFloat32Array, n: int, rad: int) -> void:
	var tmp := PackedFloat32Array()
	tmp.resize(n * n)
	var k := 1.0 / float(rad * 2 + 1)
	for y in n:
		for x in n:
			var s := 0.0
			for d in range(-rad, rad + 1):
				s += buf[y * n + clampi(x + d, 0, n - 1)]
			tmp[y * n + x] = s * k
	for y in n:
		for x in n:
			var s := 0.0
			for d in range(-rad, rad + 1):
				s += tmp[clampi(y + d, 0, n - 1) * n + x]
			buf[y * n + x] = s * k
