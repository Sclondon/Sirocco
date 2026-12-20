extends SceneTree
## Bakes the sky panorama once (colour lives in textures, not shaders): assets/sky/sky.png, equirectangular
## 4096x2048 (left edge = right edge; top row straight up). Drawn by Main._build_world with a PanoramaSkyMaterial.
## The user, 2026-12-20: "There should be nebulas and other galaxies in the skybox".
## Contents: faint stars over the whole sky; six wispy layered nebulae and nine far galaxies (face-on and tilted
## spirals, ellipticals, edge-on discs), all in a band from the horizon to about 45 degrees up, where the chase and
## title cameras look. Below the horizon stays dark: the near galaxy under the plane is drawn added on top of the
## sky there and stays the main show.
## "$G" --headless --path . --audio-driver Dummy -s res://tools/bake_sky.gd </dev/null   then   "$G" --headless --path . --import

const OUT := "res://assets/sky/sky.png"
const W := 4096
const H := 2048
const SEED := 4242

var img: Image
var n_wisp: PackedByteArray
var n_ridge: PackedByteArray
var n_mix: PackedByteArray
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = SEED
	img = Image.create(W, H, false, Image.FORMAT_RGBF)
	img.fill(Color(0.010, 0.008, 0.013))
	_noises()
	_stars()
	_nebulae()
	_galaxies()
	_bright_stars()
	img.convert(Image.FORMAT_RGB8)
	DirAccess.make_dir_recursive_absolute("res://assets/sky")
	img.save_png(OUT)
	print("wrote ", OUT)
	quit()


func _noise_img(type: int, freq: float, octaves: int, warp: bool, seed_i: int, ridged := false) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.seed = seed_i
	n.noise_type = type
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED if ridged else FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	if warp:
		n.domain_warp_enabled = true
		n.domain_warp_amplitude = 70.0
		n.domain_warp_frequency = 0.004
		n.domain_warp_fractal_octaves = 3
	var im := n.get_image(W, H, false, false, true)
	im.convert(Image.FORMAT_L8)
	return im.get_data()


func _noises() -> void:
	n_wisp = _noise_img(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.0035, 6, true, SEED + 1)
	n_ridge = _noise_img(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.005, 5, true, SEED + 2, true)
	n_mix = _noise_img(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.0016, 3, false, SEED + 3)


func _nv(arr: PackedByteArray, x: int, y: int) -> float:
	return arr[y * W + x] / 255.0


## Row of an elevation in degrees (0 = horizon, 90 = straight up).
func _row(elev: float) -> int:
	return int((90.0 - elev) / 180.0 * H)


## Add c at (x, y), wrapping round the seam.
func _add(x: int, y: int, c: Color) -> void:
	if y < 0 or y >= H:
		return
	x = posmod(x, W)
	img.set_pixel(x, y, img.get_pixel(x, y) + c)


## How much may show at row y: full above the horizon, fading out just below it (the near galaxy is there).
func _sky_gate(y: int) -> float:
	var elev := 90.0 - float(y) / H * 180.0
	return clampf((elev + 4.0) / 6.0, 0.0, 1.0)


func _stars() -> void:
	for i in 11000:
		var x := rng.randi_range(0, W - 1)
		var y := int(acos(rng.randf_range(-1.0, 1.0)) / PI * H) # even over the sphere
		y = clampi(y, 0, H - 1)
		var b := pow(rng.randf_range(0.2, 1.0), 2.2) * 0.75 * (0.25 + 0.75 * _sky_gate(y))
		var tint := Color(1.0, 0.88, 0.72).lerp(Color(0.75, 0.85, 1.0), rng.randf())
		_add(x, y, tint * b)


func _bright_stars() -> void:
	for i in 260:
		var x := rng.randi_range(0, W - 1)
		var y := int(acos(rng.randf_range(-0.2, 1.0)) / PI * H)
		var b := rng.randf_range(0.5, 1.0) * _sky_gate(y)
		var tint := Color(1.0, 0.85, 0.65).lerp(Color(0.7, 0.82, 1.0), rng.randf())
		_add(x, y, tint * b)
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			_add(x + o.x, y + o.y, tint * b * 0.35)
		if i < 40: # a few with a small soft cross
			for k in range(2, 6):
				var f := b * 0.22 / k
				for o: Vector2i in [Vector2i(k, 0), Vector2i(-k, 0), Vector2i(0, k), Vector2i(0, -k)]:
					_add(x + o.x, y + o.y, tint * f)


func _nebulae() -> void:
	# [longitude 0-1, elevation deg, half-width px, half-height px, tilt rad, colour A, colour B, strength]
	var list := [
		[0.06, 14.0, 560, 150, 0.25, Color(0.40, 0.17, 0.10), Color(0.10, 0.42, 0.45), 0.28], # toned down: it lay behind Harmattan and washed the frame warm
		[0.24, 26.0, 380, 170, -0.5, Color(0.50, 0.10, 0.36), Color(0.62, 0.46, 0.15), 0.5],
		[0.41, 9.0, 640, 120, 0.1, Color(0.24, 0.42, 0.14), Color(0.32, 0.15, 0.52), 0.45],
		[0.58, 22.0, 460, 200, 0.6, Color(0.52, 0.08, 0.08), Color(0.62, 0.36, 0.42), 0.5],
		[0.74, 12.0, 520, 140, -0.2, Color(0.12, 0.20, 0.58), Color(0.62, 0.36, 0.10), 0.38],
		[0.89, 32.0, 340, 150, 0.9, Color(0.10, 0.46, 0.50), Color(0.56, 0.20, 0.36), 0.45],
	]
	for nb in list:
		var cx := int(float(nb[0]) * W)
		var elev: float = nb[1]
		var cy := _row(elev)
		var stretch := 1.0 / cos(deg_to_rad(elev)) # equirectangular widens toward the pole
		var rx: float = float(nb[2]) * stretch
		var ry: float = nb[3]
		var tilt: float = nb[4]
		var ca: Color = nb[5]
		var cb: Color = nb[6]
		var s: float = nb[7]
		var ext := int(maxf(rx, ry) * 1.6)
		var co := cos(tilt)
		var si := sin(tilt)
		for y in range(maxi(0, cy - ext), mini(H, cy + ext)):
			var gate := _sky_gate(y)
			if gate <= 0.0:
				continue
			for xx in range(cx - ext, cx + ext):
				var x := posmod(xx, W)
				var dx := float(xx - cx)
				var dy := float(y - cy)
				var u := (dx * co + dy * si) / rx
				var v := (-dx * si + dy * co) / ry
				var mixv := _nv(n_mix, x, y)
				var d2 := (u * u + v * v) * (0.55 + 0.9 * mixv) # ragged edge
				if d2 > 3.0:
					continue
				var f := exp(-d2 * 1.6)
				var wisp := smoothstep(0.38, 0.9, _nv(n_wisp, x, y))
				var ridge := pow(_nv(n_ridge, x, y), 4.0)
				var dust := 1.0 - 0.6 * smoothstep(0.55, 0.85, 1.0 - _nv(n_wisp, x, y))
				var col := ca.lerp(cb, smoothstep(0.3, 0.7, mixv))
				var c := col * (wisp * 0.8 + 0.12) * f * dust + cb.lerp(Color.WHITE, 0.4) * ridge * f * 0.6
				_add(x, y, c * s * gate * 1.35)


func _galaxies() -> void:
	# [longitude, elevation, radius px, inclination (1 face-on), tilt rad, kind 0 spiral 1 elliptical 2 edge-on]
	var list := [
		[0.15, 38.0, 46.0, 0.55, 0.7, 0],
		[0.33, 8.0, 22.0, 0.75, -0.3, 1],
		[0.36, 31.0, 60.0, 0.13, 0.35, 2],
		[0.50, 17.0, 30.0, 0.85, 0.0, 0],
		[0.66, 41.0, 18.0, 0.6, 1.1, 1],
		[0.69, 6.0, 40.0, 0.12, -0.15, 2],
		[0.81, 24.0, 70.0, 0.45, -0.6, 0],
		[0.97, 20.0, 26.0, 0.9, 0.0, 1],
		[0.02, 44.0, 34.0, 0.35, 1.4, 0],
	]
	for g in list:
		var cx := int(float(g[0]) * W)
		var elev: float = g[1]
		var cy := _row(elev)
		var stretch := 1.0 / cos(deg_to_rad(elev))
		var r: float = float(g[2]) * 1.4
		var inc: float = g[3]
		var tilt: float = g[4]
		var kind: int = g[5]
		var co := cos(tilt)
		var si := sin(tilt)
		var ext := int(r * 2.4 * stretch)
		var arm_phase := rng.randf() * TAU
		for y in range(maxi(0, cy - ext), mini(H, cy + ext)):
			for xx in range(cx - ext, cx + ext):
				var dx := float(xx - cx) / stretch
				var dy := float(y - cy)
				var u := (dx * co + dy * si) / r
				var v := (-dx * si + dy * co) / (r * inc)
				var rr := sqrt(u * u + v * v)
				if rr > 2.4:
					continue
				var c := Color()
				if kind == 1:
					c = Color(1.0, 0.82, 0.62) * (0.7 * exp(-pow(rr / 0.35, 0.8) * 2.2))
				else:
					var core := Color(1.0, 0.86, 0.62) * (0.9 * exp(-pow(rr / 0.12, 2.0)))
					var disc := exp(-rr / 0.38)
					if kind == 0:
						var th := atan2(v, u)
						var arms := 0.45 + 0.55 * pow(0.5 + 0.5 * cos(2.0 * (th - log(maxf(rr, 0.05)) / 0.35 + arm_phase)), 2.0)
						c = core + Color(0.62, 0.7, 1.0) * (0.45 * disc * arms)
					else:
						var lane := 1.0 - 0.75 * exp(-pow(v * inc / 0.05, 2.0)) * smoothstep(0.05, 0.25, absf(u))
						c = (core + Color(0.85, 0.8, 0.95) * (0.5 * disc)) * lane
				_add(xx, y, c * 1.4)
