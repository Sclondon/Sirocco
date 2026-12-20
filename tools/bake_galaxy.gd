extends SceneTree
## Bakes the galaxy's two textures, once (colour lives in textures and data, not shaders):
##   assets/galaxy/star_glow.png  64 px soft round glow every star is drawn with (tinted by its instance colour)
##   assets/galaxy/haze.png       1024 px top view of the core glow and the coloured haze along the arms,
##                                laid on one flat quad through the disc (Galaxy.RADIUS * 2 across)
## "$G" --headless --path . --audio-driver Dummy -s res://tools/bake_galaxy.gd </dev/null   then   "$G" --headless --path . --import
## The arms come from scripts/galaxy.gd (Galaxy.arm_point), so the haze lies along the stars.

const OUT := "res://assets/galaxy"
const GalaxyScript := preload("res://scripts/galaxy.gd")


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
	var R: float = GalaxyScript.RADIUS
	var px := n / (R * 2.0) # pixels per world unit
	var acc := PackedColorArray()
	acc.resize(n * n)
	acc.fill(Color(0, 0, 0))
	# the core: a yellow-white glow and a wider warm one; a faint violet disc
	for y in n:
		for x in n:
			var r := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / px
			var c := Color(1.0, 0.88, 0.66) * (0.8 * exp(-pow(r / 650.0, 2.0)))
			c += Color(1.0, 0.66, 0.4) * (0.12 * exp(-r / 900.0))
			c += Color(0.32, 0.22, 0.55) * (0.04 * exp(-r / 4700.0))
			acc[y * n + x] = c
	# the arms: overlapping soft puffs of violet and blue, with pink and teal knots
	var rng := RandomNumberGenerator.new()
	rng.seed = GalaxyScript.SEED + 1
	var cols := [Color(0.42, 0.3, 0.95), Color(0.3, 0.45, 1.0), Color(0.62, 0.26, 0.8), Color(1.0, 0.32, 0.6), Color(0.2, 0.7, 0.75)]
	var odds := [0.32, 0.3, 0.2, 0.12, 0.06]
	for i in 2600:
		var p: Vector3 = GalaxyScript.arm_point(rng, 0.7)
		var u := rng.randf()
		var k := 0
		while k < odds.size() - 1 and u > odds[k]:
			u -= odds[k]
			k += 1
		var knot := k >= 3
		var rad := (rng.randf_range(100.0, 210.0) if knot else rng.randf_range(260.0, 620.0)) * px
		var gain := (rng.randf_range(0.035, 0.08) if knot else rng.randf_range(0.012, 0.03)) * (1.0 - 0.5 * p.y / R) * clampf(p.y / 3000.0, 0.35, 1.0) # dimmer near the core, where the arms crowd
		_puff(acc, n, Vector2(p.x * px + n * 0.5, p.z * px + n * 0.5), rad, cols[k] * gain)
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var c := acc[y * n + x]
			# soft roll-off so overlaps never clip hard; and fade to black well before the quad's edge
			var r := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var edge := clampf((1.0 - r) / 0.12, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0 - exp(-c.r), 1.0 - exp(-c.g), 1.0 - exp(-c.b)) * edge)
	img.resize(1024, 1024, Image.INTERPOLATE_CUBIC)
	img.save_png(OUT + "/haze.png")
	print("wrote haze.png")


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
