extends SceneTree
## Planet and moon surface maps, v2 (2026-12-21; the user: "Too many of the planets have this very obvious noise
## pattern ... needs to be more sophisticated, different regions of the planets and have different looks like ice on
## the poles, large oceans, desert, lush rocky etc. the jupiter like planets need more complex layering too, and we
## need more ringed planets and some ice giants like uranus and neptune, and moons should be based on moons throughout
## our solar system"). Bakes only the worlds whose look has a "gen" table (the rest keep bake_planets.gd's v1 maps).
## Same files and formats as v1, so the game, the shader and the memory are unchanged:
##   assets/planets/<name>_surface.png  equirectangular (1024x512, or the look's "res"), rgb colour, a = 1 - 0.9 x liquid
##   assets/planets/<name>_ring.png     512x4 ring profile (worlds with a "ring" gen table)
## The v1 map a world had is copied to assets/planets/retired_v1/ (a .gdignore keeps it out of the game) first.
##
## Method (the usual way procedural planets are made; e.g. Sebastian Lague's and Red Blob Games' planet generators,
## Wikipedia "Whittaker biome classification", NASA/JPL pictures for the gas giants and moons):
##  - everything is worked out from the 3D point on the sphere, so no seam and no pinching at the poles;
##  - terrestrial worlds: tectonic plates (warped Voronoi on the sphere, continental or oceanic), heights from the
##    plates, shelves where they meet, mountain belts along converging edges and rifts along parting ones, hills from
##    domain-warped noise (noise fed through noise, so shapes are irregular, not blobs); sea level by area share;
##    temperature (latitude, height) and moisture (distance to the sea, wet and dry latitude belts) choose the biome
##    from a smooth 2D table (Whittaker), so ice caps, tundra, forest, grassland, savanna, desert and jungle sit where
##    they would; slopes darken a little (no baked sunlight: the game lights the sphere);
##  - gas giants: a latitude profile of belts and zones of uneven width, the band edges pushed by streamwise
##    turbulence, festoons trailing off belt edges, ovals of several sizes with turning insides, polar regions
##    mottled with small vortices; ice giants the same with a few soft bands and a polar hood;
##  - moons: the features of a real moon placed one by one (Europa's long curved lineae and chaos, Enceladus's
##    tiger stripes, craters with a realistic size spread, rays on fresh ones).
## "$G" --headless --path . --audio-driver Dummy -s res://tools/bake_worlds.gd -- --only=Nefta,Kesh </dev/null
## then "$G" --headless --path . --import

const D := preload("res://scripts/data.gd")
const COAST := 0.006
var only: PackedStringArray = []
var W := 1024
var H := 512


func _initialize() -> void:
	# --res=2048 --outdir=<abs dir> [--suffix=_2k]: a copy at another size written elsewhere (RGB, no retiring, no
	# clouds or rings), e.g. for the Guild Archive video, which has no phone limit
	var res_override := 0
	var outdir := ""
	var suffix := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
		if a.begins_with("--res="):
			res_override = int(a.substr(6))
		if a.begins_with("--outdir="):
			outdir = a.substr(9)
		if a.begins_with("--suffix="):
			suffix = a.substr(9)
	if outdir != "":
		DirAccess.make_dir_recursive_absolute(outdir)
		for i in D.PLANETS.size():
			var nm := String(D.PLANETS[i]["name"])
			var look: Dictionary = D.PLANETS[i]["look"]
			if not look.has("gen") or (not only.is_empty() and not only.has(nm)):
				continue
			W = res_override if res_override > 0 else int(look.get("res", 1024))
			H = W / 2
			var img := _bake_one(look)
			img.convert(Image.FORMAT_RGB8)
			img.save_png(outdir.path_join("%s%s.png" % [D.planet_key(i), suffix]))
			print("wrote %s at %d" % [nm, W])
		quit()
		return
	var ret := ProjectSettings.globalize_path("res://assets/planets/retired_v1")
	DirAccess.make_dir_recursive_absolute(ret)
	if not FileAccess.file_exists(ret + "/.gdignore"):
		FileAccess.open(ret + "/.gdignore", FileAccess.WRITE).store_string("")
	for i in D.PLANETS.size():
		var nm := String(D.PLANETS[i]["name"])
		var look: Dictionary = D.PLANETS[i]["look"]
		if not look.has("gen") or (not only.is_empty() and not only.has(nm)):
			continue
		var key := D.planet_key(i) # the map's file name (renamed worlds keep their old one)
		var src := "res://assets/planets/%s_surface.png" % key
		if FileAccess.file_exists(src) and not FileAccess.file_exists(ret + "/%s_surface.png" % key):
			DirAccess.copy_absolute(ProjectSettings.globalize_path(src), ret + "/%s_surface.png" % key)
		var t := Time.get_ticks_msec()
		W = int(look.get("res", 1024))
		H = W / 2
		var g: Dictionary = look["gen"]
		var img := _bake_one(look)
		img.save_png(src)
		if g.has("ring"):
			_ring(key, g["ring"])
		if float(look.get("clouds", 0.0)) > 0.0 and String(g["type"]) != "giant":
			var csrc := "res://assets/planets/%s_clouds.png" % key
			if FileAccess.file_exists(csrc) and not FileAccess.file_exists(ret + "/%s_clouds.png" % key):
				DirAccess.copy_absolute(ProjectSettings.globalize_path(csrc), ret + "/%s_clouds.png" % key)
			_clouds(key, int(look["seed"]), g)
		print("baked %s (%s) in %d ms" % [nm, g["type"], Time.get_ticks_msec() - t])
	quit()


func _bake_one(look: Dictionary) -> Image:
	var g: Dictionary = look["gen"]
	match String(g["type"]):
		"terra":
			return _terra(look, g)
		"ice":
			return _ice(look, g)
		"lava":
			return _lava(look, g)
		"desert":
			return _desert(look, g)
		"giant":
			return _giant(look, g)
		"moon":
			return _moon(look, g)
		"real":
			return _real(look, g)
	push_error("unknown gen type %s" % g["type"])
	return Image.create(W, H, false, Image.FORMAT_RGBA8)


# ---------------------------------------------------------------- real maps (our solar system)

## A real NASA/USGS global map (art/nasa_maps, sources and terms in its SOURCES.md), baked down to the game's size.
## The maps run -180..180 with north at the top; resampled straight across (texel x is the same longitude turn as
## the procedural maps' _dir). g: src; patch (a grey map whose detail replaces the colour map's, keeping the colour
## map's broad hues: Mercury's colour mosaic has gaps and specks); fill_poles (reflect rows over black polar gaps);
## eq (0..1, even out mosaic tiles' brightness); tint ([dark, mid, light] colours for a grey map, by brightness);
## sat, contrast, gain; warm ([Color, k]: pull the dark areas toward a warm colour, Mars); red_boost (Jupiter's
## spot); water (Earth: blue texels are sea, for the glint).
func _real(look: Dictionary, g: Dictionary) -> Image:
	var base := "res://art/nasa_maps/"
	var img := Image.load_from_file(ProjectSettings.globalize_path(base + String(g["src"])))
	img.convert(Image.FORMAT_RGB8)
	# step down by halves (cubic), then to size: kinder to fine detail than one big jump
	while img.get_width() >= W * 2:
		img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_CUBIC)
	img.resize(W, H, Image.INTERPOLATE_LANCZOS)
	# g.flip ("h", "v", "hv") and g.shift (a share of a turn): a real moon's map reused for one of ours, so it is
	# after that moon without being a copy of it
	var flip := String(g.get("flip", ""))
	var shift := int(float(g.get("shift", 0.0)) * W)
	var cols := PackedColorArray()
	cols.resize(W * H)
	for y in H:
		var sy := H - 1 - y if flip.contains("v") else y
		for x in W:
			var sx := posmod((W - 1 - x if flip.contains("h") else x) + shift, W)
			cols[y * W + x] = img.get_pixel(sx, sy)
	if g.has("patch") and flip == "" and shift == 0:
		var gr := Image.load_from_file(ProjectSettings.globalize_path(base + String(g["patch"])))
		gr.convert(Image.FORMAT_RGB8)
		gr.resize(W, H, Image.INTERPOLATE_LANCZOS)
		var hue := img.duplicate() as Image # the colour map's broad hues only
		hue = _wrap_blur(hue, 64, 32)
		for y in H:
			for x in W:
				var hc := hue.get_pixel(x, y)
				var hl := maxf(hc.get_luminance(), 0.05)
				var gl := gr.get_pixel(x, y).get_luminance()
				cols[y * W + x] = Color(clampf(hc.r / hl * gl, 0, 1), clampf(hc.g / hl * gl, 0, 1), clampf(hc.b / hl * gl, 0, 1))
	if bool(g.get("fill_poles", false)) or g.has("trim"):
		var tr: Array = g.get("trim", [0.0, 0.0])
		_fill_poles(cols, int(float(tr[0]) * H), int(float(tr[1]) * H), bool(g.get("fill_poles", false)))
	var eq := float(g.get("eq", 0.0))
	if eq > 0.0:
		var lum := Image.create(W, H, false, Image.FORMAT_RF)
		var mean := 0.0
		for y in H:
			for x in W:
				var l := cols[y * W + x].get_luminance()
				lum.set_pixel(x, y, Color(l, 0, 0))
				mean += l
		mean /= W * H
		var eg := int(g.get("eq_grid", 48)) # finer: steps between mosaic tiles matched closer to the seam
		lum = _wrap_blur(lum, eg, eg / 2)
		for j in W * H:
			var lo := maxf(lum.get_pixel(j % W, j / W).r, 0.03)
			var c := cols[j]
			cols[j] = c.lerp(c * (mean / lo), eq)
	# mosaic tiles of different contrast: each texel's brightness rescaled by the local spread (contrast evened out)
	var eqc := float(g.get("eq_con", 0.0))
	if eqc > 0.0:
		var mu := Image.create(W, H, false, Image.FORMAT_RGF)
		var gm := 0.0
		for y in H:
			for x in W:
				var l := cols[y * W + x].get_luminance()
				mu.set_pixel(x, y, Color(l, l * l, 0))
				gm += l
		gm /= W * H
		var gv := 0.0
		for j in range(0, W * H, 3):
			gv += pow(cols[j].get_luminance() - gm, 2.0)
		var gs := sqrt(gv / float((W * H + 2) / 3))
		mu = _wrap_blur(mu, int(g.get("eq_grid", 48)) / 2, int(g.get("eq_grid", 48)) / 4)
		for j in W * H:
			var m := mu.get_pixel(j % W, j / W)
			var sdv := sqrt(maxf(m.g - m.r * m.r, 1e-5))
			var l := cols[j].get_luminance()
			var nl := gm + (l - m.r) * clampf(gs / sdv, 0.6, 1.6)
			var c := cols[j]
			cols[j] = c.lerp(c * (nl / maxf(l, 0.02)), eqc)
	if float(g.get("soften", 0.0)) > 0.0: # a light blur: hairline seams and over-sharp tiles
		var im := Image.create(W, H, false, Image.FORMAT_RGBF)
		for j in W * H:
			im.set_pixel(j % W, j / W, cols[j])
		var sm := _wrap_blur(im, W / 2, H / 2)
		for j in W * H:
			cols[j] = cols[j].lerp(sm.get_pixel(j % W, j / W), float(g["soften"]))
	# grey maps: brightness normalised (2nd..98th percentile) and mapped onto a natural ramp
	if g.has("tint"):
		var ls := PackedFloat32Array()
		for j in range(0, W * H, 7):
			ls.append(cols[j].get_luminance())
		ls.sort()
		var lo := ls[int(ls.size() * 0.02)]
		var hi := ls[int(ls.size() * 0.98)]
		var ramp: Array = g["tint"]
		for j in W * H:
			var t := clampf((cols[j].get_luminance() - lo) / maxf(hi - lo, 0.01), 0.0, 1.0)
			cols[j] = _ramp(ramp, t)
	var sat := float(g.get("sat", 1.0))
	var con := float(g.get("contrast", 1.0))
	var gain := float(g.get("gain", 1.0))
	var warm: Array = g.get("warm", [])
	var red := float(g.get("red_boost", 0.0))
	var water := bool(g.get("water", false))
	var liq := PackedFloat32Array()
	liq.resize(W * H)
	var ntt := _noise(91, 2.5, 4) # the two-tone border, ragged
	var mean_l := 0.0
	for j in range(0, W * H, 5):
		mean_l += cols[j].get_luminance()
	mean_l /= float((W * H + 4) / 5)
	for j in W * H:
		var c := cols[j]
		var l := c.get_luminance()
		if water:
			# sea: blue over red and green, not bright (cloud-free Blue Marble)
			var s := smoothstep(0.02, 0.08, c.b - maxf(c.r, c.g * 0.92)) * smoothstep(0.55, 0.35, l)
			liq[j] = s
		if not warm.is_empty():
			var wc := _c(warm[0])
			var dark := smoothstep(mean_l * 1.1, mean_l * 0.5, l)
			c = c.lerp(wc * (l / maxf(wc.get_luminance(), 0.01)), float(warm[1]) * dark)
		if red > 0.0:
			var rr := smoothstep(0.02, 0.12, c.r - c.b * 1.25) * smoothstep(0.0, 0.08, c.r - c.g)
			var gl := Color(l, l, l)
			c = gl.lerp(c, 1.0 + red * rr)
		var gl2 := Color(l, l, l)
		c = gl2.lerp(c, sat)
		if g.has("two_tone"): # Iapetus: one hemisphere dark, a soft border
			var tt: Array = g["two_tone"]
			var dp := _dir(j % W, j / W, W, H)
			var k2 := smoothstep(-0.25, 0.3, dp.dot(Vector3(1, 0, 0)) + 0.1 * dp.y + 0.25 * ntt.get_noise_3dv(dp))
			c = c.lerp(_c(tt[1]) * (0.7 + 0.6 * l), float(tt[0]) * k2)
		c = Color(mean_l, mean_l, mean_l).lerp(c, con) * gain
		cols[j] = Color(clampf(c.r, 0, 1), clampf(c.g, 0, 1), clampf(c.b, 0, 1))
	# polar caps painted by the moon generator (no good imaging there: mirrored rows read as streaks)
	if g.has("poles_gen"):
		var pg: Dictionary = g["poles_gen"]
		var cap := _moon(look, pg)
		var at := deg_to_rad(float(g.get("poles_at", 66.0)))
		var npn := _noise(int(look.get("seed", 1)) + 90, 3.0, 3)
		var ps := String(g.get("poles_side", "both")) # "south" / "north": a cap on one pole only (the other has real imaging)
		# match the cap's mean colour to the map's just equatorward of it
		var sm := Color(0, 0, 0)
		var sc := Color(0, 0, 0)
		for y in H:
			var la := absf(PI * 0.5 - (y + 0.5) / H * PI)
			if la > at - 0.25 and la < at - 0.1:
				for x in range(0, W, 4):
					sm += cols[y * W + x]
					var c2 := cap.get_pixel(x, y)
					sc += Color(c2.r, c2.g, c2.b)
		var ratio := Color(sm.r / maxf(sc.r, 1e-3), sm.g / maxf(sc.g, 1e-3), sm.b / maxf(sc.b, 1e-3))
		# and its spread of brightness (a bare cap next to a contrasty mosaic read as a pale smooth lid)
		var ml_m := 0.0
		var ml_c := 0.0
		var sq_m := 0.0
		var sq_c := 0.0
		var nb := 0
		for y in H:
			var la := absf(PI * 0.5 - (y + 0.5) / H * PI)
			if la > at - 0.25 and la < at - 0.1:
				for x in range(0, W, 4):
					var l1 := cols[y * W + x].get_luminance()
					var l2 := cap.get_pixel(x, y).get_luminance() * (sm.get_luminance() / maxf(sc.get_luminance(), 1e-3))
					ml_m += l1
					sq_m += l1 * l1
					ml_c += l2
					sq_c += l2 * l2
					nb += 1
		ml_m /= maxf(nb, 1)
		ml_c /= maxf(nb, 1)
		if not pg.has("spread"): # off unless asked (pg.spread: 1 = the same spread as the map)
			ml_m = 0.0
			ml_c = 0.0
		var spread := 1.0 if not pg.has("spread") else clampf(float(pg["spread"]) * sqrt(maxf(sq_m / maxf(nb, 1) - ml_m * ml_m, 1e-6)) / sqrt(maxf(sq_c / maxf(nb, 1) - ml_c * ml_c, 1e-6)), 0.5, 6.0)
		# the same generator's fine detail laid over the whole map, so tiles of different sharpness and the painted caps
		# share one grain (g.detail: strength)
		var dk := float(g.get("detail", 0.0))
		if dk > 0.0:
			var ml := 0.0
			for j in range(0, W * H, 5):
				ml += cap.get_pixel(j % W, j / W).get_luminance()
			ml /= float((W * H + 4) / 5)
			for j in W * H:
				var dl := cap.get_pixel(j % W, j / W).get_luminance() / maxf(ml, 0.01)
				cols[j] = cols[j].lerp(cols[j] * dl, dk)
		for y in H:
			var la := absf(PI * 0.5 - (y + 0.5) / H * PI)
			for x in W:
				var j := y * W + x
				var k := smoothstep(at - 0.2, at + 0.1, la + 0.06 * npn.get_noise_3dv(_dir(x, y, W, H)))
				if (ps == "south" and y < H / 2) or (ps == "north" and y >= H / 2):
					k = 0.0
				if k > 0.0:
					var pc := cap.get_pixel(x, y)
					var pcm := Color(pc.r * ratio.r, pc.g * ratio.g, pc.b * ratio.b)
					var pl := pcm.get_luminance()
					pcm *= clampf(ml_m + (pl - ml_c) * spread, 0.0, 1.0) / maxf(pl, 1e-3)
					cols[j] = cols[j].lerp(Color(clampf(pcm.r, 0, 1), clampf(pcm.g, 0, 1), clampf(pcm.b, 0, 1)), k)
	return _pack(cols, liq)


## Black gaps at the poles (no imaging there): each column's missing rows take the rows just past the gap, mirrored,
## blended into a soft cap, so nothing shows as a hole.
func _fill_poles(cols: PackedColorArray, trim_top := 0, trim_bottom := 0, gaps := true) -> void:
	var lim := int(H * 0.2)
	for x in W:
		for side in 2:
			var first := trim_top if side == 0 else trim_bottom # rows always replaced (a ragged, noisy edge)
			if gaps:
				# the last black texel within reach of the edge (gaps can sit a little in from it, under a band of junk)
				for k in lim:
					var y := k if side == 0 else H - 1 - k
					if cols[y * W + x].get_luminance() < 0.05:
						first = maxi(first, k + 1)
			if first <= 0:
				continue
			first += maxi(2, H / 128) # past the blurred edge of the gap
			var avg := Color(0, 0, 0)
			for k in range(first, mini(first + 12, H / 2)):
				avg += cols[(k if side == 0 else H - 1 - k) * W + x]
			avg /= 12.0
			for k in first:
				var src_k := mini(first + (first - k), H / 2 - 1)
				var y := k if side == 0 else H - 1 - k
				var ys := src_k if side == 0 else H - 1 - src_k
				cols[y * W + x] = cols[ys * W + x].lerp(avg, 0.5 * (1.0 - float(k) / first))


# ---------------------------------------------------------------- helpers

## A blur by shrinking to cw x ch and back that wraps round the longitude: Image.resize clamps at the edges, so the
## two sides of x = 0 were evened toward different means and the map showed a seam down the 0 meridian.
static func _wrap_blur(im: Image, cw: int, ch: int) -> Image:
	var w := im.get_width()
	var h := im.get_height()
	var pad := w / 8
	var p := Image.create(w + 2 * pad, h, false, im.get_format())
	p.blit_rect(im, Rect2i(w - pad, 0, pad, h), Vector2i(0, 0))
	p.blit_rect(im, Rect2i(0, 0, w, h), Vector2i(pad, 0))
	p.blit_rect(im, Rect2i(0, 0, pad, h), Vector2i(pad + w, 0))
	p.resize(maxi(1, roundi(cw * float(w + 2 * pad) / w)), ch, Image.INTERPOLATE_BILINEAR)
	p.resize(w + 2 * pad, h, Image.INTERPOLATE_BILINEAR)
	return p.get_region(Rect2i(pad, 0, w, h))


static func _dir(x: int, y: int, w: int, h: int) -> Vector3:
	var lon := (x + 0.5) / w * TAU
	var lat := PI * 0.5 - (y + 0.5) / h * PI
	return Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))


static func _noise(seed_i: int, freq: float, octaves: int, gain := 0.5) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_i
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.fractal_gain = gain
	return n


## p pushed by a noise field: the main trick against blobby, regular shapes.
static func _warp(p: Vector3, n: FastNoiseLite, amp: float) -> Vector3:
	return p + Vector3(n.get_noise_3d(p.x, p.y, p.z), n.get_noise_3d(p.x + 5.2, p.y + 1.3, p.z - 2.8),
		n.get_noise_3d(p.x - 3.7, p.y + 8.1, p.z + 4.4)) * amp


## Shaded relief from a fixed light in the north-west, as on relief maps (baked, so kept gentle): 1 + k x the
## slope facing that light, clamped. Plains barely change; ranges, canyons and crater walls read.
func _hill(hs: PackedFloat32Array, x: int, y: int, k: float) -> float:
	var step := TAU / W
	var cl := maxf(cos(PI * 0.5 - (y + 0.5) / H * PI), 0.08)
	var gx := (hs[y * W + (x + 1) % W] - hs[y * W + (x - 1 + W) % W]) / (2.0 * step * cl)
	var gy := (hs[maxi(y - 1, 0) * W + x] - hs[mini(y + 1, H - 1) * W + x]) / (2.0 * step) # rising northward
	return clampf(1.0 + k * (gx * 0.7 - gy * 0.7), 0.55, 1.4)


## Heat 0..1 to the colour of molten rock: black crust, deep red, orange, yellow, white-yellow.
static func _heat_col(h: float) -> Color:
	var stops := [Color(0.06, 0.035, 0.03), Color(0.42, 0.05, 0.02), Color(0.95, 0.32, 0.04), Color(1.0, 0.72, 0.22), Color(1.0, 0.96, 0.78)]
	return _ramp(stops, h)


static func _cells(seed_i: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_i
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB # ~0 on the cell edges
	n.cellular_jitter = 0.9
	return n


static func _ramp(stops: Array, t: float) -> Color:
	t = clampf(t, 0.0, 1.0) * (stops.size() - 1)
	var k := mini(int(t), stops.size() - 2)
	return (stops[k] as Color).lerp(stops[k + 1], t - k)


static func _c(v) -> Color:
	return v if v is Color else Color(v[0], v[1], v[2])


func _pack(cols: PackedColorArray, liquid: PackedFloat32Array) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(W * H * 4)
	for j in W * H:
		var c := cols[j]
		bytes[j * 4] = clampi(int(c.r * 255.0 + 0.5), 0, 255)
		bytes[j * 4 + 1] = clampi(int(c.g * 255.0 + 0.5), 0, 255)
		bytes[j * 4 + 2] = clampi(int(c.b * 255.0 + 0.5), 0, 255)
		# never 0: lossy WebP drops the colour under fully transparent texels
		bytes[j * 4 + 3] = clampi(int((1.0 - 0.9 * liquid[j]) * 255.0 + 0.5), 0, 255)
	return Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, bytes)


## The height under which `share` of the surface (by area) lies.
func _level(hs: PackedFloat32Array, share: float) -> float:
	if share <= 0.0:
		return -1.0
	var bins := PackedFloat32Array()
	bins.resize(1024)
	var total := 0.0
	for y in H:
		var wgt := cos(PI * 0.5 - (y + 0.5) / H * PI)
		for x in W:
			bins[clampi(int(hs[y * W + x] * 1023.0), 0, 1023)] += wgt
			total += wgt
	var acc := 0.0
	for b in 1024:
		acc += bins[b]
		if acc >= total * share:
			return (b + 1) / 1023.0
	return 1.0


## Slope of the height field per texel (corrected for the narrowing longitude spacing toward the poles).
func _slopes(hs: PackedFloat32Array) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(W * H)
	var step := TAU / W
	for y in H:
		var cl := maxf(cos(PI * 0.5 - (y + 0.5) / H * PI), 0.08)
		var yu := maxi(y - 1, 0)
		var yd := mini(y + 1, H - 1)
		for x in W:
			var dx := (hs[y * W + (x + 1) % W] - hs[y * W + (x - 1 + W) % W]) / (2.0 * step * cl)
			var dy := (hs[yd * W + x] - hs[yu * W + x]) / (2.0 * step)
			s[y * W + x] = sqrt(dx * dx + dy * dy)
	return s


## A low-resolution blur of a 0..1 field (equirect, wrapping in longitude): for "how near the sea" and such.
func _blur_field(f: PackedFloat32Array, passes: int) -> PackedFloat32Array:
	var lw := 256
	var lh := 128
	var g := PackedFloat32Array()
	g.resize(lw * lh)
	var sx := W / lw
	var sy := H / lh
	for y in lh:
		for x in lw:
			var acc := 0.0
			for yy in sy:
				for xx in sx:
					acc += f[(y * sy + yy) * W + x * sx + xx]
			g[y * lw + x] = acc / (sx * sy)
	for p in passes:
		var o := PackedFloat32Array()
		o.resize(lw * lh)
		for y in lh:
			var cl := maxf(cos(PI * 0.5 - (y + 0.5) / lh * PI), 0.15)
			var r := clampi(int(1.0 / cl), 1, 6) # wider in x toward the poles: roughly even on the sphere
			for x in lw:
				var acc := 0.0
				var n := 0
				for dx in range(-r, r + 1):
					acc += g[y * lw + (x + dx + lw) % lw]
					n += 1
				acc += g[maxi(y - 1, 0) * lw + x] + g[mini(y + 1, lh - 1) * lw + x]
				o[y * lw + x] = acc / (n + 2)
		g = o
	# back up to full size, bilinear
	var out := PackedFloat32Array()
	out.resize(W * H)
	for y in H:
		var fy := clampf((y + 0.5) / sy - 0.5, 0.0, lh - 1.001)
		var y0 := int(fy)
		var ty := fy - y0
		for x in W:
			var fx := (x + 0.5) / sx - 0.5
			var x0 := int(floor(fx))
			var tx := fx - x0
			var a := lerpf(g[y0 * lw + (x0 + lw) % lw], g[y0 * lw + (x0 + 1) % lw], tx)
			var b := lerpf(g[(y0 + 1) * lw + (x0 + lw) % lw], g[(y0 + 1) * lw + (x0 + 1) % lw], tx)
			out[y * W + x] = lerpf(a, b, ty)
	return out


# ---------------------------------------------------------------- plates

## n plates: centres spread over the sphere, each continental (raised) or oceanic, and per pair whether the edge
## converges (mountains, trenches) or parts (rifts, ridges).
static func _plates(sd: int, n: int, cont: float) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd * 131 + 7
	var cs: Array[Vector3] = []
	for k in n:
		cs.append(Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized())
	for it in 6: # push apart a little, so plates are of mixed but not silly sizes
		for a in n:
			var push := Vector3.ZERO
			for b in n:
				if a != b:
					var d := cs[a] - cs[b]
					push += d.normalized() / maxf(d.length_squared(), 0.02)
			cs[a] = (cs[a] + push * 0.004).normalized()
	var base := PackedFloat32Array()
	var is_cont := []
	for k in n:
		var c := rng.randf() < cont
		is_cont.append(c)
		base.append(rng.randf_range(0.56, 0.7) if c else rng.randf_range(0.18, 0.32))
	var conv := {}
	for a in n:
		for b in range(a + 1, n):
			conv[a * 64 + b] = rng.randf_range(-1.0, 1.0)
	return {"c": cs, "base": base, "cont": is_cont, "conv": conv}


## exp(-e / k) with its point at e = 0 rounded off (same value there, no kink): a ridge, trench or rift along a plate
## edge peaked in a one-texel line on the edge, which drew as a dotted, stair-stepped line once a world was large.
static func _soft_exp(e: float, k: float) -> float:
	var r := 1.0 * k
	return exp(-(sqrt(e * e + r * r) - r) / k)


## The two nearest plates to p, how far p is from their edge (0 on the edge), and how far the second is from being
## overtaken by a third (0 where three plates meet: what the edge between the first two is changes there).
static func _plate_at(pl: Dictionary, p: Vector3) -> Array:
	var cs: Array[Vector3] = pl["c"]
	var b1 := -2.0
	var b2 := -2.0
	var b3 := -2.0
	var i1 := 0
	var i2 := 0
	var i3 := 0
	for k in cs.size():
		var d := p.dot(cs[k])
		if d > b1:
			b3 = b2
			i3 = i2
			b2 = b1
			i2 = i1
			b1 = d
			i1 = k
		elif d > b2:
			b3 = b2
			i3 = i2
			b2 = d
			i2 = k
		elif d > b3:
			b3 = d
			i3 = k
	return [i1, i2, b1 - b2, b2 - b3, i3]


## Heights for a rocky world from its plates. Returns [heights, plate edge distance, convergence at the edge].
func _plate_heights(sd: int, g: Dictionary) -> Array:
	var pl := _plates(sd, int(g.get("plates", 14)), float(g.get("cont", 0.4)))
	var nwp := _noise(sd + 1, 1.1, 3)
	var nwp2 := _noise(sd + 7, 4.5, 2)
	var nh := _noise(sd + 2, 2.2, 6, 0.52)
	var nhw := _noise(sd + 3, 1.6, 3)
	var nr := _noise(sd + 4, 2.0, 4, 0.5)
	var ncont := _noise(sd + 6, 1.3, 4)
	var contk := float(g.get("continents", 0.0))
	var nd := _noise(sd + 5, 9.0, 4, 0.5)
	var mtn := float(g.get("mountains", 0.3))
	var hills := float(g.get("hills", 0.22))
	var hs := PackedFloat32Array()
	hs.resize(W * H)
	var es := PackedFloat32Array()
	es.resize(W * H)
	var cv := PackedFloat32Array()
	cv.resize(W * H)
	var ms := PackedFloat32Array()
	ms.resize(W * H)
	var base: PackedFloat32Array = pl["base"]
	var cs: Array[Vector3] = pl["c"]
	for y in H:
		for x in W:
			var p := _dir(x, y, W, H)
			var pw := _warp(_warp(p, nwp, 0.22), nwp2, 0.035) # the plates' edges wander (the finer warp keeps them from running dead straight)
			var q := _plate_at(pl, pw.normalized())
			var i1: int = q[0]
			var i2: int = q[1]
			var e: float = q[2]
			# Everything below must be continuous across a plate edge (e = 0, where i1 and i2 swap) and where a third
			# plate takes over as i2 (q[3] = 0): a value that jumps there is cut per texel in the map, a straight
			# stair-stepped cliff or colour edge once a world is drawn large (Corvel on the title, 2026-12-23).
			var jn := smoothstep(0.0, 0.04, float(q[3])) # (edge features fade out where three plates meet)
			var b1 := base[i1]
			var b2 := base[i2]
			# shelves and slopes where plates meet: toward a soft mean of the plates by nearness (every plate weighted
			# exp(dot / 0.03), so no swap of nearest, second or third plate makes it jump)
			var pn := pw.normalized()
			var ws := 0.0
			var wb := 0.0
			for k in cs.size():
				var wk := exp((pn.dot(cs[k]) - 1.0) / 0.03)
				ws += wk
				wb += wk * base[k]
			var h := lerpf(wb / maxf(ws, 1e-30), b1, smoothstep(0.0, 0.16, e))
			var c: float = pl["conv"][mini(i1, i2) * 64 + maxi(i1, i2)]
			# hills: warped fbm, stronger on land plates
			var ph := _warp(p, nhw, 0.35)
			var hk := lerpf((float(pl["cont"][i1]) + float(pl["cont"][i2])) * 0.2 + 0.6, 1.0 if pl["cont"][i1] else 0.6, smoothstep(0.0, 0.1, e))
			h += nh.get_noise_3dv(ph) * hills * hk
			# mountain belts along converging edges (ridged, broken up along their length), rifts along parting ones
			var belt := _soft_exp(e, 0.05) * jn
			if c > 0.1:
				var r := 1.0 - absf(nr.get_noise_3dv(ph * 1.3))
				var along := 0.55 + 0.45 * nh.get_noise_3dv(p * 2.7 + Vector3(3, 1, 2))
				var mt := mtn * c * belt * (0.6 + 0.4 * r * r) * along
				h += mt
				ms[y * W + x] = mt / maxf(mtn, 0.01)
				if pl["cont"][i1] != pl["cont"][i2]: # trench on the oceanic side (half of it at the edge itself, from both sides)
					var side := smoothstep(0.0, 0.03, e) * (1.0 if not pl["cont"][i1] else -1.0)
					h -= 0.12 * c * _soft_exp(e, 0.015) * (0.5 + 0.5 * side) * jn
			elif c < -0.1:
				h -= 0.08 * -c * _soft_exp(e, 0.02) * jn
			h += nd.get_noise_3dv(ph * 1.7) * float(g.get("fine", 0.012)) # fine relief
			h += (1.0 - absf(nd.get_noise_3dv(ph * 3.1 + Vector3(2, 0, 5)))) * float(g.get("crags", 0.0)) * (0.3 + belt) # crags, most in the ranges
			h += ncont.get_noise_3dv(ph) * contk # continent-scale shapes not tied to the plates
			hs[y * W + x] = h
			es[y * W + x] = e
			cv[y * W + x] = c
	# normalise to 0..1
	var lo := INF
	var hi := -INF
	for v in hs:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	for j in W * H:
		hs[j] = (hs[j] - lo) / (hi - lo)
	return [hs, es, cv, ms]


# ---------------------------------------------------------------- terra: oceans, continents, biomes

## The biome table, temperature (rows, cold to hot) by moisture (columns, dry to wet), after Whittaker. A look may
## shift greens ("veg") and sands ("sand").
func _biomes(g: Dictionary) -> Array:
	var veg := _c(g.get("veg", Color(0.16, 0.36, 0.16)))
	var sand := _c(g.get("sand", Color(0.86, 0.72, 0.5)))
	var dry_grass := sand.lerp(veg, 0.45)
	return [
		[Color(0.9, 0.92, 0.95), Color(0.9, 0.92, 0.95), Color(0.92, 0.94, 0.97), Color(0.93, 0.95, 0.98)], # ice
		[Color(0.52, 0.5, 0.45), Color(0.47, 0.47, 0.4), Color(0.4, 0.43, 0.35), Color(0.36, 0.4, 0.33)], # tundra
		[sand.lerp(Color(0.55, 0.5, 0.42), 0.6), dry_grass.darkened(0.15), veg.darkened(0.3), veg.darkened(0.42)], # boreal
		[sand.lerp(Color(0.7, 0.6, 0.45), 0.4), dry_grass, veg.lightened(0.05), veg.darkened(0.12)], # temperate
		[sand, sand.lerp(veg, 0.3).lightened(0.05), veg.lerp(dry_grass, 0.25), veg.darkened(0.2)], # hot
	]


static func _table(t: Array, temp: float, moist: float) -> Color:
	var ty := clampf(temp, 0.0, 1.0) * (t.size() - 1)
	var y0 := mini(int(ty), t.size() - 2)
	var mx := clampf(moist, 0.0, 1.0) * 3.0
	var x0 := mini(int(mx), 2)
	var a := (t[y0][x0] as Color).lerp(t[y0][x0 + 1], mx - x0)
	var b := (t[y0 + 1][x0] as Color).lerp(t[y0 + 1][x0 + 1], mx - x0)
	return a.lerp(b, ty - y0)


func _terra(look: Dictionary, g: Dictionary) -> Image:
	var sd := int(look["seed"])
	var r := _plate_heights(sd, g)
	var hs: PackedFloat32Array = r[0]
	var mf: PackedFloat32Array = r[3]
	var level := _level(hs, float(look.get("sea", 0.6)))
	var sl := _slopes(hs)
	var sea := PackedFloat32Array()
	sea.resize(W * H)
	for j in W * H:
		sea[j] = 1.0 if hs[j] < level else 0.0
	var near_sea := _blur_field(sea, 10)
	var table := _biomes(g)
	var nm := _noise(sd + 20, 2.0, 5)
	var nmw := _noise(sd + 21, 1.4, 3)
	var nt := _noise(sd + 22, 3.0, 4)
	var nf := _noise(sd + 23, 14.0, 3)
	var deep := _c(g.get("sea_deep", look.get("sea_deep", Color(0.02, 0.08, 0.2))))
	var shallow := _c(g.get("sea_shallow", look.get("sea_shallow", Color(0.1, 0.45, 0.55))))
	var shelf := _c(g.get("shelf", shallow.lightened(0.25)))
	var warm := float(g.get("warm", 0.0)) # whole-world temperature shift
	var wet := float(g.get("wet", 0.0))
	var rock := _c(g.get("rock", Color(0.42, 0.38, 0.34)))
	var cols := PackedColorArray()
	cols.resize(W * H)
	var liq := PackedFloat32Array()
	liq.resize(W * H)
	for y in H:
		for x in W:
			var j := y * W + x
			var p := _dir(x, y, W, H)
			var h := hs[j]
			var hl := maxf(h - level, 0.0) / maxf(1.0 - level, 0.01)
			var lat := absf(p.y)
			var pw := _warp(p, nmw, 0.3)
			var temp := 1.08 - 1.15 * pow(lat, 1.35) - 0.75 * hl + 0.09 * nt.get_noise_3dv(pw) + warm
			# wet near the sea and in the rising belts (equator, ~60 degrees), dry in the sinking ones (~30, poles)
			var la := asin(lat)
			var moist := 0.5 * near_sea[j] + 0.3 + 0.32 * nm.get_noise_3dv(pw) + float(g.get("belts", 0.2)) * cos(la * 6.0) + wet
			moist -= 0.25 * smoothstep(0.1, 0.5, hl) # inland highs dry out
			var col := _table(table, temp, moist)
			col = col * (1.0 + 0.06 * nf.get_noise_3dv(pw * 1.3))
			# mountains: rock on steep slopes and the heights, snow above a line set by temperature
			var mk := smoothstep(0.15, 0.6, mf[j]) * smoothstep(level, level + 0.05, h)
			col = col.lerp(rock * (0.9 + 0.12 * nf.get_noise_3dv(p * 2.0)), clampf(mk * 0.75 + smoothstep(0.55, 0.85, hl) * 0.5, 0.0, 0.85))
			col = col.lerp(Color(0.94, 0.95, 0.98), smoothstep(0.55, 0.85, mf[j] + 0.25 * (0.5 - temp)) * mk)
			col = col * _hill(hs, x, y, float(g.get("relief", 0.0))) if h >= level else col
			var a := 0.0
			if level >= 0.0:
				var cb := smoothstep(level + COAST, level - COAST, h)
				if cb > 0.0:
					var depth := maxf(level - h, 0.0) / maxf(level, 0.01)
					var sc := shelf.lerp(shallow, smoothstep(0.0, 0.03, depth)).lerp(deep, smoothstep(0.0, 0.18, depth))
					sc = sc * (1.0 + 0.05 * nm.get_noise_3dv(p * 3.0))
					col = col.lerp(sc, cb)
					a = cb
				# sea ice where the sea is cold enough
				var ice := smoothstep(0.08, -0.04, temp) * a
				col = col.lerp(Color(0.9, 0.93, 0.97) * (0.95 + 0.05 * nf.get_noise_3dv(p * 1.5)), ice)
				a *= 1.0 - ice
			cols[j] = col
			liq[j] = a
	return _pack(cols, liq)


# ---------------------------------------------------------------- ice worlds

## Frozen worlds: ice sheets (snow on the heights, old blue glacier ice lower down), dark open seas in the deepest
## basins with ice floes at their edges, ranges of bare rock along converging plate edges, crevasse bands parallel
## to the ranges (not a net), wind-scoured blue-ice fields, and dirtier ice toward the equator.
func _ice(look: Dictionary, g: Dictionary) -> Image:
	var sd := int(look["seed"])
	var r := _plate_heights(sd, g)
	var hs: PackedFloat32Array = r[0]
	var es: PackedFloat32Array = r[1]
	var cv: PackedFloat32Array = r[2]
	var mf: PackedFloat32Array = r[3]
	# the open seas follow a smoothed height with a little of the detail back: the raw one made blotchy leads
	var hsm := _blur_field(hs, 2)
	var hc := PackedFloat32Array()
	hc.resize(W * H)
	for j in W * H:
		hc[j] = lerpf(hsm[j], hs[j], 0.15)
	var level := _level(hc, float(look.get("sea", 0.1)))
	var sl := _slopes(hs)
	var land: Array = look["land"]
	var ngl := _noise(sd + 34, 7.0, 3)
	var deep := _c(look.get("sea_deep", Color(0.03, 0.08, 0.2)))
	var shallow := _c(look.get("sea_shallow", Color(0.12, 0.3, 0.45)))
	var blue := _c(g.get("blue_ice", Color(0.45, 0.68, 0.86)))
	var rock := _c(g.get("rock", Color(0.3, 0.31, 0.34)))
	var nb := _noise(sd + 30, 1.6, 4)
	var nbw := _noise(sd + 31, 1.2, 3)
	var nf := _noise(sd + 32, 11.0, 3)
	var nfl := _noise(sd + 33, 26.0, 2)
	var nlc := _noise(sd + 35, 1.8, 1) # leads: a crack network from ridged noise at two scales
	var nlc2 := _noise(sd + 36, 4.5, 1)
	var nlw := _noise(sd + 37, 1.4, 2) # their width and where they fade
	var fracs: Array = _fracture_set(sd, int(g.get("leads_n", 0)), float(g.get("lead_w", 0.008)), float(g.get("leads_open", 0.25)))
	var px := PI / H
	var cols := PackedColorArray()
	cols.resize(W * H)
	var liq := PackedFloat32Array()
	liq.resize(W * H)
	for y in H:
		for x in W:
			var j := y * W + x
			var p := _dir(x, y, W, H)
			var h := hs[j]
			var hl := maxf(h - level, 0.0) / maxf(1.0 - level, 0.01)
			var lat := absf(p.y)
			var pw := _warp(p, nbw, 0.4)
			# snow on the heights and the poles, blue ice in the lowlands and where the wind scours it
			var scour := smoothstep(0.05, 0.35, nb.get_noise_3dv(pw)) * (1.0 - smoothstep(0.5, 0.85, lat))
			var snow := clampf(smoothstep(0.1, 0.55, hl) + smoothstep(0.55, 0.85, lat) - scour, 0.0, 1.0)
			var col := _ramp(land, 0.35 + 0.6 * snow + 0.05 * nf.get_noise_3dv(pw))
			col = col.lerp(blue, scour * 0.75 * (1.0 - smoothstep(0.6, 0.9, hl)))
			col = col.lerp(Color(0.62, 0.6, 0.56), 0.18 * (1.0 - smoothstep(0.0, 0.45, lat)) * smoothstep(0.2, 0.5, nb.get_noise_3dv(p * 2.3))) # dust on the low latitudes
			# ranges: rock showing on steep slopes along converging edges
			var range_k := smoothstep(0.35, 0.8, mf[j]) * (0.6 + 0.4 * smoothstep(-0.1, 0.3, nf.get_noise_3dv(p * 1.3)))
			col = col.lerp(rock * (0.85 + 0.2 * nf.get_noise_3dv(p * 1.7)), range_k * 0.8)
			# crevasses: thin bands parallel to the ranges near them, broken up along their length
			if cv[j] > 0.15 and es[j] < 0.12:
				var band := pow(0.5 + 0.5 * sin(es[j] * 520.0 + nf.get_noise_3dv(p) * 3.0), 10.0)
				var breaks := smoothstep(0.1, 0.4, nfl.get_noise_3dv(pw))
				col = col.lerp(blue.darkened(0.35), band * breaks * 0.55 * (1.0 - es[j] / 0.12))
			# glaciers: blue tongues flowing off the ranges, streaked along their flow
			var gl := smoothstep(0.08, 0.3, mf[j]) * smoothstep(0.75, 0.4, mf[j])
			var flow := 1.0 - absf(ngl.get_noise_3dv(_warp(p, nbw, 0.15) * Vector3(1.0, 1.0, 1.0)))
			col = col.lerp(blue.lightened(0.1), gl * smoothstep(0.75, 0.95, flow) * 0.7)
			# blue shading in the snow: broad wind-packed tones
			col = col.lerp(blue.lightened(0.25), float(g.get("snow_blue", 0.0)) * smoothstep(-0.25, 0.45, nb.get_noise_3dv(p * 0.7 + Vector3(3, 0, 8))))
			# smooth ice plains: wide areas where the relief and grain are laid flat by snow (all-over wrinkling read as one texture)
			var plain := float(g.get("plains", 0.0)) * smoothstep(-0.05, 0.3, nb.get_noise_3dv(p * 0.9 + Vector3(7, 3, 1))) * (1.0 - range_k)
			col = col.lerp(Color(0.9, 0.93, 0.97).lerp(blue, 0.12), plain * 0.45)
			col = col * _hill(hs, x, y, float(g.get("relief", 0.0)) * (1.0 - 0.85 * plain))
			var a := 0.0
			if level >= 0.0:
				h = hc[j]
				var cb := smoothstep(level + COAST, level - COAST, h)
				# leads: long open water along parting plate edges, broken along their length
				var lw := float(g.get("leads", 0.0))
				var lead_v := 0.0
				if cb > 0.0:
					var depth := maxf(level - h, 0.0) / maxf(level, 0.01)
					depth = maxf(depth, 0.3 * smoothstep(0.4, 0.8, lead_v)) # leads are open water, not shore ice
					var sc := shallow.lerp(deep, smoothstep(0.0, 0.35, depth))
					# floes and grease ice at the edges of the open water
					var floe := smoothstep(0.06, 0.0, depth) * 0.8 # a clean rim of grease ice and floes along the coast
					sc = sc.lerp(Color(0.85, 0.9, 0.95), floe * 0.8)
					# pressure ridges: thin bright lines where the pack ice is pushed together, off the coasts
					var pr := pow(1.0 - absf(ngl.get_noise_3dv(p * 2.2 + Vector3(4, 4, 0))), 14.0) * smoothstep(0.35, 0.05, depth)
					sc = sc.lerp(Color(0.9, 0.94, 0.98), pr * 0.7)
					floe = maxf(floe, pr * 0.7)
					# most of the sea is frozen over: smooth grey-blue sea ice, open water only in the deepest middles and
					# along the leads (dark round basins read as blobs)
					var open := maxf(smoothstep(float(g.get("open_at", 0.5)), 0.85, depth), smoothstep(0.4, 0.8, lead_v))
					var sea_ice := blue.lerp(Color(0.86, 0.9, 0.95), 0.55) * (0.97 + 0.03 * nf.get_noise_3dv(p * 0.8))
					# leads skin over: dark grey-blue new ice in the narrow parts, open water only where they are wide
					sc = sc.lerp(Color(0.3, 0.4, 0.5), smoothstep(0.2, 0.6, lead_v) * (0.75 - 0.35 * smoothstep(-0.2, 0.5, nlw.get_noise_3dv(p * 3.0))))
					sc = sea_ice.lerp(sc, open)
					floe = maxf(floe, 1.0 - open)
					col = col.lerp(sc, cb)
					a = cb * (1.0 - floe)
			if not fracs.is_empty():
				var fv := _fractures(fracs, p, px)
				if fv.x > 0.0:
					# new ice: blue-grey, low contrast; near-black only in the open middles of a few
					var lc := col.lerp(Color(0.42, 0.52, 0.62), 0.75).lerp(deep, fv.y)
					col = col.lerp(lc, fv.x)
					a = maxf(a, fv.x * fv.y)
			cols[j] = col
			liq[j] = a
	return _pack(cols, liq)


## Fractures as arcs of great circles (as Europa's lineae and Arctic leads run): a few long main ones crossing the
## globe with shorter side cracks off them; each tapers from its widest middle to hairlines at both ends, with a
## slight zigzag (angular, not curly). Angular distance, so nothing pinches at the poles. Each arc:
## [n, a, b, start, length, width, zig_amp, zig_freq, zig_phase, open].
func _fracture_set(sd: int, n_main: int, w_main: float, open_share: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd * 53 + 19
	var out := []
	for i in n_main:
		var n := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var arc := _arc(n, rng.randf() * TAU, rng.randf_range(1.4, 2.8), w_main * rng.randf_range(0.6, 1.0), rng, rng.randf() < open_share)
		out.append(arc)
		for k in rng.randi_range(3, 6):
			# a side crack from a point on the main one, leaving at 35-80 degrees
			var th := float(arc[3]) + float(arc[4]) * rng.randf_range(0.1, 0.9)
			var q: Vector3 = (arc[1] as Vector3) * cos(th) + (arc[2] as Vector3) * sin(th)
			var tang: Vector3 = -(arc[1] as Vector3) * sin(th) + (arc[2] as Vector3) * cos(th)
			var turn := deg_to_rad(rng.randf_range(35.0, 80.0)) * (1.0 if rng.randf() < 0.5 else -1.0)
			var d := tang.rotated(q, turn)
			var cn := q.cross(d).normalized()
			# its plane basis starts at q, so the crack runs out from the parent
			var ca := q
			var cbv := cn.cross(ca).normalized()
			if cbv.dot(d) < 0.0:
				cbv = -cbv
			var len := rng.randf_range(0.2, 0.7)
			out.append([cn, ca, cbv, -len * 0.08, len, w_main * rng.randf_range(0.25, 0.45), 0.003, rng.randf_range(8.0, 16.0), rng.randf(), false])
	return out


func _arc(n: Vector3, start: float, length: float, w: float, rng: RandomNumberGenerator, open: bool) -> Array:
	var a := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var b := n.cross(a).normalized()
	return [n, a, b, start, length, w, rng.randf_range(0.002, 0.005), rng.randf_range(5.0, 11.0), rng.randf(), open]


## Coverage (x) and openness (y) of the fractures at p; px is one texel's angle.
func _fractures(fr: Array, p: Vector3, px: float) -> Vector2:
	var cov := 0.0
	var opn := 0.0
	for f in fr:
		var dn: float = p.dot(f[0])
		if absf(dn) > 0.02:
			continue
		var th := atan2(p.dot(f[2]), p.dot(f[1]))
		var tt := wrapf(th - float(f[3]), -PI, PI) / float(f[4])
		if tt < 0.0 or tt > 1.0:
			continue
		# zigzag: a triangle wave across the line
		var zz := absf(fposmod(tt * float(f[4]) * float(f[7]) + float(f[8]), 1.0) * 2.0 - 1.0) * 2.0 - 1.0
		var d := absf(dn - float(f[6]) * zz)
		var w := float(f[5]) * pow(sin(PI * tt), 0.8)
		var c := clampf((w + px * 0.6 - d) / px, 0.0, 1.0) * clampf(2.0 * w / px + 0.15, 0.0, 1.0)
		if c > cov:
			cov = c
			opn = smoothstep(0.5, 0.9, w / float(f[5])) * c if bool(f[9]) else 0.0
	return Vector2(cov, opn)


# ---------------------------------------------------------------- lava worlds

## Molten worlds: black basalt plates; glowing rifts along parting plate edges and crust melting at converging ones;
## lava seas in the low basins; shield volcanoes with glowing calderas and flows running down their flanks; crust
## cooling from orange through red to black away from the heat; grey ash fields downwind.
func _lava(look: Dictionary, g: Dictionary) -> Image:
	var sd := int(look["seed"])
	var r := _plate_heights(sd, g)
	var hs: PackedFloat32Array = r[0]
	var es: PackedFloat32Array = r[1]
	var cv: PackedFloat32Array = r[2]
	var level := _level(hs, float(look.get("sea", 0.08)))
	var land: Array = look["land"]
	var hot := _c(look.get("sea_shallow", Color(1.0, 0.75, 0.3)))
	var lava := _c(look.get("sea_deep", Color(1.0, 0.42, 0.06)))
	var ash := _c(g.get("ash", Color(0.32, 0.3, 0.29)))
	var nf := _noise(sd + 40, 8.0, 4)
	var na := _noise(sd + 41, 1.8, 4)
	var naw := _noise(sd + 42, 1.3, 3)
	var nfl := _noise(sd + 43, 5.0, 3)
	var ncell := _cells(sd + 44, 7.0) # crust plates on the lava seas
	var ncell2 := _cells(sd + 45, 22.0) # and finer cracks in them
	# volcanoes
	var rng := RandomNumberGenerator.new()
	rng.seed = sd * 17 + 5
	var vols := []
	for k in int(g.get("volcanoes", 10)):
		vols.append([Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized(), rng.randf_range(0.05, 0.13), rng.randi_range(5, 11), rng.randf() * TAU])
	var cols := PackedColorArray()
	cols.resize(W * H)
	var liq := PackedFloat32Array()
	liq.resize(W * H)
	for y in H:
		for x in W:
			var j := y * W + x
			var p := _dir(x, y, W, H)
			var h := hs[j]
			var hl := maxf(h - level, 0.0) / maxf(1.0 - level, 0.01)
			var pw := _warp(p, naw, 0.35)
			var heat := 0.0
			var flank := 0.0
			# rifts: parting edges glow along a thin, wandering line, with a cooling halo
			if cv[j] < -0.05:
				var w := 0.006 + 0.012 * (0.5 + 0.5 * nfl.get_noise_3dv(p * 2.0))
				heat = maxf(heat, _soft_exp(es[j], w) * smoothstep(-0.05, -0.35, cv[j]))
			elif cv[j] > 0.3:
				heat = maxf(heat, 0.45 * _soft_exp(es[j], 0.01) * smoothstep(0.0, 0.4, nfl.get_noise_3dv(p * 3.0)))
			# volcanoes: caldera glow and radial flows
			for v in vols:
				var c: Vector3 = v[0]
				var rad: float = v[1]
				var ang := acos(clampf(p.dot(c), -1.0, 1.0))
				if ang > rad * 2.2:
					continue
				var u := ang / rad
				var cal := smoothstep(0.2, 0.1, u)
				var side := c.cross(Vector3.UP if absf(c.y) < 0.9 else Vector3.RIGHT).normalized()
				var fwd := c.cross(side)
				var t := atan2(p.dot(fwd), p.dot(side)) + float(v[3])
				# flows: narrow, wandering, hottest near the vent and cooling to red down the flank
				var flows := pow(maxf(sin(t * float(v[2]) + nfl.get_noise_3dv(p * 4.0) * 3.0 + u * 2.0), 0.0), 40.0) * smoothstep(1.7, 0.3, u) * smoothstep(0.1, 0.25, u)
				heat = maxf(heat, maxf(cal, flows * lerpf(0.85, 0.45, smoothstep(0.3, 1.6, u))))
				flank = maxf(flank, smoothstep(1.5, 0.4, u))
				hl += 0.25 * smoothstep(1.4, 0.2, u) * (1.0 - cal * 0.6)
			# crust: black and dark brown basalt, ash fields
			var col := _ramp(land, clampf(0.3 + hl * 0.6 + 0.1 * nf.get_noise_3dv(pw * 0.5), 0.0, 1.0)) * float(g.get("crust_lift", 1.0))
			col = col.lerp(ash, 0.6 * smoothstep(0.15, 0.45, na.get_noise_3dv(pw)))
			col = col * _hill(hs, x, y, float(g.get("relief", 0.0)))
			# volcano flanks: black glassy rock
			col = col.lerp(Color(0.05, 0.04, 0.04), flank * 0.75)
			# heat graded white-yellow (hottest) through orange and deep red to the crust
			var a := smoothstep(0.25, 0.7, heat)
			col = col.lerp(_heat_col(heat), smoothstep(0.05, 0.45, heat))
			if level >= 0.0:
				var cb := smoothstep(level + COAST, level - COAST, h)
				if cb > 0.0:
					var depth := maxf(level - h, 0.0) / maxf(level, 0.01)
					# a lava sea under a cooled crust of plates: bright only along their cracks and at the shore
					# plates warped hard and their cracks broken along their length, so it reads as torn crust, not a net
					var e1 := ncell.get_noise_3dv(_warp(p, naw, 0.3))
					var e2 := ncell2.get_noise_3dv(_warp(p, nfl, 0.05))
					var open := smoothstep(-0.25, 0.25, nfl.get_noise_3dv(p * 2.5))
					var crack := maxf((1.0 - smoothstep(0.0, 0.05 + 0.06 * open, e1 + 1.0)) * (0.35 + 0.65 * open), 0.45 * (1.0 - smoothstep(0.0, 0.04, e2 + 1.0)) * open)
					var shore := exp(-depth / 0.05)
					var sh := maxf(shore * 0.95, crack * lerpf(0.9, 0.55, smoothstep(0.1, 0.6, depth)))
					var crust := Color(0.09, 0.05, 0.04).lerp(Color(0.25, 0.07, 0.03), smoothstep(0.3, 0.7, nf.get_noise_3dv(p * 1.5) + 0.5) * 0.6)
					var sc := crust.lerp(_heat_col(sh), smoothstep(0.1, 0.5, sh))
					col = col.lerp(sc, cb)
					a = maxf(a, cb * smoothstep(0.25, 0.7, sh))
			cols[j] = col
			liq[j] = a
	return _pack(cols, liq)


# ---------------------------------------------------------------- desert (the spice worlds)

## Deserts: ergs (dune seas) in the basins, their ridges running across the wind of their latitude belt, wavelength
## and shape varying from erg to erg (long linear dunes, crescent fields, big star-dune mounds); rock massifs on the
## raised plates, cut by branching canyons; dark gravel plains (reg) between; pale salt pans in the lowest hollows;
## dust streaks blown off the massifs.
func _desert(look: Dictionary, g: Dictionary) -> Image:
	var sd := int(look["seed"])
	var r := _plate_heights(sd, g)
	var hs: PackedFloat32Array = r[0]
	var sl := _slopes(hs)
	var land: Array = look["land"]
	var dust := _c(look.get("dust", Color(0.6, 0.25, 0.08)))
	var rockc := _c(g.get("rock", Color(0.34, 0.14, 0.07)))
	var salt := _c(g.get("salt", Color(0.95, 0.86, 0.72)))
	var irid := float(look.get("iridescent", 0.0))
	var ne := _noise(sd + 50, 1.7, 4)
	var new_ := _noise(sd + 51, 1.2, 3)
	var nd := _noise(sd + 52, 4.0, 3)
	var nf := _noise(sd + 53, 18.0, 3)
	var ncan := _noise(sd + 54, 4.5, 5)
	var ncw := _noise(sd + 55, 3.0, 3)
	var nerg := _noise(sd + 56, 1.0, 2) # the ergs' outline: only two octaves, so it stays big and calm
	var nkind := _noise(sd + 57, 1.1, 2) # which kind of dunes each erg has
	var ntone := _noise(sd + 59, 1.6, 2) # and its tone
	var nstar := FastNoiseLite.new() # star dunes: scattered peaks
	nstar.seed = sd + 58
	nstar.noise_type = FastNoiseLite.TYPE_CELLULAR
	nstar.frequency = float(g.get("star_f", 26.0))
	nstar.fractal_type = FastNoiseLite.FRACTAL_NONE
	nstar.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	nstar.cellular_jitter = 1.0
	var cols := PackedColorArray()
	cols.resize(W * H)
	var liq := PackedFloat32Array()
	liq.resize(W * H)
	# heights as percentiles, for the regions
	var lo_pan := _level(hs, 0.03)
	# massifs and pans from a smoothed height: on the raw one every hilltop crossed the line, in wormy patches
	var hsm := _blur_field(hs, 3)
	var massif_lv := _level(hsm, float(g.get("massif_at", 0.84)))
	lo_pan = _level(hsm, float(g.get("pans", 0.03)))
	# v4 (2026-12-22, the coordinator's review: "camouflage blobs", "corduroy" dunes): massif edges eroded by valleys
	# and noise, ergs with tongues blown along the wind, crests bent by a slow wind field and forking, fans of gravel
	# below the massifs, fine grain everywhere
	var nmas := _noise(sd + 60, 9.0, 4)
	var ntong := _noise(sd + 61, 2.4, 5)
	var nwind := _noise(sd + 62, 0.9, 2)
	var nsp := _noise(sd + 63, 1.8, 3)
	var ngr := _noise(sd + 64, 40.0, 3)
	var hsl := _blur_field(hs, 1)
	var mas := PackedFloat32Array()
	mas.resize(W * H)
	var erode := float(g.get("erode", 0.6))
	for y in H:
		for x in W:
			var j := y * W + x
			var p := _dir(x, y, W, H)
			var e := 0.02 * nmas.get_noise_3dv(p) + erode * (hs[j] - hsl[j])
			mas[j] = smoothstep(massif_lv - 0.004, massif_lv + 0.01, hsm[j] + e)
	var fan := _blur_field(mas, 3)
	var rift: Array = g.get("rift", [])
	var rax := Vector3.ZERO
	var rmid := Vector3.ZERO
	if not rift.is_empty():
		var la := deg_to_rad(float(rift[0]))
		var lo := deg_to_rad(float(rift[1]))
		rax = Vector3(cos(la) * sin(lo), sin(la), cos(la) * cos(lo))
		rmid = rax.cross(Vector3.UP).normalized()
	var terr := float(g.get("terraces", 0.0))
	# glass and embers (Solferine, 2026-12-23): "glass" sharpens the crests into a pale gleam over near-black troughs;
	# "veins" draws thin broken curling fissures glowing ember red (their share goes in the liquid channel, so a look
	# with "liquid": "lava" lights them on the night side too) and "specks" a few hot pinpoints
	var glass := float(g.get("glass", 0.0))
	var gleam := _c(g.get("gleam", Color(1.0, 0.45, 0.45)))
	var veins := float(g.get("veins", 0.0))
	var vein_w := float(g.get("vein_w", 0.035))
	var hot := _c(g.get("hot", Color(1.0, 0.12, 0.06)))
	var pale := _c(g.get("pale", Color(1.0, 0.65, 0.35)))
	var nvein := _noise(sd + 70, float(g.get("vein_f", 2.2)), 4)
	var nvwarp := _noise(sd + 71, 1.4, 3)
	var nbreak := _noise(sd + 72, 5.0, 3)
	var nspeck := FastNoiseLite.new()
	nspeck.seed = sd + 73
	nspeck.noise_type = FastNoiseLite.TYPE_CELLULAR
	nspeck.frequency = float(g.get("speck_f", 40.0))
	nspeck.fractal_type = FastNoiseLite.FRACTAL_NONE
	nspeck.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	var nspeck_on: FastNoiseLite = nspeck.duplicate() # the same cells read as one value each: only a few get a speck
	nspeck_on.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	var specks := float(g.get("specks", 0.0))
	for y in H:
		for x in W:
			var j := y * W + x
			var p := _dir(x, y, W, H)
			var h := hs[j]
			var pw := _warp(p, new_, 0.4)
			var lat := asin(p.y)
			var massif := mas[j]
			# ergs: a fractal outline stretched along the wind, so the edges run out in tongues and streamers
			var pt := Vector3(p.x, p.y * 2.6, p.z)
			var ev := nerg.get_noise_3dv(p + (pw - p) * 0.25) + 0.3 * ntong.get_noise_3dv(pt) + float(g.get("erg", 0.15)) \
					+ 0.08 * nf.get_noise_3dv(Vector3(p.x, p.y * 5.0, p.z) * 0.5)
			var erg := smoothstep(-0.12, 0.08, ev) * (1.0 - massif)
			var deep := smoothstep(0.0, 0.3, ev) * (1.0 - massif)
			var dune_k := smoothstep(1.15, 0.9, absf(lat))
			# crests: lines of latitude bent by a slow wind field, spacing varying, two offset sets that fork into each
			# other, fading out toward the sea's edge
			var q := _warp(p, nwind, float(g.get("bend", 0.09))).normalized()
			var n_l := float(g.get("draa_n", 26))
			var ph := n_l * 2.0 * asin(clampf(q.y, -1.0, 1.0)) + 4.0 * nsp.get_noise_3dv(p)
			var ra := 0.5 + 0.5 * sin(ph)
			var rb := 0.5 + 0.5 * sin(ph + PI + 2.5 * nd.get_noise_3dv(p * 1.5))
			# long ridges: ends and forks change over hundreds of km, not every few crests
			var ends := smoothstep(-0.35, 0.1, nd.get_noise_3dv(Vector3(p.x, p.y * 0.4, p.z) * 0.8 + Vector3(5, 1, 0)))
			var fork := smoothstep(0.05, 0.35, nd.get_noise_3dv(Vector3(p.x, p.y * 0.4, p.z) * 0.7 + Vector3(4, 0, 1)))
			var strength := smoothstep(0.0, 0.6, deep) * dune_k * (0.45 + 0.55 * smoothstep(-0.4, 0.4, nsp.get_noise_3dv(p * 2.0 + Vector3(9, 9, 0))))
			var crest := maxf(pow(ra, 3.5) * ends, pow(rb, 3.5) * fork * (1.0 - 0.6 * ends))
			var lit := 0.5 + 0.5 * cos(ph) # the side facing the sun
			var corridor := smoothstep(0.55, 0.0, ra) * (0.5 + 0.5 * ends) * (1.0 - fork * 0.6)
			# star dunes only deep in the sea, small and soft
			var kind := nkind.get_noise_3dv(p)
			var star_k := smoothstep(-0.12, -0.3, kind) * smoothstep(0.4, 0.8, deep)
			var sv := nstar.get_noise_3dv(_warp(p, nd, 0.01))
			var peak := smoothstep(-0.6, -0.95, sv) * star_k
			var dune := (crest * (0.6 + 0.4 * lit) * (1.0 - star_k) + peak * 0.5) * strength
			var dark := corridor * (1.0 - star_k) * strength
			var tone := float(g.get("tone", 0.6)) + float(g.get("tone_k", 0.18)) * ntone.get_noise_3dv(p) \
					+ 0.03 * nd.get_noise_3dv(p * 1.5) + 0.02 * ngr.get_noise_3dv(p)
			var sand := _ramp(land, clampf(tone + float(g.get("dune_k", 0.2)) * dune - float(g.get("slip_k", 0.2)) * dark, 0.0, 1.0))
			# gravel plains (reg): the same sand family a few shades down, with fine grain and broad mottling
			var reg := _ramp(land, float(g.get("reg", 0.5)) + 0.06 * ntone.get_noise_3dv(p * 2.0 + Vector3(1, 7, 3))).lerp(dust, 0.2) \
					* (0.94 + 0.05 * nd.get_noise_3dv(p * 0.8) + 0.04 * ngr.get_noise_3dv(p) + 0.03 * nf.get_noise_3dv(p))
			# alluvial fans: darker gravel spreading out from the massifs' feet, streaked
			var fr := clampf(fan[j] * 1.8 - massif, 0.0, 1.0) * (0.6 + 0.4 * absf(nf.get_noise_3dv(p * 0.7)))
			reg = reg.lerp(rockc.lerp(reg, 0.55), fr * 0.7)
			var col := reg.lerp(sand, clampf(erg * 1.2, 0.0, 1.0))
			# massifs: dark layered rock, canyons cutting through them (branching from warped ridged noise, only here)
			if massif > 0.0:
				var rk := rockc.lerp(dust, 0.2 + 0.2 * ne.get_noise_3dv(pw * 2.0)) * (0.92 + 0.1 * nf.get_noise_3dv(pw * 0.6))
				if terr > 0.0:
					# layered plateaus: strata as contour bands, a bright cap rock on each step
					var band := fposmod(h * terr + 0.3 * ne.get_noise_3dv(p * 3.0), 1.0)
					rk *= 0.86 + 0.2 * smoothstep(0.0, 0.12, band) * smoothstep(0.5, 0.2, band)
				var cp := _warp(p, ncw, 0.25)
				var cr := 1.0 - absf(ncan.get_noise_3dv(cp))
				var ca := float(g.get("canyon_at", 0.95))
				var canyon := smoothstep(ca, ca + 0.04, cr) * smoothstep(0.1, 0.35, ncw.get_noise_3dv(p * 1.2))
				rk = rk * _hill(hs, x, y, float(g.get("relief", 0.0)))
				rk = rk.lerp(sand.darkened(0.3), canyon)
				col = col.lerp(rk, massif)
			# a great rift (a signature canyon system, after Valles Marineris): a warped arc of a great circle, varying
			# width, a dark floor with sand, bright rims, side canyons branching off
			if rax != Vector3.ZERO:
				var wq := _warp(p, ncw, 0.04)
				var d := absf(wq.dot(rax))
				var along := smoothstep(0.1, 0.45, wq.dot(rmid))
				var w := float(rift[2]) * (0.5 + 0.8 * smoothstep(-0.3, 0.5, nsp.get_noise_3dv(p * 1.3)))
				var side := smoothstep(0.9, 0.97, 1.0 - absf(ncan.get_noise_3dv(_warp(p, ncw, 0.3) * 1.6))) * smoothstep(w * 5.0, w, d)
				var rf := maxf(smoothstep(w, w * 0.4, d), side * 0.8) * along
				var rim := smoothstep(w * 1.8, w * 1.05, d) * (1.0 - smoothstep(w * 1.05, w * 0.8, d)) * along
				col = col * (1.0 + 0.18 * rim)
				var floor_c := rockc.darkened(0.35).lerp(sand.darkened(0.15), 0.35 * smoothstep(0.0, 0.4, nd.get_noise_3dv(p * 6.0)))
				col = col.lerp(floor_c * _hill(hs, x, y, float(g.get("relief", 0.0)) * 1.5), rf)
			# salt pans in the lowest hollows
			var pan_h := hsm[j] + 0.012 * nmas.get_noise_3dv(p * 0.7) + 0.5 * (hs[j] - hsl[j])
			col = col.lerp(salt * (0.93 + 0.07 * nf.get_noise_3dv(p * 2.0)), smoothstep(lo_pan + 0.006, lo_pan - 0.006, pan_h) * 0.6)
			# polar frost (a thin seasonal cap)
			var frost := float(g.get("frost", 0.0))
			if frost > 0.0:
				col = col.lerp(Color(0.94, 0.92, 0.9), frost * smoothstep(1.2, 1.45, absf(lat) + 0.1 * nf.get_noise_3dv(p * 1.5)))
			# dust blown off the massifs, streaking downwind
			var streak := smoothstep(-0.1, 0.4, nerg.get_noise_3dv(Vector3(p.x, p.y * 4.0, p.z) * 1.3))
			col = col.lerp(dust, 0.12 * streak * (1.0 - massif))
			if irid > 0.0:
				# grains that turn the light: crests toward teal and violet by the dune's phase
				var hue := 0.5 + 0.5 * sin(ph * 0.5 + nd.get_noise_3dv(pw) * 4.0)
				var tint := Color(0.2, 0.95, 0.9).lerp(Color(0.72, 0.4, 1.0), hue)
				col = col.lerp(col * tint * 1.6, irid * erg * (0.25 + 0.35 * dune))
			var ember := 0.0
			if glass > 0.0:
				# smooth dark glass: troughs pulled toward black, a thin bright sheen on each crest's lit side
				col = col.lerp(col * 0.55, glass * dark * 0.8)
				col = col.lerp(gleam, glass * pow(crest, 9.0) * lit * strength * 0.55)
			if veins > 0.0:
				# fissures: where a curled, warped field crosses zero, thin and broken, more in the low dark ground
				var vq := _warp(_warp(p, nvwarp, 0.5), nwind, 0.3)
				var f := absf(nvein.get_noise_3dv(vq))
				var line := smoothstep(vein_w, vein_w * 0.25, f)
				var keep := smoothstep(-0.15, 0.25, nbreak.get_noise_3dv(vq * 1.3))
				var low := 0.55 + 0.45 * (1.0 - massif)
				ember = clampf(line * keep * low * veins, 0.0, 1.0)
				var core := smoothstep(vein_w * 0.45, 0.0, f) * keep
				col = col.lerp(hot.lerp(pale, core * 0.5), ember)
			if specks > 0.0:
				var sp := smoothstep(0.014, 0.004, nspeck.get_noise_3dv(p)) * (1.0 if nspeck_on.get_noise_3dv(p) > 0.993 else 0.0) * smoothstep(1.35, 1.0, absf(lat))
				sp *= specks
				col = col.lerp(pale, sp)
				ember = maxf(ember, sp)
			cols[j] = col
			liq[j] = ember
	return _pack(cols, liq)


# ---------------------------------------------------------------- gas and ice giants

## Belts and zones of uneven width, turbulent band edges, festoons off belt edges, ovals of several sizes with
## turning insides, mottled polar regions. g: bands (count), contrast, turb, festoons, ovals [[lat, lon, size, kind]],
## polar (latitude where the polar region starts), hood (an ice giant's bright polar cap), palette from look.land.
func _giant(look: Dictionary, g: Dictionary) -> Image:
	var sd := int(look["seed"])
	var rng := RandomNumberGenerator.new()
	rng.seed = sd * 23 + 11
	var land: Array = look["land"]
	var n_bands := int(g.get("bands", 20))
	var contrast := float(g.get("contrast", 1.0))
	var turb := float(g.get("turb", 1.0))
	var fest := float(g.get("festoons", 1.0))
	var polar := deg_to_rad(float(g.get("polar", 62.0)))
	var hood := float(g.get("hood", 0.0))
	var polar_col := _c(g.get("polar_col", (land[1] as Color).lerp(Color(0.55, 0.6, 0.68), 0.5)))
	# band edges in latitude: uneven widths, a broad equatorial zone, narrower bands toward the poles
	var edges := PackedFloat32Array()
	var ws := PackedFloat32Array()
	var tot := 0.0
	for k in n_bands:
		var w := rng.randf_range(0.4, 1.6) * (1.6 if k == n_bands / 2 else 1.0)
		ws.append(w)
		tot += w
	var acc := -PI * 0.5
	edges.append(acc)
	for k in n_bands:
		acc += ws[k] / tot * PI
		edges.append(acc)
	var bcol := PackedColorArray()
	var extra: Array = g.get("hues", [])
	var avg := PI / float(n_bands)
	for k in n_bands:
		var zone := (k % 2 == 0) == (rng.randf() < 0.85) # mostly alternating, now and then two alike
		var t := (rng.randf_range(0.62, 0.95) if zone else rng.randf_range(0.08, 0.45))
		t = lerpf(0.55, t, contrast)
		var c := _ramp(land, t)
		c = c.lerp(_c(g.get("accent", c)), rng.randf_range(0.0, 0.45) if not zone else 0.0)
		if not extra.is_empty() and rng.randf() < 0.45:
			c = c.lerp(_c(extra[rng.randi() % extra.size()]), rng.randf_range(0.3, 0.7))
		c = Color.from_hsv(fposmod(c.h + rng.randf_range(-0.02, 0.02), 1.0), clampf(c.s * rng.randf_range(0.8, 1.2), 0.0, 1.0), c.v)
		bcol.append(c)
	var nt := _noise(sd + 60, 1.0, 4)
	var nt2 := _noise(sd + 61, 2.5, 3)
	var ns := _noise(sd + 62, 1.0, 4)
	var nv := _noise(sd + 63, 6.0, 3)
	var ovals: Array = (g.get("ovals", []) as Array).duplicate()
	var nt3 := _noise(sd + 64, 7.0, 3)
	var nts := _noise(sd + 60, 1.0, 2) # nt without its fine octaves, for moving edges
	# a string of small white ovals along some zone edges, as on Jupiter (count from the look)
	for k in int(g.get("pearls", 0)):
		var b := rng.randi_range(2, n_bands - 3)
		var la0 := rad_to_deg(edges[b] + rng.randf_range(-0.01, 0.01))
		ovals.append([la0, rng.randf() * 360.0, rng.randf_range(0.8, 1.8), Color(0.97, 0.95, 0.9)])
	var cols := PackedColorArray()
	cols.resize(W * H)
	var liq := PackedFloat32Array()
	liq.resize(W * H)
	# each band edge its own character (one jagged edge on every band read as torn paper): soft and blended, sharp
	# and calm, or rolling with eddies
	var erng := RandomNumberGenerator.new()
	erng.seed = sd * 31 + 7
	var e_m := PackedFloat32Array()
	var e_t := PackedFloat32Array()
	var e_c := PackedFloat32Array()
	var m0 := float(g.get("edge", 0.12))
	for q in n_bands + 1:
		var kind := erng.randf()
		if kind < 0.4: # soft
			e_m.append(m0 * 2.5); e_t.append(0.45); e_c.append(0.2)
		elif kind < 0.65: # sharp
			e_m.append(m0 * 0.6); e_t.append(0.3); e_c.append(0.0)
		else: # eddies
			e_m.append(m0); e_t.append(1.0); e_c.append(1.6)
	for y in H:
		for x in W:
			var j := y * W + x
			var p := _dir(x, y, W, H)
			var lat := asin(clampf(p.y, -1.0, 1.0))
			var lon := atan2(p.x, p.z)
			# streamwise turbulence: noise stretched along the bands (latitude squeezed), fed through itself twice
			var sp := Vector3(p.x * 2.0, p.y * 9.0, p.z * 2.0)
			var w1 := nt.get_noise_3dv(sp * 1.4)
			var w2 := nt2.get_noise_3dv(sp * 2.2 + Vector3(w1, 0.0, -w1) * 1.6)
			var bk := clampi(int((lat + PI * 0.5) / PI * n_bands), 0, n_bands - 1)
			var w3 := nt3.get_noise_3dv(Vector3(p.x, p.y * 4.0, p.z) * 1.0 + Vector3(w2, 0.0, w1) * 0.5)
			# each edge moves by its own character; a point between two edges blends the two by where it sits, so the
			# shift is continuous everywhere (picking one edge, or fixed latitude bins, made steps: a torn-paper look)
			var c := 0
			while c < n_bands - 1 and lat > edges[c + 1]:
				c += 1
			var fr := smoothstep(0.0, 1.0, clampf((lat - edges[c]) / maxf(edges[c + 1] - edges[c], 1e-4), 0.0, 1.0))
			var w2l := nt2.get_noise_3dv(Vector3(p.x * 0.9, p.y * 10.0, p.z * 0.9) + Vector3(w1, 0.0, -w1) * 1.2)
			var w1s := nts.get_noise_3dv(sp * 1.4)
			var la := lat + 0.05 * w1s * turb
			var ed := minf(absf(lat - edges[c]), absf(lat - edges[c + 1]))
			var eq := c if fr < 0.5 else c + 1
			var et := lerpf(e_t[c], e_t[c + 1], fr)
			for k in 2:
				var q := c + k
				var wq := fr if k == 1 else 1.0 - fr
				var tq := e_t[q]
				var sh := (0.03 * w2l + 0.002 * w2) * tq * turb + 0.025 * turb * tq * sin(lon * float(3 + q % 6) + float(q) * 1.7)
				# curls along the band edges: waves rolling over (Kelvin-Helmholtz), the edge pushed out and back in
				var curl := exp(-absf(lat - edges[q]) / 0.045) * float(g.get("curls", 0.0)) * turb * e_c[q]
				if curl > 0.01:
					var ph := lon * float(7 + (q * 5) % 9) + w1 * 1.5 # a few big rolls round the planet, not a row of teeth
					sh += curl * 0.035 * sin(ph + 0.9 * sin(ph))
				la += sh * wq
			# band
			var b := 0
			while b < n_bands - 1 and la > edges[b + 1]:
				b += 1
			var e0 := edges[b]
			var e1 := edges[b + 1]
			var f := (la - e0) / (e1 - e0)
			var col := bcol[b]
			# soft edges: blend toward the neighbours over a turbulent margin
			var m := minf(e_m[b] if f < 0.5 else e_m[b + 1], 0.45)
			# thin bands inside the wide ones
			var wfrac := (e1 - e0) / avg
			if wfrac > 1.2:
				var ksub := floorf(wfrac * 2.5)
				var sub := smoothstep(0.55, 0.85, 0.5 + 0.5 * sin(f * TAU * ksub + w2l * 1.5))
				col = col.lerp(col.darkened(0.18) if b % 2 == 0 else col.lightened(0.12), sub * 0.55 * contrast)
			if f < m and b > 0:
				col = bcol[b - 1].lerp(col, 0.5 + 0.5 * f / m)
			elif f > 1.0 - m and b < n_bands - 1:
				col = col.lerp(bcol[b + 1], 0.5 * (f - (1.0 - m)) / m)
			# streaks inside the band
			var st := ns.get_noise_3dv(Vector3(p.x, p.y * 30.0, p.z) * 1.6 + Vector3(w2, 0, w1) * 0.8)
			col = col * (1.0 + float(g.get("streak", 0.2)) * st * contrast)
			# small eddies and mottling inside the bands
			col = col * (1.0 + 0.06 * contrast * nv.get_noise_3dv(_warp(Vector3(p.x, p.y * 3.0, p.z), nt2, 0.2) * 4.0))
			# festoons: dark plumes trailing off belt edges into the zone beside, in chains along the edge
			if fest > 0.0 and b > 0:
				var dark_side := bcol[b - 1].get_luminance() < col.get_luminance()
				if dark_side and f < 0.45:
					var chain := pow(maxf(sin(lon * float(8 + b % 5 * 3) + w1 * 4.0), 0.0), 3.0)
					var plume := chain * smoothstep(0.45, 0.0, f + 0.15 * w2) * fest
					col = col.lerp(bcol[b - 1].darkened(0.2), clampf(plume * 0.9, 0.0, 0.85))
			# polar regions: bands fade into a mottled cap with small vortices
			var pol := smoothstep(polar - 0.12, polar + 0.1, absf(lat + 0.04 * w1 * turb)) # from the calm latitude, not the curled one
			if pol > 0.0:
				var pm := nv.get_noise_3dv(_warp(p, nt2, 0.25) * 1.2)
				var vort := pow(0.5 + 0.5 * nv.get_noise_3dv(p * 3.0), 6.0)
				var pc := polar_col * (1.0 + (0.2 * pm - 0.1) * contrast) + Color(0.08, 0.08, 0.08) * vort * contrast
				col = col.lerp(pc, pol)
			if hood > 0.0:
				col = col.lerp(_c(g.get("hood_col", Color.WHITE)), hood * smoothstep(1.0, 1.35, absf(lat) + 0.05 * w1))
			# ovals: elliptical storms with a turning inside and a pale collar
			for o in ovals:
				var olat := deg_to_rad(float(o[0]))
				var olon := deg_to_rad(float(o[1]))
				var size := deg_to_rad(float(o[2]))
				var dl := wrapf(lon - olon, -PI, PI) * cos(olat)
				var dy := lat - olat
				var ex := dl / (size * 1.8)
				var ey := dy / size
				var rr := sqrt(ex * ex + ey * ey)
				if rr > 1.5:
					continue
				var spin := (1.0 - clampf(rr, 0.0, 1.0)) * 4.0
				var a := atan2(ey, ex) + spin
				var inner := 0.5 + 0.5 * nv.get_noise_2d(cos(a) * rr * 4.0 + olon * 10.0, sin(a) * rr * 4.0)
				var oc := _c(o[3])
				var body := smoothstep(1.0, 0.6, rr + 0.1 * w2)
				col = col.lerp(oc * (0.85 + 0.3 * inner), body)
				col = col.lerp(oc.lightened(0.4).lerp(col, 0.5), 0.6 * exp(-pow((rr - 1.05) / 0.12, 2.0)))
			# wakes: a turbulent trail of eddies downstream of each big oval
			for o in ovals:
				var size := deg_to_rad(float(o[2]))
				if size < deg_to_rad(2.5):
					continue
				var olat := deg_to_rad(float(o[0]))
				var dl := wrapf(lon - deg_to_rad(float(o[1])), -PI, PI) * cos(olat)
				var dn := (-dl if olat < 0.0 else dl) / size # downstream distance in oval sizes
				if dn < 1.2 or dn > 9.0:
					continue
				var dy := (lat - olat) / size
				var widen := 0.8 + 0.12 * dn
				var tr := smoothstep(widen, 0.2, absf(dy + 0.25 * sin(dn * 1.7) + 0.2 * w2)) * smoothstep(9.0, 3.0, dn)
				var eddy := 0.5 + 0.5 * sin(dn * 3.3 + dy * 5.0 + w1 * 4.0)
				col = col.lerp(_c(o[3]).lerp(col, 0.4).darkened(0.1) * (0.8 + 0.4 * eddy), tr * 0.55)
			cols[j] = col
			liq[j] = 0.0
	return _pack(cols, liq)


# ---------------------------------------------------------------- moons

## Airless and icy moons built from the features of a real one. g: base (ramp position), albedo, tint, mottle,
## trail (a redder trailing hemisphere: [strength, Color]), lineae (count; Europa), chaos (share; Europa),
## stripes ([count, lat, length deg]; Enceladus), grooves (share; Ganymede), maria (share; the Moon),
## craters (count), rays (how many fresh rayed ones), north_craters (crater bias to the north).
func _moon(look: Dictionary, g: Dictionary) -> Image:
	var sd := int(look["seed"])
	var land: Array = look["land"]
	var rng := RandomNumberGenerator.new()
	rng.seed = sd * 41 + 3
	var nm := _noise(sd + 70, 1.5, 5)
	var nmw := _noise(sd + 71, 1.2, 3)
	var nf := _noise(sd + 72, 10.0, 4)
	var fine := float(g.get("fine", 0.0)) # speckle at a few texels (caps matched to a grainy mosaic)
	var nfi := _noise(sd + 73, float(g.get("fine_f", 40.0)), 2) if fine > 0.0 else null
	var cols := PackedColorArray()
	cols.resize(W * H)
	var shade := PackedFloat32Array()
	shade.resize(W * H)
	var bright := PackedFloat32Array() # ray and ejecta brightening
	bright.resize(W * H)
	_craters_v2(shade, bright, int(g.get("craters", 0)), int(g.get("rays", 0)), float(g.get("north_craters", 0.0)), sd)
	var ck := float(g.get("crater_k", 1.0))
	for j in W * H:
		shade[j] *= ck
	# Europa's lineae: long curved bands (small circles near great circles), some scalloped like cycloids
	var lines := []
	for k in int(g.get("lineae", 0)):
		var axis := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var off := rng.randf_range(-0.35, 0.35)
		var mid := rng.randf() * TAU
		var half := deg_to_rad(rng.randf_range(25.0, 110.0))
		var w := rng.randf_range(0.0015, 0.007) * (2.2 if rng.randf() < 0.15 else 1.0)
		var cyc := rng.randf_range(0.01, 0.03) if rng.randf() < 0.25 else 0.0
		var side := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
		lines.append([axis, off, mid, half, w, cyc, side, axis.cross(side), rng.randf_range(0.5, 1.0)])
	var linea_col := _c(g.get("linea_col", Color(0.55, 0.3, 0.18)))
	var chaos := float(g.get("chaos", 0.0))
	var stripes: Array = g.get("stripes", [])
	var grooves := float(g.get("grooves", 0.0))
	var maria := float(g.get("maria", 0.0))
	var trail: Array = g.get("trail", [0.0, Color.WHITE])
	var tint := _c(g.get("tint", Color.WHITE))
	for y in H:
		for x in W:
			var j := y * W + x
			var p := _dir(x, y, W, H)
			var pw := _warp(p, nmw, 0.35)
			var t := float(g.get("base", 0.6)) + float(g.get("mottle", 0.15)) * nm.get_noise_3dv(pw) + 0.04 * nf.get_noise_3dv(pw)
			if fine > 0.0:
				t += fine * nfi.get_noise_3dv(p)
			var col := _ramp(land, t)
			# maria: dark smooth lava plains filling big basins (the Moon)
			if maria > 0.0:
				var mm := smoothstep(0.0, 0.12, nm.get_noise_3dv(pw * 0.8 + Vector3(4, 0, 1)) - (0.25 - maria))
				col = col.lerp(_ramp(land, 0.08 + 0.06 * nf.get_noise_3dv(p * 2.0)), mm * 0.85)
				shade[j] *= 1.0 - 0.7 * mm
			# grooved terrain: bright bands of parallel grooves crossing old dark terrain (Ganymede)
			if grooves > 0.0:
				var gz := smoothstep(0.0, 0.1, nm.get_noise_3dv(pw * 1.3 + Vector3(0, 7, 0)) - (0.15 - grooves))
				var dir := Vector3(nm.get_noise_3dv(p * 0.7), 1.0, nm.get_noise_3dv(p * 0.7 + Vector3(3, 3, 3))).normalized()
				var gr := 0.5 + 0.5 * sin(p.dot(dir) * 220.0 + nf.get_noise_3dv(p) * float(g.get("groove_wobble", 4.0)))
				col = col.lerp(_ramp(land, float(g.get("groove_t", 0.85)) - 0.12 * gr), gz)
				shade[j] += (gr - 0.5) * float(g.get("groove_k", 0.0)) * gz # ridges catching the light
			# chaos: reddish brown jumbled ground with bright blocks of old crust (Europa)
			if chaos > 0.0:
				var cz := smoothstep(0.0, 0.08, nm.get_noise_3dv(pw * 1.6 + Vector3(2, 9, 0)) - (0.3 - chaos))
				var blocks := smoothstep(0.25, 0.35, nf.get_noise_3dv(pw * 2.4))
				col = col.lerp(linea_col.lerp(_ramp(land, 0.75), 0.35 + blocks * 0.5), cz * 0.75)
			# lineae
			for l in lines:
				var axis: Vector3 = l[0]
				var phi := atan2(p.dot(l[7]), p.dot(l[6]))
				var dphi := absf(wrapf(phi - float(l[2]), -PI, PI))
				if dphi > float(l[3]):
					continue
				var c := float(l[1]) + float(l[5]) * absf(sin(phi * 9.0))
				var d := absf(p.dot(axis) - c)
				var w := float(l[4]) * (0.6 + 0.4 * smoothstep(0.0, 0.3, float(l[3]) - dphi)) # thinning at the ends
				if d > w * 4.0:
					continue
				var band := exp(-pow(d / w, 2.0))
				col = col.lerp(linea_col, band * 0.8 * float(l[8]))
				col = col.lerp(_ramp(land, 0.95), exp(-pow(d / (w * 0.28), 2.0)) * 0.55 * float(l[8])) # bright centre stripe
			# tiger stripes: parallel curved fractures round one pole, with a blue-green halo (Enceladus)
			if stripes.size() >= 3:
				var n := int(stripes[0])
				var plat := deg_to_rad(float(stripes[1]))
				var span := deg_to_rad(float(stripes[2]))
				var sc := _c(stripes[3]) if stripes.size() > 3 else Color(0.3, 0.55, 0.6)
				var pole := Vector3(0.18, -1.0, 0.1).normalized() if plat < 0.0 else Vector3(0.1, 1.0, -0.15).normalized()
				var ang := acos(clampf(p.dot(pole), -1.0, 1.0))
				var region := smoothstep(deg_to_rad(52.0), deg_to_rad(42.0), ang + 0.03 * nf.get_noise_3dv(p * 3.0))
				col = col.lerp(_ramp(land, 0.98), 0.4 * region) # young, bright
				for s in n:
					if ang > deg_to_rad(55.0):
						break
					var off := (float(s) - (n - 1) * 0.5) * deg_to_rad(7.0)
					var sx := Vector3(1, 0, 0).cross(pole).normalized()
					var along := p.dot(sx)
					var acr := p.dot(pole.cross(sx)) - off - 0.05 * along * along
					if absf(along) > sin(span * 0.5):
						continue
					var dd := absf(acr)
					col = col.lerp(sc.lightened(0.35), 0.6 * exp(-pow(dd / 0.028, 2.0)))
					col = col.lerp(sc.darkened(0.25), 0.85 * exp(-pow(dd / 0.006, 2.0)))
			col = col * (1.0 + shade[j]) + Color(bright[j], bright[j], bright[j]) * 0.55
			# trailing hemisphere: darker and redder (radiation and sulphur on Jupiter's moons)
			if float(trail[0]) > 0.0:
				var tr := 0.5 + 0.5 * sin(atan2(p.x, p.z))
				col = col.lerp(col * _c(trail[1]), float(trail[0]) * tr)
			col = col * tint * float(g.get("albedo", 1.0))
			cols[j] = col
	var liq := PackedFloat32Array()
	liq.resize(W * H)
	return _pack(cols, liq)


## Craters with a realistic size spread (many small, few big; power law), bowl-shaded floors, raised rims, central
## peaks in the big ones, and bright rays on the freshest few. Adds to shade (-0.3..0.3) and bright (0..1).
func _craters_v2(shade: PackedFloat32Array, bright: PackedFloat32Array, count: int, rays: int, north: float, sd: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd * 7 + 3
	for c in count:
		var cdir := Vector3(rng.randfn(), rng.randfn() + north, rng.randfn()).normalized()
		var r := 0.012 * pow(1.0 - rng.randf() * 0.985, -0.7) # power law: radius from ~0.7 degrees up
		r = minf(r, 0.35)
		var fresh := c < rays
		var age := 0.35 if fresh else rng.randf_range(0.4, 1.0) # old ones softer
		var clat := asin(cdir.y)
		var reach := r * (6.0 if fresh else 1.7)
		var y0 := clampi(int((PI * 0.5 - (clat + reach)) / PI * H) - 1, 0, H - 1)
		var y1 := clampi(int((PI * 0.5 - (clat - reach)) / PI * H) + 1, 0, H - 1)
		var side := cdir.cross(Vector3.UP if absf(cdir.y) < 0.9 else Vector3.RIGHT).normalized()
		var fwd := cdir.cross(side)
		var nrays := rng.randi_range(9, 16)
		var rph := rng.randf() * TAU
		for y in range(y0, y1 + 1):
			for x in W:
				var p := _dir(x, y, W, H)
				var dt := p.dot(cdir)
				if dt < cos(reach):
					continue
				var u := acos(clampf(dt, -1.0, 1.0)) / r
				var j := y * W + x
				var sh := 0.0
				if u < 1.0:
					sh -= 0.2 * (1.0 - u * u) * age
					if r > 0.05:
						sh += 0.2 * exp(-pow(u / 0.18, 2.0)) * age # central peak
				sh += 0.18 * exp(-pow((u - 1.0) / 0.15, 2.0)) * age # rim
				shade[j] += sh
				if fresh:
					var ej := 0.35 * exp(-pow((u - 1.0) / 0.6, 2.0)) * float(u > 0.9)
					var t := atan2(p.dot(fwd), p.dot(side))
					var ray := pow(maxf(sin(t * nrays + rph + 0.6 * sin(t * 3.0)), 0.0), 14.0) * exp(-u / 2.2) * float(u > 1.0)
					bright[j] = maxf(bright[j], maxf(ej, ray * 0.6))


# ---------------------------------------------------------------- clouds

## Cloud cover organised like weather, not noise: a cloudy band at the equator (where air rises), clear subtropics,
## storm tracks round 45-60 degrees with comma-shaped cyclones turning the right way for their hemisphere, polar
## haze; within that, soft billows stretched east-west. Density 0..1 (the shader cuts it by the planet's cover).
func _clouds(key: String, sd: int, g: Dictionary) -> void:
	var cw := 1024
	var ch := 512
	if g.has("deck"):
		_deck(key, sd, String(g["deck"]))
		return
	var nb := _noise(sd + 80, 2.4, 5, 0.55)
	var nw := _noise(sd + 81, 1.3, 3)
	var nst := _noise(sd + 82, 5.0, 3)
	var rng := RandomNumberGenerator.new()
	rng.seed = sd * 19 + 1
	var cyc := []
	for k in int(g.get("cyclones", 9)):
		var lat := deg_to_rad(rng.randf_range(38.0, 62.0)) * (1.0 if k % 2 == 0 else -1.0)
		var lon := rng.randf() * TAU
		cyc.append([Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon)), rng.randf_range(0.12, 0.24), signf(lat)])
	var bytes := PackedByteArray()
	bytes.resize(cw * ch)
	for y in ch:
		for x in cw:
			var p := _dir(x, y, cw, ch)
			var la := asin(p.y)
			var al := absf(la)
			# zonal profile
			var prof := 0.55 * exp(-pow(la / 0.12, 2.0)) + 0.6 * exp(-pow((al - 0.9) / 0.22, 2.0)) + 0.3 * smoothstep(1.1, 1.45, al) + 0.12
			# cyclones: spiral arms wound into a comma round each low
			var swirl := 0.0
			var pp := p
			for c in cyc:
				var cd: Vector3 = c[0]
				var ang := acos(clampf(p.dot(cd), -1.0, 1.0))
				var rr: float = c[1]
				if ang > rr * 1.6:
					continue
				var side := cd.cross(Vector3.UP).normalized()
				var fwd := cd.cross(side)
				var t := atan2(p.dot(fwd), p.dot(side)) * float(c[2])
				var u := ang / rr
				var arm := pow(0.5 + 0.5 * sin(t * 1.0 + log(u + 0.05) * 3.5), 2.0) * smoothstep(1.4, 0.3, u)
				swirl = maxf(swirl, arm * 0.8 + 0.3 * smoothstep(0.35, 0.0, u))
				pp = pp + side * sin(u * 3.0) * 0.06 * smoothstep(1.4, 0.0, u) # wind the billows round it too
			var q := _warp(Vector3(pp.x, pp.y * 2.0, pp.z), nw, 0.35)
			var bill := 0.5 + 0.6 * nb.get_noise_3dv(q)
			var streak := 0.5 + 0.5 * nst.get_noise_3dv(Vector3(pp.x, pp.y * 6.0, pp.z) * 1.2)
			var v := clampf(prof * 0.9 + (bill - 0.5) * 0.9 + 0.15 * (streak - 0.5) + swirl * 0.5 - 0.02, 0.0, 1.0)
			bytes[y * cw + x] = int(v * 255.0)
	Image.create_from_data(cw, ch, false, Image.FORMAT_L8, bytes).save_png("res://assets/planets/%s_clouds.png" % key)


## A smooth overcast deck (Venus, Titan): density held in the band where the cloud shader shades bodies (about
## 0.3-0.65), so it stays opaque and the pattern shows only as soft light and dark. venus: sideways-V streaks
## pointing west from the equator (the Y feature), banded; titan: nearly even, a little thinner toward the north.
func _deck(key: String, sd: int, kind: String) -> void:
	var cw := 1024
	var ch := 512
	var nw := _noise(sd + 85, 1.1, 3)
	var ns := _noise(sd + 86, 2.0, 3)
	var bytes := PackedByteArray()
	bytes.resize(cw * ch)
	for y in ch:
		for x in cw:
			var p := _dir(x, y, cw, ch)
			var la := asin(p.y)
			var lon := atan2(p.x, p.z)
			var v := 0.5
			if kind == "venus":
				var q := _warp(p, nw, 0.12)
				var ql := asin(clampf(q.normalized().y, -1.0, 1.0))
				var qo := atan2(q.x, q.z)
				# chevrons: phase along the longitude bent back by latitude on both sides of the equator
				var ph := qo * 3.0 + absf(ql) * 5.0
				var chev := 0.5 + 0.5 * sin(ph)
				var band := 0.5 + 0.5 * sin(ql * 9.0 + 0.6 * nw.get_noise_3dv(p * 2.0))
				v = 0.46 + 0.1 * (chev - 0.5) * smoothstep(1.2, 0.2, absf(la)) + 0.05 * (band - 0.5) + 0.025 * ns.get_noise_3dv(q) 						+ 0.08 * smoothstep(1.0, 1.4, absf(la))
			else:
				v = 0.52 + 0.015 * ns.get_noise_3dv(p) - 0.09 * smoothstep(0.3, 1.3, la) + 0.02 * sin(la * 4.0)
			bytes[y * cw + x] = int(clampf(v, 0.0, 1.0) * 255.0)
	Image.create_from_data(cw, ch, false, Image.FORMAT_L8, bytes).save_png("res://assets/planets/%s_clouds.png" % key)


# ---------------------------------------------------------------- rings

## A ring's profile, inner edge (left) to outer (right), 512x4 greyscale (additive: dark is see-through).
## spec: {"kind": "narrow"|"broad", "seed": n, "gaps": n}
func _ring(key: String, spec: Dictionary) -> void:
	var w := 512
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spec.get("seed", 7))
	var n := _noise(int(spec.get("seed", 7)), 30.0, 3)
	var img := Image.create(w, 4, false, Image.FORMAT_LA8)
	var kind := String(spec.get("kind", "broad"))
	var lets := []
	if kind == "narrow":
		# Uranus-like: a handful of thin, sharp ringlets, the outermost brightest, faint dust between
		for k in int(spec.get("count", 9)):
			lets.append([rng.randf_range(0.05, 0.92), rng.randf_range(0.022, 0.045), rng.randf_range(0.12, 0.3)])
		lets.append([0.95, 0.035, 0.45])
	for x in w:
		var t := (x + 0.5) / w
		var v := 0.0
		if kind == "narrow":
			v = 0.12 * smoothstep(0.0, 0.3, t) * smoothstep(1.0, 0.75, t)
			for l in lets:
				v += float(l[2]) * exp(-pow((t - float(l[0])) / float(l[1]), 2.0))
		elif kind == "saturn":
			# C ring faint, B ring dense, one clear wide Cassini Division, A ring medium with a soft Encke dip:
			# soft density changes, no hairlines (hairline gaps alias into dotted lines at a distance)
			var c_ring := 0.22 * smoothstep(0.0, 0.06, t)
			var b_ring := 0.75 * smoothstep(0.24, 0.34, t) * smoothstep(0.62, 0.6, t)
			var a_ring := 0.55 * smoothstep(0.66, 0.69, t) * smoothstep(1.0, 0.95, t)
			v = maxf(c_ring * smoothstep(0.62, 0.6, t), b_ring) + a_ring
			v *= 0.85 + 0.15 * (0.5 + 0.5 * n.get_noise_1d(t * 5.0))
			v *= 1.0 - 0.35 * exp(-pow((t - 0.88) / 0.012, 2.0))
		else:
			v = (0.3 + 0.6 * smoothstep(0.1, 0.4, t)) * smoothstep(0.0, 0.05, t) * smoothstep(1.0, 0.93, t)
			v *= 0.8 + 0.2 * (0.5 + 0.5 * n.get_noise_1d(t * 5.0))
			# gaps wide and soft (about 3% of the ring each), so they stay clear lines from afar
			for k in int(spec.get("gaps", 2)):
				var gt := 0.3 + 0.6 * (k + 0.5) / maxf(float(spec.get("gaps", 2)), 1.0)
				v *= 1.0 - 0.8 * exp(-pow((t - gt) / 0.025, 2.0))
		v = clampf(v, 0.0, 1.0)
		var l := 0.7 + 0.3 * v
		for y in 4:
			img.set_pixel(x, y, Color(l, l, l, minf(v * 1.15, 1.0)))
	img.save_png("res://assets/planets/%s_ring.png" % key)
