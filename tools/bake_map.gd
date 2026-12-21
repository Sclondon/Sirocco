extends SceneTree
## Bakes the star chart's backdrop once: assets/galaxy/map.png, the Milky Way seen from straight above, in map axes
## (x right, z down), MapUI.MAP_SIZE across, centred on MapUI.MAP_MID. Made from the galaxy the game draws, so the
## systems (placed by Data.galactic) sit on it exactly: the haze picture (core glow, bar, coloured arms, dust lanes,
## assets/galaxy/haze.png) laid as Galaxy lays its top layer, plus every star of Galaxy.build() splatted at its place
## (puffs as soft discs). Colour lives in the picture; the map only tints and fades it.
## "$G" --headless --path . --audio-driver Dummy -s res://tools/bake_map.gd </dev/null   then   "$G" --headless --path . --import

const OUT := "res://assets/galaxy/map.png"
const N := 2048
const MapScript := preload("res://scripts/ui/map_ui.gd")
const GalaxyScript := preload("res://scripts/galaxy.gd")


func _initialize() -> void:
	var span: float = MapScript.MAP_SIZE
	var mid: Vector2 = MapScript.MAP_MID
	var upp := span / N # world units per pixel
	var acc := PackedFloat32Array()
	acc.resize(N * N * 3)
	acc.fill(0.0)
	# the haze, as Galaxy's layers lay it (each turned and scaled a little about the core), summed
	var haze := Image.load_from_file(ProjectSettings.globalize_path(GalaxyScript.HAZE_PATH))
	haze.convert(Image.FORMAT_RGB8)
	var hn := haze.get_width()
	var hhalf: float = GalaxyScript.HAZE_HALF
	var hmid: float = GalaxyScript.HAZE_MID
	for y in N:
		for x in N:
			var w := mid + (Vector2(x + 0.5, y + 0.5) - Vector2(N, N) * 0.5) * upp
			var c := Color(0, 0, 0)
			for l: Array in GalaxyScript.HAZE_LAYERS:
				# the layer's quad: basis turned by l[1], scaled by l[2], centred at basis * (0, 0, HAZE_MID)
				var local := Vector2(w.x, w.y).rotated(float(l[1])) / float(l[2]) - Vector2(0, hmid)
				var u := (local + Vector2(hhalf, hhalf)) / (hhalf * 2.0) * hn
				if u.x >= 0 and u.y >= 0 and u.x < hn - 1 and u.y < hn - 1:
					c += haze.get_pixelv(Vector2i(u)) * float(l[3]) * 0.75
			var o := (y * N + x) * 3
			acc[o] = c.r
			acc[o + 1] = c.g
			acc[o + 2] = c.b
	print("haze laid")
	# the stars, from the game's own generator
	var g: Galaxy = GalaxyScript.new()
	root.add_child(g)
	g.build()
	var buf: PackedFloat32Array = g.stars.multimesh.buffer
	var count := buf.size() / 16
	for i in count:
		var o := i * 16
		var s := buf[o]
		var p := Vector2(buf[o + 3], buf[o + 11])
		var c := Color(buf[o + 12], buf[o + 13], buf[o + 14])
		var at := (p - mid) / upp + Vector2(N, N) * 0.5
		if s > 40.0: # a puff: a soft disc
			_disc(acc, at, s * 0.35 / upp, c * 0.08)
		else:
			_point(acc, at, c * clampf(s / 10.0, 0.25, 1.2) * 1.6)
	print("stars laid: ", count)
	var img := Image.create(N, N, false, Image.FORMAT_RGB8)
	for y in N:
		for x in N:
			var o := (y * N + x) * 3
			# soft roll-off so piles never clip hard
			img.set_pixel(x, y, Color(1.0 - exp(-acc[o] * 1.2), 1.0 - exp(-acc[o + 1] * 1.2), 1.0 - exp(-acc[o + 2] * 1.2)))
	img.save_png(OUT)
	print("wrote ", OUT)
	quit()


func _point(acc: PackedFloat32Array, at: Vector2, c: Color) -> void:
	var x0 := floori(at.x - 0.5)
	var y0 := floori(at.y - 0.5)
	var f := at - Vector2(x0 + 0.5, y0 + 0.5)
	for dy in 2:
		for dx in 2:
			var x := x0 + dx
			var y := y0 + dy
			if x < 0 or y < 0 or x >= N or y >= N:
				continue
			var k := (f.x if dx == 1 else 1.0 - f.x) * (f.y if dy == 1 else 1.0 - f.y)
			var o := (y * N + x) * 3
			acc[o] += c.r * k
			acc[o + 1] += c.g * k
			acc[o + 2] += c.b * k


func _disc(acc: PackedFloat32Array, at: Vector2, rad: float, c: Color) -> void:
	rad = maxf(rad, 0.8)
	var x0 := maxi(0, int(at.x - rad * 2.0))
	var x1 := mini(N - 1, int(at.x + rad * 2.0))
	var y0 := maxi(0, int(at.y - rad * 2.0))
	var y1 := mini(N - 1, int(at.y + rad * 2.0))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d2 := (Vector2(x + 0.5, y + 0.5) - at).length_squared() / (rad * rad)
			if d2 < 4.0:
				var k := exp(-d2 * 1.5)
				var o := (y * N + x) * 3
				acc[o] += c.r * k
				acc[o + 1] += c.g * k
				acc[o + 2] += c.b * k
