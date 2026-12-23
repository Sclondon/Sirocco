extends SceneTree
## Bakes the planets' and stars' textures, once (colour lives in textures and data, not in shaders):
##   assets/planets/<name>_surface.png  1024x512 equirectangular: colour, alpha = liquid (sea, glass, acid or lava)
##   assets/planets/<name>_clouds.png   1024x512 equirectangular cloud density (the shader cuts it by the cover)
##   assets/planets/cloud_detail.png    256 px tiling wisps, shared: frays the cloud edges up close
##   (--only=clouds bakes just the cloud maps and the detail; --only=storm the storm)
##   assets/stars/plasma.png            512x256 equirectangular, shared by every star: R small cells, G big flows,
##                                      B / A the flow the surface churns along (east / north, a curl: no sinks)
##   assets/stars/granules.png          256 px tiling granules (bright cells, dark lanes), seen up close on a star
##   assets/stars/corona.png            256 px glow with faint streamers, shared, tinted per star
## Each planet's look is its "look" in Data.PLANETS. Everything is sampled from 3D noise on the sphere, so the
## maps have no seam and no pinched poles. Seeded: the same every bake.
## "$G" --headless --path . --audio-driver Dummy -s res://tools/bake_planets.gd </dev/null   then   "$G" --headless --path . --import
## Only some: -- --only=Zahra,Kesh   (stars too: --only=stars)

const D := preload("res://scripts/data.gd")
const MW := 1024 # the default map width (a look's "res" overrides it)
const MH := 512
const CW := 512
const CH := 256
const CLW := 1024 # the cloud maps (seen up close when skimming them)
const CLH := 512
const COAST := 0.007 # half the height band a coast is blended over

var only: PackedStringArray = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/planets"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/stars"))
	for i in D.PLANETS.size():
		var nm := String(D.PLANETS[i]["name"])
		if only.is_empty() or only.has(nm):
			var t := Time.get_ticks_msec()
			_planet(nm, D.PLANETS[i]["look"])
			print("baked %s in %d ms" % [nm, Time.get_ticks_msec() - t])
	if only.is_empty() or only.has("stars"):
		_plasma()
		_granules()
		_corona()
	if only.has("clouds"):
		for i in D.PLANETS.size():
			var lk: Dictionary = D.PLANETS[i]["look"]
			if float(lk.get("clouds", 0.0)) > 0.0:
				_clouds(String(D.PLANETS[i]["name"]), int(lk["seed"]), lk["kind"] == "gas", mini(int(lk.get("res", CLW)), CLW))
	if only.is_empty() or only.has("clouds"):
		_cloud_detail()
	if only.is_empty() or only.has("storm"):
		_storm()
	if only.is_empty() or only.has("ring"):
		_ring()
	quit()


## Saturn's ring as seen face on, one row from the inner edge (left) to the outer (right), drawn round by Models:
## bright B ring, the dark Cassini division, the fainter A ring with the Encke gap, a faint C ring inside; many
## fine ringlets. Grey (tinted by the planet's colour in Models); additive, so dark is see-through.
func _ring() -> void:
	var w := 512
	var n := _noise(41, 40.0, 2)
	var img := Image.create(w, 4, false, Image.FORMAT_L8)
	for x in w:
		var t := (x + 0.5) / w
		var v := 0.0
		v += 0.22 * smoothstep(0.0, 0.08, t) * smoothstep(0.32, 0.28, t) # C ring, faint
		v += 0.95 * smoothstep(0.28, 0.33, t) * smoothstep(0.62, 0.6, t) # B ring, bright
		v += 0.6 * smoothstep(0.655, 0.68, t) * smoothstep(1.0, 0.93, t) # A ring
		v *= 1.0 - 0.9 * exp(-pow((t - 0.86) / 0.006, 2.0)) # Encke gap
		v *= 0.78 + 0.22 * (0.5 + 0.5 * n.get_noise_1d(t * 10.0)) # ringlets
		for y in 4:
			img.set_pixel(x, y, Color(v, v, v))
	img.save_png("res://assets/planets/ring.png")
	print("baked ring")


static func _dir(x: int, y: int, w: int, h: int) -> Vector3:
	var lon := (x + 0.5) / w * TAU
	var lat := PI * 0.5 - (y + 0.5) / h * PI
	return Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))


static func _noise(seed_i: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_i
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	return n


## A colour from a ramp of evenly spaced stops, t in 0..1.
static func _ramp(stops: Array, t: float) -> Color:
	t = clampf(t, 0.0, 1.0) * (stops.size() - 1)
	var k := mini(int(t), stops.size() - 2)
	return (stops[k] as Color).lerp(stops[k + 1], t - k)


func _planet(nm: String, look: Dictionary) -> void:
	var kind := String(look["kind"])
	var sd := int(look["seed"])
	var land: Array = look["land"]
	var sea := float(look.get("sea", 0.0))
	var caps := float(look.get("caps", 0.0))
	var liquid := String(look.get("liquid", "water"))
	# map size: small moons bake at 512 wide (half the memory and download)
	var W := int(look.get("res", 1024))
	var H := W / 2
	var nh := _noise(sd, float(look.get("freq", 1.9 if kind == "ocean" else 1.5)), 6) # height
	var nw := _noise(sd + 1, 1.2, 3) # warp
	var nv := _noise(sd + 2, 6.0, 3) # fine variation
	var nc := _noise(sd + 3, 3.5, 4) # cracks, canyons, lava lines (where it crosses zero)

	# heights (warped, so coasts and ridges come out weird rather than blobby)
	var hs := PackedFloat32Array()
	hs.resize(W * H)
	var qs := PackedFloat32Array()
	qs.resize(W * H)
	for y in H:
		for x in W:
			var p := _dir(x, y, W, H)
			var q := nw.get_noise_3dv(p)
			qs[y * W + x] = q
			var pw := p + Vector3(q, q * 0.6, -q) * 0.45
			hs[y * W + x] = clampf(0.5 + 0.75 * nh.get_noise_3dv(pw), 0.0, 1.0)
	var shade := PackedFloat32Array() # crater floors dark (-), rims bright (+)
	shade.resize(W * H)
	_craters(hs, shade, int(look.get("craters", 0)), sd, W, H)

	# sea level: the height under which the asked share of the surface (by area) lies
	var level := -1.0
	if sea > 0.0:
		var bins := PackedFloat32Array()
		bins.resize(512)
		var total := 0.0
		for y in H:
			var wgt := cos(PI * 0.5 - (y + 0.5) / H * PI)
			total += wgt * W
			for x in W:
				bins[mini(int(hs[y * W + x] * 511.0), 511)] += wgt
		var acc := 0.0
		for b in 512:
			acc += bins[b]
			if acc >= total * sea:
				level = (b + 1) / 511.0
				break

	var deep: Color = look.get("sea_deep", Color.BLACK)
	var shallow: Color = look.get("sea_shallow", Color.BLACK)
	var spot: Color = look.get("spot", Color.WHITE)
	var spot_k := float(look.get("spot_k", 1.0))
	var crack: Color = look.get("crack", Color(0.32, 0.5, 0.72))
	var bands := float(look.get("bands", 10.0))
	var bytes := PackedByteArray()
	bytes.resize(W * H * 4)
	for y in H:
		for x in W:
			var j := y * W + x
			var p := _dir(x, y, W, H)
			var h := hs[j]
			var q := qs[j]
			var v := nv.get_noise_3dv(p)
			var col: Color
			var a := 0.0
			if kind == "gas":
				var t := p.y * bands + q * 0.55 + v * 0.12
				var b1 := 0.5 + 0.5 * sin(t * PI)
				var b2 := 0.5 + 0.5 * sin(t * PI * 2.37 + 1.3)
				col = _ramp(land, b1 * 0.65 + b2 * 0.3 + v * 0.05)
				# one big storm, an oval stretched along its band, with a pale ring
				var lat := asin(p.y)
				var lon := atan2(p.x, p.z)
				var dl := wrapf(lon - 1.1, -PI, PI) * cos(lat)
				var e := pow(dl / 0.26, 2.0) + pow((lat + 0.42) / 0.1, 2.0) + q * 0.4
				col = col.lerp(spot, smoothstep(1.0, 0.35, e) * spot_k)
				col = col.lerp(_ramp(land, 0.95), 0.5 * exp(-pow((e - 1.25) / 0.25, 2.0)) * spot_k)
			else:
				var hl := maxf(h - maxf(level, 0.0), 0.0) / (1.0 - maxf(level, 0.0))
				col = _ramp(land, hl + v * 0.07)
				match kind:
					"desert":
						# dune fields: ripples across the wind, bent by the warp, mostly in the lowlands
						var dune := sin(p.dot(Vector3(0.35, 0.9, 0.25)) * 260.0 + q * 40.0 + v * 6.0)
						var field := smoothstep(-0.1, 0.25, q + v * 0.3)
						col = col * (1.0 + 0.08 * dune * field * (1.0 - hl))
						var dk := float(look.get("dunes", 0.0))
						if dk > 0.0:
							# the spice worlds: whole-planet ergs. Seas of crescent dunes (two crossing ripple sets bent by
							# the warp, sharp crests, shadowed slip faces), dust bands along the latitudes, dark rock
							# showing between the ergs; colours from the land ramp and "dust"
							var lat := asin(p.y)
							var erg := smoothstep(-0.25, 0.2, q + v * 0.5)
							var w1 := p.dot(Vector3(0.3, 0.85, 0.42)) * 210.0 + q * 34.0 + v * 9.0
							var w2 := p.dot(Vector3(-0.6, 0.3, 0.74)) * 150.0 + q * 22.0
							var crest := pow(0.5 + 0.5 * sin(w1), 6.0) * 0.7 + pow(0.5 + 0.5 * sin(w2), 8.0) * 0.4
							var slip := smoothstep(0.2, -0.6, cos(w1)) * 0.5
							col = _ramp(land, clampf(0.35 + 0.45 * erg + 0.3 * crest - 0.25 * slip + v * 0.08, 0.0, 1.0))
							col = col.lerp(look.get("dust", col), 0.35 * (1.0 - erg) * dk) # rock and flats between ergs
							var band := 0.5 + 0.5 * sin(lat * 9.0 + q * 2.5 + v * 1.5)
							col = col.lerp(look.get("dust", col), 0.18 * band * dk)
							if float(look.get("iridescent", 0.0)) > 0.0:
								# blue sand that shifts hue across the dunes: crests toward teal and violet by the dune's
								# phase, as if the grains turned the light
								var hue := 0.5 + 0.5 * sin(w1 * 0.5 + w2 * 0.35 + q * 6.0)
								var tint := Color(0.2, 0.95, 0.9).lerp(Color(0.72, 0.4, 1.0), hue)
								col = col.lerp(col * tint * 1.6, 0.55 * crest + 0.2 * erg)
						else:
							col = col.lerp(Color(0.98, 0.9, 0.72), 0.3 * smoothstep(0.08, 0.0, hl)) # salt pans
					"glass":
						col = col.lerp(Color(0.95, 0.7, 0.42), 0.35 * smoothstep(0.15, 0.0, hl)) # sand at the glass's edge
					"ice":
						var r := 1.0 - absf(nc.get_noise_3dv(p))
						col = col.lerp(crack, 0.75 * smoothstep(0.9, 0.98, r))
					"lava":
						var r := 1.0 - absf(nc.get_noise_3dv(p + Vector3(q, 0, q) * 0.3))
						var line := smoothstep(0.93, 0.985, r)
						col = col.lerp(shallow, line)
						a = line
						col = col.lerp(Color(0.5, 0.1, 0.04), 0.4 * smoothstep(0.85, 0.93, r) * (1.0 - line))
					"salt":
						var r := 1.0 - absf(nc.get_noise_3dv(p))
						col = col.lerp(Color(0.42, 0.32, 0.24), 0.45 * smoothstep(0.955, 0.99, r)) # canyons
					"ocean":
						col = col.lerp(Color(0.95, 0.88, 0.66), 0.6 * smoothstep(0.06, 0.0, hl)) # beaches
					"earth":
						# Earth's land by latitude, so it reads as Earth from orbit: green tropics, tan and ochre deserts
						# round 15-35 degrees, green and dark forest further out, grey-brown tundra toward the poles;
						# mountains brown to grey, snow on the highest
						var la := absf(p.y) + v * 0.06 + q * 0.05
						var desert := smoothstep(0.17, 0.27, la) * smoothstep(0.62, 0.5, la) * smoothstep(-0.05, 0.2, q + v * 0.4)
						var tundra := smoothstep(0.78, 0.88, la)
						col = col.lerp(Color(0.8, 0.66, 0.42), desert * 0.85)
						col = col.lerp(Color(0.14, 0.3, 0.14), smoothstep(0.62, 0.72, la) * (1.0 - tundra) * 0.6)
						col = col.lerp(Color(0.5, 0.48, 0.4), tundra)
						col = col.lerp(Color(0.95, 0.96, 0.98), smoothstep(0.62, 0.8, hl))
					"rock":
						col = col.lerp(Color(0.45, 0.3, 0.18), 0.35 * smoothstep(0.2, 0.6, v + q)) # rust
				# the sea, blended into the land over a narrow band of height so coasts are smooth, not a staircase
				# of texels (they showed as pixel steps at docking range)
				if level >= 0.0:
					# glass gets a wider, softer edge: its thin bright rim against dark rock came out in 2x2 blocks (lossy
					# WebP keeps colour at half resolution), so no edge colour may change within a texel or two
					var cw := COAST * (2.0 if liquid == "glass" else 1.0)
					var cb := smoothstep(level + cw, level - cw, h)
					if cb > 0.0:
						var depth := maxf(level - h, 0.0) / maxf(level, 0.01)
						var sc := shallow.lerp(deep, smoothstep(0.0, 0.25 if liquid == "lava" else (0.7 if liquid == "glass" else 0.45), depth))
						col = col.lerp(sc, cb)
						a = maxf(a, cb)
			if a < 0.5:
				col = col * clampf(1.0 + shade[j], 0.4, 1.5)
			if caps > 0.0:
				var polar := absf(p.y) - (1.0 - caps) + v * 0.05 + q * 0.04
				var ice := smoothstep(0.0, 0.025, polar)
				col = col.lerp(Color(0.95, 0.96, 1.0), ice)
				a *= 1.0 - ice
			bytes[j * 4] = clampi(int(col.r * 255.0), 0, 255)
			bytes[j * 4 + 1] = clampi(int(col.g * 255.0), 0, 255)
			bytes[j * 4 + 2] = clampi(int(col.b * 255.0), 0, 255)
			# liquid is stored as alpha 1.0 (dry) down to 0.1 (all liquid), never 0: lossy WebP throws away the
			# colour under fully transparent pixels
			bytes[j * 4 + 3] = clampi(int((1.0 - 0.9 * a) * 255.0), 0, 255)
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, bytes)
	img.save_png("res://assets/planets/%s_surface.png" % nm.to_lower())

	if float(look.get("clouds", 0.0)) > 0.0:
		_clouds(nm, sd, kind == "gas", mini(W, CLW))


## Bowls with raised rims stamped into the heights, each only over its own patch of the map.
func _craters(hs: PackedFloat32Array, shade: PackedFloat32Array, count: int, sd: int, W: int, H: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd * 7 + 3
	for c in count:
		var cdir := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var r := rng.randf_range(0.03, 0.16) * (0.4 if rng.randf() < 0.6 else 1.0) # angle, radians
		var depth := rng.randf_range(0.05, 0.12)
		var clat := asin(cdir.y)
		var reach := r * 1.6
		var y0 := clampi(int((PI * 0.5 - (clat + reach)) / PI * H) - 1, 0, H - 1)
		var y1 := clampi(int((PI * 0.5 - (clat - reach)) / PI * H) + 1, 0, H - 1)
		for y in range(y0, y1 + 1):
			for x in W:
				var p := _dir(x, y, W, H)
				var ang := acos(clampf(p.dot(cdir), -1.0, 1.0))
				if ang > reach:
					continue
				var u := ang / r
				var dh := 0.0
				var sh := 0.0
				if u < 1.0:
					dh = -depth * (1.0 - u * u)
					sh = -0.22 * (1.0 - u * u * u)
				var rim := exp(-pow((u - 1.0) / 0.14, 2.0))
				dh += depth * 0.55 * rim
				sh += 0.25 * rim
				hs[y * W + x] = clampf(hs[y * W + x] + dh, 0.0, 1.0)
				shade[y * W + x] += sh


## Cloud density, stretched along the latitudes (streaks for gas giants), warped into swirls.
func _clouds(nm: String, sd: int, gas: bool, cw: int) -> void:
	var ch := cw / 2
	var n := _noise(sd + 10, 2.2, 7)
	var nw := _noise(sd + 11, 1.6, 3)
	var stretch := 7.0 if gas else 2.2
	var bytes := PackedByteArray()
	bytes.resize(cw * ch)
	for y in ch:
		for x in cw:
			var p := _dir(x, y, cw, ch)
			var q := nw.get_noise_3dv(p * 1.3)
			var pp := Vector3(p.x, p.y * stretch, p.z) + Vector3(q, q * 0.3, -q) * 0.7
			var v := clampf(0.5 + 0.85 * n.get_noise_3dv(pp), 0.0, 1.0)
			bytes[y * cw + x] = int(v * 255.0)
	var img := Image.create_from_data(cw, ch, false, Image.FORMAT_L8, bytes)
	img.save_png("res://assets/planets/%s_clouds.png" % nm.to_lower())


## The stars' shared surface: R granules (bright cells, dark lanes), G big slow flows and spots, B / A the flow the
## star shader moves them along: the curl of a slow noise (east, north), so it swirls and never piles up or thins.
## A is kept 0.1..1 (never clear, so no import step drops the colour under it).
func _plasma() -> void:
	var cell := FastNoiseLite.new()
	cell.seed = 5
	cell.noise_type = FastNoiseLite.TYPE_CELLULAR
	cell.frequency = 9.0
	cell.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	cell.fractal_type = FastNoiseLite.FRACTAL_NONE
	var big := _noise(6, 2.2, 4)
	var psi := _noise(7, 1.3, 2)
	var fe := PackedFloat32Array()
	var fn := PackedFloat32Array()
	fe.resize(CW * CH)
	fn.resize(CW * CH)
	var fmax := 0.0
	var rs := PackedFloat32Array()
	var gs := PackedFloat32Array()
	rs.resize(CW * CH)
	gs.resize(CW * CH)
	var rmin := INF
	var rmax := -INF
	var gmin := INF
	var gmax := -INF
	for y in CH:
		for x in CW:
			var p := _dir(x, y, CW, CH)
			var g := big.get_noise_3dv(p)
			var r := -cell.get_noise_3dv(p + Vector3(g, -g, g) * 0.08)
			rs[y * CW + x] = r
			# the flow: v = up x grad(psi) on the sphere, east and north parts
			var lon := (x + 0.5) / CW * TAU
			var lat := PI * 0.5 - (y + 0.5) / CH * PI
			var east := Vector3(cos(lon), 0.0, -sin(lon))
			var north := Vector3(-sin(lat) * sin(lon), cos(lat), -sin(lat) * cos(lon))
			var e := 0.01
			var de := (psi.get_noise_3dv(p + east * e) - psi.get_noise_3dv(p - east * e)) / (2.0 * e)
			var dn := (psi.get_noise_3dv(p + north * e) - psi.get_noise_3dv(p - north * e)) / (2.0 * e)
			fe[y * CW + x] = -dn
			fn[y * CW + x] = de
			fmax = maxf(fmax, maxf(absf(dn), absf(de)))
			gs[y * CW + x] = g
			rmin = minf(rmin, r)
			rmax = maxf(rmax, r)
			gmin = minf(gmin, g)
			gmax = maxf(gmax, g)
	var bytes := PackedByteArray()
	bytes.resize(CW * CH * 4)
	fmax *= 0.7 # a few strongest spots clip, the rest use the range
	for j in CW * CH:
		var r := (rs[j] - rmin) / (rmax - rmin)
		bytes[j * 4] = int(clampf(pow(r, 1.4), 0.0, 1.0) * 255.0)
		bytes[j * 4 + 1] = int((gs[j] - gmin) / (gmax - gmin) * 255.0)
		bytes[j * 4 + 2] = int(clampf(0.5 + 0.5 * fe[j] / fmax, 0.0, 1.0) * 255.0)
		bytes[j * 4 + 3] = int(clampf(0.55 + 0.45 * fn[j] / fmax, 0.1, 1.0) * 255.0)
	Image.create_from_data(CW, CH, false, Image.FORMAT_RGBA8, bytes).save_png("res://assets/stars/plasma.png")
	print("baked plasma")


## Fine granules for the stars, tiling: Worley cells on a wrapped 12 x 12 grid, soft bright middles, faint lanes,
## each cell its own brightness. Read three ways on the sphere up close.
func _granules() -> void:
	# two sizes of soft cells (Worley on wrapped grids of 7 and 17), mixed by a slow regional mask, so the tile has big
	# cells here, small ones there and smooth patches between: one even net of outlined cells read as honeycomb on the
	# red star (the coordinator, 2026-12-22; the user dislikes an obvious noise pattern)
	var n := 256
	var big := _cells(n, 7, 12)
	var small := _cells(n, 17, 13)
	var region := _noise(14, 0.012, 2).get_seamless_image(n, n, false, false, 0.25, true)
	var mix_k := _noise(15, 0.016, 2).get_seamless_image(n, n, false, false, 0.25, true)
	var bytes := PackedByteArray()
	bytes.resize(n * n)
	for y in n:
		for x in n:
			var i := y * n + x
			var m := smoothstep(0.35, 0.65, mix_k.get_pixel(x, y).r)
			var cell := lerpf(big[i], small[i], m)
			# where the region is low the cells fade into a smooth mottle
			var r := smoothstep(0.3, 0.7, region.get_pixel(x, y).r)
			var v := lerpf(0.62, cell, lerpf(0.25, 1.0, r))
			bytes[i] = int(clampf(v, 0.0, 1.0) * 255.0)
	Image.create_from_data(n, n, false, Image.FORMAT_L8, bytes).save_png("res://assets/stars/granules.png")
	print("baked granules")


## Soft round cells on a wrapped g x g grid (tiles seamlessly): one soft bump per cell, each its own size and
## brightness, added up, so there are no polygon edges or outlined lanes (a Voronoi net drew facets and honeycomb).
func _cells(n: int, g: int, seed_: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var pts: Array[Vector2] = []
	var lit := PackedFloat32Array()
	var size := PackedFloat32Array()
	for k in g * g:
		pts.append(Vector2(rng.randf(), rng.randf()))
		lit.append(rng.randf_range(0.35, 1.0))
		size.append(rng.randf_range(0.28, 0.6))
	var out := PackedFloat32Array()
	out.resize(n * n)
	for y in n:
		for x in n:
			var q := Vector2(x + 0.5, y + 0.5) / n * g
			var cx := int(q.x)
			var cy := int(q.y)
			var v := 0.0
			for oy in range(-2, 3):
				for ox in range(-2, 3):
					var k := posmod(cy + oy, g) * g + posmod(cx + ox, g)
					var c := Vector2(cx + ox, cy + oy) + pts[k]
					v += lit[k] * exp(-q.distance_squared_to(c) / (size[k] * size[k]))
			out[y * n + x] = clampf(0.25 + 0.75 * v, 0.0, 1.0)
	return out


## Small tiling wisps shared by every cloud layer: the shader reads them many times over the sphere to fray the
## edges and break the middles into puffs, so clouds stay soft when skimmed (the planet maps alone are too coarse).
func _cloud_detail() -> void:
	var n := _noise(91, 0.03, 4)
	var img := n.get_seamless_image(256, 256, false, false, 0.2, true)
	img.convert(Image.FORMAT_L8)
	img.save_png("res://assets/planets/cloud_detail.png")
	print("baked cloud detail")


## One storm seen from straight above, shared by every planet's storms (clouds.gdshader turns and drifts them):
## two arms winding in to a dense middle with a clear eye, torn by noise so it reads as weather. After Atlas's
## hurricanes (its globe.gdshader storm_at), baked here once instead of worked out per pixel. The picture's
## middle is the eye, its edge the storm's reach; arms wind anticlockwise (the shader mirrors it south).
func _storm() -> void:
	var n := 256
	var rough := _noise(31, 1.5, 3)
	var fine := _noise(37, 2.5, 3)
	var bytes := PackedByteArray()
	bytes.resize(n * n)
	for y in n:
		for x in n:
			var o := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5) / (n * 0.5)
			var d := o.length()
			var angle := o.angle()
			var r := 0.5 + 0.5 * rough.get_noise_2d(o.x * 2.0, o.y * 2.0)
			var fn := 0.5 + 0.5 * fine.get_noise_2d(o.x * 2.0, o.y * 2.0)
			var dd := d + (r - 0.5) * 0.18
			var arms := sin(angle * 2.0 + log(maxf(dd, 0.0) + 0.04) * 3.2 + (r - 0.5) * 1.4)
			var body := smoothstep(1.0, 0.25, dd)
			var core := smoothstep(0.3, 0.12, dd)
			var eye := smoothstep(0.04, 0.1, dd)
			var v := maxf(smoothstep(0.0, 0.7, arms) * body, core) * eye
			v *= lerpf(0.45, 1.0, smoothstep(0.2, 0.8, fn + core * 0.3)) # torn a little, not holed
			v *= smoothstep(1.0, 0.85, d) # nothing at the picture's edge
			bytes[y * n + x] = int(clampf(v, 0.0, 1.0) * 255.0)
	Image.create_from_data(n, n, false, Image.FORMAT_L8, bytes).save_png("res://assets/planets/storm.png")
	print("baked storm")


## A soft glow round the disc with faint streamers, the disc taking the middle third (the quad is 6 radii wide).
func _corona() -> void:
	var n := 256
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var waves: Array = []
	for k in 24:
		waves.append([rng.randi_range(4, 22), rng.randf() * TAU, rng.randf_range(0.3, 1.0)])
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var o := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5) / (n * 0.5)
			var d := o.length()
			var th := o.angle()
			var s := 0.0
			for w in waves:
				s += float(w[2]) * sin(float(w[0]) * th + float(w[1]))
			var rays := pow(clampf(0.5 + 0.14 * s, 0.0, 1.0), 2.0)
			var out := maxf(d - 0.3, 0.0)
			var v := 0.95 * exp(-out / 0.07) + 0.35 * exp(-out / 0.22) + 0.22 * rays * exp(-out / 0.16)
			v *= smoothstep(1.0, 0.75, d)
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	img.save_png("res://assets/stars/corona.png")
	print("baked corona")
