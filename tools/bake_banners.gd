extends SceneTree
## Bakes the trade screen's two long cloth banners (PortBanner, scripts/ui/port_banner.gd; the user, 2026-12-23: "The
## planet name should have banners on both sides, one showing the rank ... the other showing the faction", "The
## banners need a nice design and should extend down from off screen"): one flat-lit picture per cloth, W x H texels,
## the foot at the bottom, the top running on past the screen's edge. Woven cloth (a twill and stray threads), an
## ornamented border, a pattern woven into the field, an ogee foot with a bronze cap and tassel at its point, and wear
## (dirt, a frayed edge). Folds and sway are the mesh's (PortBanner), not painted.
##   faction_0..3 (GoodsCard.SUITS: Ossuren ribs and dunes, Vael drops, Karst furnace plates, Nacre shells), the
##   emperor (sun rays, ivory and gold), nobody (plain undyed), want (dark with gold; the card is drawn live on it).
##   The factions and the Emperor carry their crest (assets/ui/logos/logos.png, tools/bake_logos.gd) on a darkened field.
## Our own art, painted per texel (no window needed). Writes assets/ui/banners/<name>.png; they import as plain Images
## (importer="image") and PortBanner mipmaps them in code.
##   "$G" --headless --path . -s res://tools/bake_banners.gd   then   "$G" --headless --path . --import

const W := 160 # (the same as PortBanner.TEX_W, TEX_H, TEX_TIP, TEX_SIDE, TEX_EMB: change both)
const H := 1120
const TIP := 1060 # the foot's point, in texels from the top
const SIDE := 960 # where the straight sides end and the ogee begins
const EMB_Y := 770 # the emblem's (or the want card's) middle
const OUT := "res://assets/ui/banners"

var noise := FastNoiseLite.new()
var fine := FastNoiseLite.new()
var logos: Image
const CREST := 150.0 # the crest's square on the cloth, in texels (its frame is taller than wide: ~120 across)


func _initialize() -> void:
	noise.seed = 11
	noise.frequency = 0.012
	fine.seed = 23
	fine.frequency = 0.09
	logos = Image.load_from_file(ProjectSettings.globalize_path(GoodsCard.LOGO_PATH))
	logos.convert(Image.FORMAT_RGBA8)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for k in 4:
		var row: Dictionary = GoodsCard.SUITS[k]
		_bake("faction_%d" % k, (row.deep as Color).darkened(0.18 if k != 2 else 0.0), row.metal, k)
	_bake("emperor", Color(0.62, 0.57, 0.44), Color(0.98, 0.84, 0.46), 4)
	_bake("nobody", Color(0.3, 0.27, 0.23), Color(0.7, 0.62, 0.5), 5)
	_bake("want", Color(0.075, 0.065, 0.09), Color(0.95, 0.74, 0.38), 6)
	print("BANNERS done")
	quit()


func _hash(x: float, y: float) -> float:
	return fposmod(sin(x * 127.1 + y * 311.7) * 43758.5453, 1.0)


## The foot's lower edge at x: an ogee into a point at the middle (S-shaped, pointed at the tip).
func _edge_y(x: float) -> float:
	var t := absf(x - W * 0.5) / (W * 0.5)
	var s := t * t * (3.0 - 2.0 * t)
	var f := (1.0 - s) * 0.62 + (1.0 - t) * 0.38
	return SIDE + (TIP - SIDE) * f


## Distance in from the cloth's edge (sides and foot), in texels; negative outside.
func _inside(x: float, y: float) -> float:
	var ds := minf(x + 0.5, W - 0.5 - x)
	var ey := _edge_y(x)
	var slope := absf(_edge_y(x + 1.0) - _edge_y(x - 1.0)) * 0.5
	var db := (ey - y) / sqrt(1.0 + slope * slope)
	return minf(ds, db)


func _bake(name: String, cloth: Color, metal: Color, kind: int) -> void:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var em_c := Vector2(W * 0.5, EMB_Y)
	var em_r := W * 0.36
	var trim := cloth.lerp(metal, 0.55)
	for y in H:
		for x in W:
			var d := _inside(x, y)
			if d < -1.0:
				continue
			var fx := float(x)
			var fy := float(y)
			# the weave: a fine twill, stray threads across and down, a slow unevenness of dye
			var tw := 1.0 + (0.045 if (x + y) % 6 < 3 else -0.045)
			tw += (_hash(0.0, fy) - 0.5) * 0.07 + (_hash(fx, 0.0) - 0.5) * 0.05
			tw += noise.get_noise_2d(fx * 0.6, fy) * 0.08
			var c := cloth
			# woven into the field: the side's own pattern, tone on tone
			var pat := _pattern(kind, fx, fy, em_c)
			c = c.lerp(cloth.lerp(metal, 0.5), pat * 0.55)
			# the border: a rolled hem, a thin line, a band of lozenges, a thin line
			if d < 4.0:
				c = cloth.darkened(0.35)
			elif d < 5.5:
				c = metal.darkened(0.1)
			elif d < 15.0:
				var along := fy if _edge_y(fx) - fy > 12.0 or absf(fx - W * 0.5) > W * 0.47 else fx * 1.6
				var m := fposmod(along, 16.0) - 8.0
				var q := (d - 10.25) # across the band
				var lz := absf(m) * 0.62 + absf(q) * 1.1
				c = cloth.darkened(0.2)
				if lz < 4.0:
					c = trim.lerp(metal, 0.5)
				elif lz < 5.0:
					c = metal.darkened(0.45)
			elif d < 16.5:
				c = metal.darkened(0.1)
			# the roundel with the emblem (or the place for the want card)
			var de := Vector2(fx, fy).distance_to(em_c)
			if kind <= 4:
				pass # (the crest brings its own frame and dark field)
			elif kind != 6 and kind != 5:
				if de < em_r:
					c = cloth.darkened(0.45).lerp(cloth, smoothstep(em_r * 0.2, em_r, de) * 0.4)
				if absf(de - em_r) < 3.0:
					c = metal
				elif absf(de - em_r - 6.0) < 1.2:
					c = metal.darkened(0.3)
			elif kind == 6:
				# a gold-edged plate the card hangs on
				# (PortBanner's card is 0.66 x 1.1 of the width; the plate shows a margin round it)
				var pr := Rect2(W * 0.5 - W * 0.37, EMB_Y - W * 0.6, W * 0.74, W * 1.2)
				if pr.grow(3.0).has_point(Vector2(fx, fy)) and not pr.has_point(Vector2(fx, fy)):
					c = metal.darkened(0.15)
				elif pr.has_point(Vector2(fx, fy)):
					c = cloth.darkened(0.4)
			c = Color(c.r * tw, c.g * tw, c.b * tw)
			# light falling down the length (the cloth is lit from above) and a faint warm bloom on the middle
			c = c.lightened(0.05 * (1.0 - fy / H))
			# wear: dirt in slow patches, darker toward the foot; pale rubbed threads on the border
			var dirt := maxf(noise.get_noise_2d(fx * 1.4 + 300.0, fy * 0.9), 0.0)
			c = c.darkened(dirt * 0.22 + 0.12 * smoothstep(SIDE - 200.0, TIP, fy))
			if d > 5.5 and d < 15.0 and fine.get_noise_2d(fx, fy * 0.5) > 0.55:
				c = c.lightened(0.18)
			# a frayed edge: notches and loose threads where the fine noise says so
			var fray := fine.get_noise_2d(fx * 1.7 + 50.0, fy * 1.7)
			var a := clampf(d + 1.0, 0.0, 1.0)
			if d < 2.5 and fray > 0.3:
				a *= 0.0 if d < 1.5 else 0.5
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	if kind <= 4: # the faction's crest (the Emperor's for kind 4), from the logos
		_emblem(img, logos.get_region(GoodsCard.crest_rect(kind)), em_c, CREST)
	_tassel(img, metal)
	img.save_png(ProjectSettings.globalize_path("%s/%s.png" % [OUT, name]))
	print("BANNER ", name)


## 0..1: how much of the side's own pattern is woven in here.
func _pattern(kind: int, x: float, y: float, em: Vector2) -> float:
	match kind:
		0: # Ossuren: dunes (wavy bands across) under ribbed arches
			var dune := fposmod(y + 7.0 * sin(x * 0.07 + floorf(y / 30.0) * 1.7), 30.0)
			var v := 1.0 - smoothstep(0.0, 2.2, absf(dune - 15.0))
			var rib := fposmod(y, 120.0)
			var arch := absf(Vector2(x - W * 0.5, rib - 110.0).length() - 46.0)
			return maxf(v * 0.8, 1.0 - smoothstep(1.0, 3.0, arch))
		1: # Vael: drops in a staggered lattice, a thin glassy diamond net between
			var cx := 36.0
			var cy := 44.0
			var row := floorf(y / cy)
			var lx := fposmod(x + (cx * 0.5 if int(row) % 2 == 1 else 0.0), cx) - cx * 0.5
			var ly := fposmod(y, cy) - cy * 0.5
			var p := Vector2(lx, ly)
			var drop := p.distance_to(Vector2(0, 4)) - 7.0
			if ly < 4.0: # the drop's point, up to (0, -12)
				var hw := 7.0 * (ly + 12.0) / 16.0
				drop = minf(drop, maxf(absf(lx) - hw, -(ly + 12.0)))
			var net := minf(absf(fposmod(x + y * 0.82, 36.0) - 18.0), absf(fposmod(x - y * 0.82, 36.0) - 18.0))
			return maxf(1.0 - smoothstep(0.0, 1.5, drop), (1.0 - smoothstep(0.3, 1.0, net)) * 0.45)
		2: # Karst: furnace plates, dark seams, rivets at the corners
			var pw := 44.0
			var ph := 34.0
			var r := floorf(y / ph)
			var px := fposmod(x + (pw * 0.5 if int(r) % 2 == 1 else 0.0), pw)
			var py := fposmod(y, ph)
			var seam := minf(minf(px, pw - px), minf(py, ph - py))
			var rv := minf(Vector2(px, py).distance_to(Vector2(5, 5)), Vector2(px, py).distance_to(Vector2(pw - 5, ph - 5)))
			var v := 0.35 * (1.0 - smoothstep(1.0, 2.2, seam))
			return maxf(v, 1.0 - smoothstep(1.4, 2.4, rv)) + 0.15 * smoothstep(3.0, 10.0, seam) * (1.0 - py / ph)
		3: # Nacre: shells, fish-scale rows of arcs
			var sw := 30.0
			var sh := 18.0
			var r := floorf(y / sh)
			var lx := fposmod(x + (sw * 0.5 if int(r) % 2 == 1 else 0.0), sw) - sw * 0.5
			var ly := fposmod(y, sh)
			var arc := absf(Vector2(lx, ly).length() - 14.0)
			var ridge := 0.0
			if ly > 0.0 and Vector2(lx, ly).length() < 14.0:
				var ang := atan2(ly, lx)
				ridge = 0.35 * (1.0 - smoothstep(0.0, 0.08, absf(fposmod(ang, 0.4) - 0.2)))
			return maxf(1.0 - smoothstep(0.6, 1.8, arc), ridge)
		4: # the Emperor: rays from the sun, alternating
			var dv := Vector2(x, y) - em
			var ang := atan2(dv.y, dv.x)
			var ray := 0.5 + 0.5 * cos(ang * 16.0)
			return smoothstep(0.55, 0.75, ray) * (1.0 - smoothstep(380.0, 640.0, dv.length())) * 0.8
		5: # nobody: a plain broad stripe either side
			var t := absf(x - W * 0.5)
			return 0.5 * (1.0 - smoothstep(0.0, 1.5, absf(t - W * 0.26) - 3.0))
		6: # the want banner: a faint lattice of small lozenges
			var m := absf(fposmod(x, 20.0) - 10.0) + absf(fposmod(y + 10.0 * floorf(x / 20.0), 20.0) - 10.0)
			return 0.5 * (1.0 - smoothstep(1.5, 3.0, m))
	return 0.0


## A picture (the crest) laid on the cloth, size texels across, centred on c.
func _emblem(img: Image, em: Image, c: Vector2, size: float) -> void:
	em.resize(int(size), int(size), Image.INTERPOLATE_LANCZOS)
	var o := Vector2i(c - Vector2(size, size) * 0.5)
	for y in em.get_height():
		for x in em.get_width():
			var p := em.get_pixel(x, y)
			if p.a < 0.01:
				continue
			var q := o + Vector2i(x, y)
			var b := img.get_pixelv(q)
			img.set_pixelv(q, Color(b.r, b.g, b.b, b.a).lerp(Color(p.r, p.g, p.b, b.a), p.a))


## The Emperor's sun: a gold disc with a dark ring and sixteen rays.
func _sun(img: Image, c: Vector2, r: float, gold: Color) -> void:
	for y in range(int(c.y - r * 1.4), int(c.y + r * 1.4)):
		for x in range(int(c.x - r * 1.4), int(c.x + r * 1.4)):
			var d := Vector2(x, y).distance_to(c)
			var ang := atan2(y - c.y, x - c.x)
			var ray := r * (1.05 + 0.32 * maxf(cos(ang * 8.0), 0.0) + 0.16 * maxf(cos(ang * 8.0 + PI), 0.0))
			var b := img.get_pixel(x, y)
			if b.a < 0.5:
				continue
			var col := Color()
			var k := 0.0
			if d < r * 0.62:
				col = gold.lightened(0.15 * (1.0 - d / r))
				k = 1.0
			elif d < r * 0.72:
				col = gold.darkened(0.5)
				k = 1.0
			elif d < ray:
				col = gold.darkened(0.08)
				k = 1.0 - smoothstep(ray - 1.5, ray, d)
			if k > 0.0:
				img.set_pixel(x, y, Color(b.r, b.g, b.b, b.a).lerp(Color(col.r, col.g, col.b, b.a), k))


## A bronze cap at the point and a tassel of threads hanging from it.
func _tassel(img: Image, metal: Color) -> void:
	var bronze := Color(0.78, 0.55, 0.28)
	var c := Vector2(W * 0.5, TIP + 6.0)
	for y in range(int(TIP - 6), H):
		for x in W:
			var p := Vector2(x, y)
			var col := Color(0, 0, 0, 0)
			# the cap: a bronze bell, lit on its left
			var q := (p - c) / Vector2(11.0, 9.0)
			if q.length() < 1.0:
				var lit := clampf(0.6 - q.x * 0.5 - q.y * 0.3, 0.0, 1.0)
				col = bronze.darkened(0.45).lerp(bronze.lightened(0.35), lit)
				col.a = clampf((1.0 - q.length()) * 9.0, 0.0, 1.0)
			# a bead under it
			var bd := p.distance_to(c + Vector2(0, 13))
			if bd < 4.5 and col.a < 0.5:
				col = bronze.lightened(0.2 if p.x < c.x else -0.1)
				col.a = clampf((4.5 - bd) * 2.0, 0.0, 1.0)
			# the threads, spreading and thinning to their ends
			var ty := y - (c.y + 16.0)
			var tl := float(H - 4) - (c.y + 16.0)
			if ty > 0.0 and col.a < 0.5:
				var u := ty / tl
				var half := 4.0 + 7.0 * u
				var dx := x - c.x
				if absf(dx) < half:
					var strand := fposmod(dx / half * 6.0 + 0.5 * sin(ty * 0.15), 1.0)
					var on := 1.0 - smoothstep(0.25, 0.5, absf(strand - 0.5))
					var tc := metal.lerp(bronze, 0.5).darkened(0.1 + 0.4 * u)
					col = Color(tc.r, tc.g, tc.b, on * (1.0 - smoothstep(0.75, 1.0, u + _hash(floorf(dx * 1.5), 0.0) * 0.15)))
			if col.a > 0.0:
				var b := img.get_pixel(x, y)
				img.set_pixel(x, y, b.lerp(col, col.a) if b.a > 0.0 else col)
