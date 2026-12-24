extends SceneTree
## Cuts the six medallions out of the desk icon picture the user approved (art/concept/desk_icons/
## desk_icons_v1_gemini.jpeg: shipyard, trade, ships / accept, sets, sort) whole, as drawn: teal glyph, green disc,
## bronze frame with its four points. Nothing is redrawn. The background is keyed out from each cell's border colour
## (a flood from the edge, soft over the anti-aliased rim, colour unmixed from the background there). A seventh, blank,
## is the accept medallion with its glyph covered by the disc's own colour (for the leave key's arrow and the
## shipyard's ship key). Into assets/ui/desk_medals.png: one row of CELL-pixel cells in DeskMedal.ORDER.
## "$G" --headless --path . --audio-driver Dummy -s res://tools/cut_desk_medals.gd   (then --import)

const SRC := "res://art/concept/desk_icons/desk_icons_v1_gemini.jpeg"
const OUT := "res://assets/ui/desk_medals.png"
const CELL := 256 # px: the biggest medallion (accept, the key's face) is ~246 px across on a 3x 390-wide phone
const PAD := 3 # px clear round each medallion in its cell (mipmaps)


func _initialize() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC))
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var cells: Array[Image] = []
	for row in 2:
		for col in 3:
			var cell := img.get_region(Rect2i(col * w / 3, row * h / 2, w / 3, h / 2))
			cells.append(_cut(cell))
	cells.append(_blank(cells[3]))
	var atlas := Image.create(CELL * cells.size(), CELL, false, Image.FORMAT_RGBA8)
	var fill := _edge_colour(cells[0])
	atlas.fill(Color(fill, 0.0)) # (bronze under the clear pixels: no dark fringe in the mipmaps)
	for i in cells.size():
		var m := cells[i]
		m.resize(CELL - PAD * 2, CELL - PAD * 2, Image.INTERPOLATE_LANCZOS)
		atlas.blend_rect(m, Rect2i(Vector2i.ZERO, m.get_size()), Vector2i(i * CELL + PAD, PAD))
	for y in atlas.get_height(): # clear pixels keep the bronze (blend_rect left the fill's colour; make sure)
		for x in atlas.get_width():
			var c := atlas.get_pixel(x, y)
			if c.a < 0.004:
				atlas.set_pixel(x, y, Color(fill, 0.0))
	atlas.save_png(ProjectSettings.globalize_path(OUT))
	print("MEDALS %s %dx%d" % [OUT, atlas.get_width(), atlas.get_height()])
	quit()


static func _bg(cell: Image) -> Color:
	var r := 0.0
	var g := 0.0
	var b := 0.0
	var n := 0
	for x in range(0, cell.get_width(), 8):
		for y in [2, cell.get_height() - 3]:
			var c := cell.get_pixel(x, y)
			r += c.r
			g += c.g
			b += c.b
			n += 1
	return Color(r / n, g / n, b / n)


static func _d(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() * 255.0


## One medallion: the square round its bronze, the background keyed out.
static func _cut(cell: Image) -> Image:
	var bg := _bg(cell)
	var cw := cell.get_width()
	var chh := cell.get_height()
	# the bronze's box (frame and points) gives the centre and size
	var lo := Vector2i(cw, chh)
	var hi := Vector2i(-1, -1)
	for y in range(0, chh, 2):
		for x in range(0, cw, 2):
			var c := cell.get_pixel(x, y)
			if c.r > 0.4 and c.r > c.g and c.g > c.b and c.r - c.b > 0.2:
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	var cen := (lo + hi) / 2
	var half := maxi(hi.x - lo.x, hi.y - lo.y) / 2 + 6
	var sq := cell.get_region(Rect2i(cen.x - half, cen.y - half, half * 2, half * 2))
	var n := half * 2
	# flood from the border over what is near the background: that is the outside (the gaps in the frame included)
	var out := PackedByteArray()
	out.resize(n * n)
	var stack: Array[int] = []
	for i in n:
		stack.append(i)
		stack.append((n - 1) * n + i)
		stack.append(i * n)
		stack.append(i * n + n - 1)
	const FLOOD := 70.0
	while not stack.is_empty():
		var p: int = stack.pop_back()
		if out[p] != 0:
			continue
		var x := p % n
		var y := p / n
		if _d(sq.get_pixel(x, y), bg) > FLOOD:
			continue
		out[p] = 1
		if x > 0: stack.append(p - 1)
		if x < n - 1: stack.append(p + 1)
		if y > 0: stack.append(p - n)
		if y < n - 1: stack.append(p + n)
	for y in n:
		for x in n:
			var c := sq.get_pixel(x, y)
			if out[y * n + x] == 0:
				c.a = 1.0
			else:
				var a := smoothstep(22.0, FLOOD, _d(c, bg))
				if a > 0.0: # (unmixed from the background)
					c = Color((c.r - bg.r * (1.0 - a)) / a, (c.g - bg.g * (1.0 - a)) / a, (c.b - bg.b * (1.0 - a)) / a).clamp()
				c.a = a
			sq.set_pixel(x, y, c)
	return sq


## The accept medallion with its glyph covered by the disc's colour, out to the disc's dark rim.
static func _blank(m: Image) -> Image:
	var b := m.duplicate() as Image
	var n := b.get_width()
	var c := Vector2(n, n) * 0.5
	# the bronze's inner edge: the nearest bronze from the centre along 16 ways, past the glyph (which is teal)
	var r_in := float(n)
	for k in 16:
		var d := Vector2.from_angle(TAU * k / 16.0)
		for s in range(int(n * 0.3), int(n * 0.5)):
			var p := c + d * s
			var px := b.get_pixel(int(p.x), int(p.y))
			if px.r > 0.4 and px.r > px.g and px.r - px.b > 0.2:
				r_in = minf(r_in, s)
				break
	# the disc's colour: the median of the plain disc between the seal glyph and the rim, by brightness
	var samples: Array = []
	for k in 64:
		var p := c + Vector2.from_angle(TAU * k / 64.0) * (r_in * 0.86)
		samples.append(b.get_pixel(int(p.x), int(p.y)))
	samples.sort_custom(func(x: Color, y: Color) -> bool: return x.get_luminance() < y.get_luminance())
	var disc: Color = samples[samples.size() / 3]
	var r_fill := r_in * 0.9 # (the dark outline inside the bronze stays)
	for y in n:
		for x in n:
			var r := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if r < r_fill + 1.0:
				var a := clampf(r_fill + 1.0 - r, 0.0, 1.0)
				var shade := disc.darkened(0.12 * pow(r / r_fill, 2.0))
				var old := b.get_pixel(x, y)
				b.set_pixel(x, y, Color(old.lerp(shade, a), 1.0))
	print("BLANK r_in %.1f of %d, disc %s" % [r_in, n, disc])
	return b


static func _edge_colour(m: Image) -> Color:
	var n := m.get_width()
	for x in range(n / 2, n):
		var c := m.get_pixel(x, n / 2)
		if c.a > 0.9 and c.r > 0.4 and c.r > c.g and c.r - c.b > 0.2:
			return Color(c.r, c.g, c.b)
	return Color(0.65, 0.5, 0.33)
