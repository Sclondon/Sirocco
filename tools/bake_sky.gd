extends SceneTree
## Bakes the sky panorama once (colour lives in textures, not shaders): assets/sky/sky.png, equirectangular
## 4096x2048 (left edge = right edge; top row straight up). Drawn by Main._build_world with a PanoramaSkyMaterial.
## The user, 2026-12-20: "There should be nebulas and other galaxies in the skybox".
## Contents: faint stars over the whole sky; wispy layered nebulae and far galaxies (face-on and tilted spirals,
## ellipticals, edge-on discs) over the whole sphere, since orbit lets the camera face any way: richest and biggest
## round the horizon, sparser and fainter toward straight up, and dimmer below the horizon (the near galaxy is drawn
## added on top of the sky there and stays the main show).
## Nebulae are worked out on the sphere (3D noise by direction), so they hold their shape at the poles.
## "$G" --headless --path . --audio-driver Dummy -s res://tools/bake_sky.gd </dev/null   then   "$G" --headless --path . --import

const OUT := "res://assets/sky/sky.png"
const W := 4096
const H := 2048
const SEED := 4242
const BELOW := 0.35 # how bright anything below the horizon is, against above

var img: Image
var n_wisp := FastNoiseLite.new()
var n_ridge := FastNoiseLite.new()
var n_mix := FastNoiseLite.new()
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


func _noises() -> void:
	# sampled at direction x 1000 (a unit-sphere direction scaled up), so these frequencies are per 1/1000 radian
	for n: FastNoiseLite in [n_wisp, n_ridge, n_mix]:
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_wisp.seed = SEED + 1
	n_wisp.frequency = 0.0023
	n_wisp.fractal_octaves = 6
	n_wisp.domain_warp_enabled = true
	n_wisp.domain_warp_amplitude = 110.0
	n_wisp.domain_warp_frequency = 0.0026
	n_wisp.domain_warp_fractal_octaves = 3
	n_ridge.seed = SEED + 2
	n_ridge.frequency = 0.0033
	n_ridge.fractal_octaves = 5
	n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n_ridge.domain_warp_enabled = true
	n_ridge.domain_warp_amplitude = 110.0
	n_ridge.domain_warp_frequency = 0.0026
	n_ridge.domain_warp_fractal_octaves = 3
	n_mix.seed = SEED + 3
	n_mix.frequency = 0.001
	n_mix.fractal_octaves = 3


## 0-1 from a noise in -1..1.
func _n01(n: FastNoiseLite, p: Vector3) -> float:
	return clampf(n.get_noise_3dv(p) * 0.5 + 0.5, 0.0, 1.0)


## Elevation in degrees of row y (90 straight up, 0 the horizon).
func _elev(y: int) -> float:
	return 90.0 - (float(y) + 0.5) / H * 180.0


## Row of an elevation in degrees.
func _row(elev: float) -> int:
	return clampi(int((90.0 - elev) / 180.0 * H), 0, H - 1)


func _dir(lon: float, elev: float) -> Vector3:
	var e := deg_to_rad(elev)
	return Vector3(cos(e) * cos(lon), sin(e), cos(e) * sin(lon))


## Add c at (x, y), wrapping round the seam.
func _add(x: int, y: int, c: Color) -> void:
	if y < 0 or y >= H:
		return
	x = posmod(x, W)
	img.set_pixel(x, y, img.get_pixel(x, y) + c)


## How much may show at row y: full above the horizon, BELOW under it, eased over a few degrees.
func _sky_gate(y: int) -> float:
	return lerpf(BELOW, 1.0, clampf((_elev(y) + 4.0) / 6.0, 0.0, 1.0))


func _stars() -> void:
	for i in 11000:
		var x := rng.randi_range(0, W - 1)
		var y := clampi(int(acos(rng.randf_range(-1.0, 1.0)) / PI * H), 0, H - 1) # even over the sphere
		var b := pow(rng.randf_range(0.2, 1.0), 2.2) * 0.75 * _sky_gate(y)
		var tint := Color(1.0, 0.88, 0.72).lerp(Color(0.75, 0.85, 1.0), rng.randf())
		_add(x, y, tint * b)


func _bright_stars() -> void:
	for i in 300:
		var x := rng.randi_range(0, W - 1)
		var y := clampi(int(acos(rng.randf_range(-1.0, 1.0)) / PI * H), 0, H - 1)
		var b := rng.randf_range(0.5, 1.0) * _sky_gate(y)
		var tint := Color(1.0, 0.85, 0.65).lerp(Color(0.7, 0.82, 1.0), rng.randf())
		_add(x, y, tint * b)
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			_add(x + o.x, y + o.y, tint * b * 0.35)
		if i < 45: # a few with a small soft cross
			for k in range(2, 6):
				var f := b * 0.22 / k
				for o: Vector2i in [Vector2i(k, 0), Vector2i(-k, 0), Vector2i(0, k), Vector2i(0, -k)]:
					_add(x + o.x, y + o.y, tint * f)


func _nebulae() -> void:
	# [longitude 0-1, elevation deg, half-width deg, half-height deg, tilt rad, colour A, colour B, strength]
	var list := [
		# round the horizon: the richest band
		[0.06, 14.0, 50.0, 13.0, 0.25, Color(0.40, 0.17, 0.10), Color(0.10, 0.42, 0.45), 0.28],
		[0.24, 26.0, 34.0, 15.0, -0.5, Color(0.50, 0.10, 0.36), Color(0.62, 0.46, 0.15), 0.5],
		[0.41, 9.0, 56.0, 11.0, 0.1, Color(0.24, 0.42, 0.14), Color(0.32, 0.15, 0.52), 0.45],
		[0.58, 22.0, 40.0, 18.0, 0.6, Color(0.52, 0.08, 0.08), Color(0.62, 0.36, 0.42), 0.5],
		[0.74, 12.0, 46.0, 12.0, -0.2, Color(0.12, 0.20, 0.58), Color(0.62, 0.36, 0.10), 0.38],
		[0.89, 32.0, 30.0, 13.0, 0.9, Color(0.10, 0.46, 0.50), Color(0.56, 0.20, 0.36), 0.45],
		# higher up, sparser and fainter, one over the very top
		[0.15, 55.0, 26.0, 12.0, 0.4, Color(0.30, 0.14, 0.50), Color(0.12, 0.40, 0.48), 0.3],
		[0.50, 62.0, 22.0, 14.0, -0.7, Color(0.48, 0.30, 0.10), Color(0.40, 0.12, 0.30), 0.28],
		[0.80, 70.0, 24.0, 10.0, 1.2, Color(0.12, 0.36, 0.30), Color(0.45, 0.20, 0.50), 0.26],
		[0.33, 88.0, 30.0, 16.0, 0.0, Color(0.22, 0.18, 0.52), Color(0.55, 0.22, 0.30), 0.3],
		# below the horizon (dimmed by BELOW), one under the very bottom
		[0.30, -22.0, 40.0, 14.0, 0.3, Color(0.45, 0.12, 0.30), Color(0.15, 0.35, 0.55), 0.45],
		[0.66, -40.0, 34.0, 15.0, -0.4, Color(0.15, 0.40, 0.25), Color(0.50, 0.30, 0.12), 0.4],
		[0.95, -60.0, 28.0, 12.0, 0.8, Color(0.40, 0.15, 0.10), Color(0.30, 0.18, 0.55), 0.4],
		[0.10, -86.0, 30.0, 16.0, 0.0, Color(0.20, 0.20, 0.50), Color(0.50, 0.25, 0.35), 0.35],
	]
	for nb in list:
		var lon := float(nb[0]) * TAU
		var elev: float = nb[1]
		var ax := deg_to_rad(float(nb[2]))
		var ay := deg_to_rad(float(nb[3]))
		var tilt: float = nb[4]
		var ca: Color = nb[5]
		var cb: Color = nb[6]
		var s: float = nb[7]
		# a frame at the centre: c out, e east, n north, turned by the tilt
		var c := _dir(lon, elev)
		var east := Vector3(-sin(lon), 0.0, cos(lon))
		var north := c.cross(east).normalized()
		if north.y < 0.0:
			north = -north
		var eu := east * cos(tilt) + north * sin(tilt)
		var nv := -east * sin(tilt) + north * cos(tilt)
		var reach := maxf(ax, ay) * 1.75 # angular radius looked at
		var cos_reach := cos(reach)
		var y0 := _row(minf(90.0, elev + rad_to_deg(reach)))
		var y1 := _row(maxf(-90.0, elev - rad_to_deg(reach)))
		for y in range(y0, y1 + 1):
			var e := _elev(y)
			var gate := _sky_gate(y)
			# columns: all of them near a pole, else the longitudes the reach can span at this row
			var x0 := 0
			var x1 := W - 1
			var ce := cos(deg_to_rad(e))
			var span := reach / maxf(ce, 0.001)
			if span < PI and absf(e) + rad_to_deg(reach) < 90.0:
				var cx := lon / TAU * W
				x0 = int(cx - span / TAU * W) - 1
				x1 = int(cx + span / TAU * W) + 1
			for xx in range(x0, x1 + 1):
				var x := posmod(xx, W)
				var d := _dir((float(x) + 0.5) / W * TAU, e)
				var w := d.dot(c)
				if w < cos_reach:
					continue
				var u := d.dot(eu) / ax
				var v := d.dot(nv) / ay
				var p := d * 1000.0
				var mixv := _n01(n_mix, p)
				var d2 := (u * u + v * v) * (0.55 + 0.9 * mixv) # ragged edge
				if d2 > 3.0:
					continue
				var f := exp(-d2 * 1.6)
				var wn := _n01(n_wisp, p)
				var wisp := smoothstep(0.38, 0.9, wn)
				var ridge := pow(1.0 - absf(n_ridge.get_noise_3dv(p)), 4.0) * 0.6
				var dust := 1.0 - 0.6 * smoothstep(0.55, 0.85, 1.0 - wn)
				var col := ca.lerp(cb, smoothstep(0.3, 0.7, mixv))
				var cc := col * (wisp * 0.8 + 0.12) * f * dust + cb.lerp(Color.WHITE, 0.4) * ridge * f * 0.6
				_add(x, y, cc * s * gate * 1.35)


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
		# higher, fewer
		[0.27, 58.0, 30.0, 0.6, 0.5, 0],
		[0.61, 66.0, 22.0, 0.14, -0.8, 2],
		[0.90, 72.0, 20.0, 0.8, 0.0, 1],
		# below the horizon (dimmed)
		[0.20, -14.0, 36.0, 0.5, -0.4, 0],
		[0.47, -33.0, 28.0, 0.12, 0.6, 2],
		[0.76, -50.0, 24.0, 0.7, 0.2, 1],
		[0.05, -68.0, 30.0, 0.4, 1.0, 0],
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
		for y in range(maxi(0, cy - int(r * 2.4)), mini(H, cy + int(r * 2.4))):
			var gate := _sky_gate(y)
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
				_add(xx, y, c * 1.4 * gate)
