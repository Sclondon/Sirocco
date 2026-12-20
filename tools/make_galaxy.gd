extends SceneTree
## RETIRED (2026-12-20): the galaxy is now single stars (scripts/galaxy.gd, textures by tools/bake_galaxy.gd).
## Kept with the pictures it made, unused.
## Bakes the galaxy under the play plane into textures, once (colour lives in textures, not shaders).
## "$G" --headless --path . --audio-driver Dummy -s res://tools/make_galaxy.gd
## Writes assets/galaxy/galaxy.png (the spiral, seen from above, black = nothing: drawn additively) and
## assets/galaxy/galaxy_stars.png (a tiling layer of faint stars drawn nearer, for parallax).
## Then run `--headless --import` so Godot picks up the new pictures.

const SIZE := 2048
const STARS_SIZE := 1024
const OUT := "res://assets/galaxy"

# the game's warm palette: cream core, amber arms, rust dust
const CORE := Color(1.0, 0.86, 0.62)
const ARM := Color(0.95, 0.58, 0.26)
const OUTER := Color(0.62, 0.3, 0.16)
const KNOT := Color(1.0, 0.78, 0.55)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_galaxy()
	_stars()
	quit()


func _galaxy() -> void:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var warp := FastNoiseLite.new()
	warp.seed = 11
	warp.frequency = 0.0025
	warp.fractal_octaves = 3
	var dust := FastNoiseLite.new()
	dust.seed = 23
	dust.frequency = 0.012
	dust.fractal_octaves = 5
	var arms := 2.0
	var b := tan(deg_to_rad(24.0)) # spiral pitch
	var h := SIZE / 2.0
	for y in SIZE:
		for x in SIZE:
			var dx := (x - h) / h
			var dy := (y - h) / h
			var r := sqrt(dx * dx + dy * dy)
			if r > 1.0:
				continue
			var phi := atan2(dy, dx)
			var w := warp.get_noise_2d(x, y)
			# log spiral: along an arm, phi - ln(r)/b is constant
			var phase := phi - log(maxf(r, 0.02)) / b + w * 0.55
			var arm := pow(0.5 + 0.5 * cos(arms * phase), 3.0)
			var lane := pow(0.5 + 0.5 * cos(arms * (phase + 0.45)), 6.0) # dust lane on the inner edge
			var disc := exp(-r / 0.34)
			var core := exp(-pow(r / 0.07, 2.0))
			var bulge := exp(-pow(r / 0.18, 2.0))
			var n := 0.5 + 0.5 * dust.get_noise_2d(x, y)
			var edge := clampf((1.0 - r) / 0.25, 0.0, 1.0) # dark well before the quad's edge
			var arm_light := disc * (0.18 + 0.95 * arm * (0.55 + 0.75 * n)) * (1.0 - 0.6 * lane * smoothstep(0.08, 0.3, r))
			var c := ARM.lerp(OUTER, smoothstep(0.15, 0.7, r)) * arm_light
			c += CORE * (bulge * 0.28 + core * 0.3)
			c *= edge * edge
			img.set_pixel(x, y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)))
	# star knots along the arms
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var placed := 0
	while placed < 5200:
		var r := pow(rng.randf(), 0.8) * 0.85
		var phi := rng.randf() * TAU
		var x := int(h + cos(phi) * r * h)
		var y := int(h + sin(phi) * r * h)
		var phase := phi - log(maxf(r, 0.02)) / b + warp.get_noise_2d(x, y) * 0.55
		var arm := pow(0.5 + 0.5 * cos(arms * phase), 3.0)
		if rng.randf() > arm * 0.9 + 0.1:
			continue
		placed += 1
		var bright := rng.randf_range(0.15, 0.6) * (1.0 - r * 0.6)
		var tint := KNOT.lerp(Color(0.85, 0.88, 1.0), rng.randf() * 0.35)
		var rad := 1 if rng.randf() < 0.85 else 2
		for oy in range(-rad, rad + 1):
			for ox in range(-rad, rad + 1):
				var px := clampi(x + ox, 0, SIZE - 1)
				var py := clampi(y + oy, 0, SIZE - 1)
				var f := exp(-float(ox * ox + oy * oy) / maxf(rad * 0.6, 0.5))
				var old := img.get_pixel(px, py)
				var add := tint * bright * f
				img.set_pixel(px, py, Color(minf(old.r + add.r, 1.0), minf(old.g + add.g, 1.0), minf(old.b + add.b, 1.0)))
	img.save_png(OUT + "/galaxy.png")
	print("wrote ", OUT, "/galaxy.png")


func _stars() -> void:
	# faint scattered stars that tile; drawn on a layer nearer the plane so they slide by faster
	var img := Image.create(STARS_SIZE, STARS_SIZE, false, Image.FORMAT_RGB8)
	img.fill(Color.BLACK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 900:
		var x := rng.randi_range(0, STARS_SIZE - 1)
		var y := rng.randi_range(0, STARS_SIZE - 1)
		var bright := pow(rng.randf_range(0.2, 1.0), 2.0) * 0.8
		var tint := Color(1.0, 0.85, 0.65).lerp(Color(0.9, 0.9, 1.0), rng.randf() * 0.4)
		for oy in range(-1, 2):
			for ox in range(-1, 2):
				var f := 1.0 if ox == 0 and oy == 0 else (0.25 if ox == 0 or oy == 0 else 0.08)
				var px := posmod(x + ox, STARS_SIZE)
				var py := posmod(y + oy, STARS_SIZE)
				var old := img.get_pixel(px, py)
				var add := tint * bright * f
				img.set_pixel(px, py, Color(minf(old.r + add.r, 1.0), minf(old.g + add.g, 1.0), minf(old.b + add.b, 1.0)))
	img.save_png(OUT + "/galaxy_stars.png")
	print("wrote ", OUT, "/galaxy_stars.png")
