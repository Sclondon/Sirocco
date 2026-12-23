extends SceneTree
## Bakes Sirocco's panel kit (Kit, scripts/ui/kit.gd) into ONE atlas, assets/ui/kit/kit.png, at Kit.DENSITY texels per
## UI unit, plus the page backdrop tile back.png. Our own art after the approved concept
## (art/concept/ui/02_guild_panels.png): pale cracked ceramic, worn dark bronze, near-black glass with a thin amber
## line; teal only on the main-action pieces; corners plain heavy bronze brackets. Each piece is a signed-distance
## shape painted in layers, lit from the top left. Pieces sit where Kit.PIECES says.
##   "$G" --headless --path . -s res://tools/bake_kit.gd   then   "$G" --headless --path . --import

const D := Kit.DENSITY
const LIGHT := Vector2(-0.6, -0.8) # toward the light, up and left

const OUTLINE := Color(0.13, 0.1, 0.075)
const AMBER := Color(1.0, 0.7, 0.3)
const TEAL := Color(0.45, 0.97, 0.87)
# the glass is see-through (the user, 2026-12-22: "It should be semi transparent to show the planet beneath"): how
# dark each glass is over what is behind it. Wells lightest, so the planet shows; slots darker, so names, prices and
# models stay readable over a bright world (a slot in a well is ~0.8 dark); the panel frame's glass between.
const GLASS_FRAME := 0.62
const GLASS_INSET := 0.33
const GLASS_SLOT := 0.7

var nm := FastNoiseLite.new() # mottling
var nc := FastNoiseLite.new() # cracks
var nc2 := FastNoiseLite.new() # hairline cracks
var ns := FastNoiseLite.new() # specks and wear
var img: Image
var ox := 0.0 # the current piece's place in the atlas (units), so the noise differs piece to piece
var oy := 0.0
var glass_a := 1.0 # the alpha _glass gives (set per piece; 1 for pieces that stay solid)


func _initialize() -> void:
	nm.seed = 11
	nm.frequency = 0.045
	nm.fractal_octaves = 3
	nc.seed = 5
	nc.frequency = 0.018
	nc.fractal_octaves = 2
	nc2.seed = 23
	nc2.frequency = 0.05
	nc2.fractal_octaves = 1
	ns.seed = 7
	ns.frequency = 0.5
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/kit"))
	img = Image.create(Kit.SIZE.x * D, Kit.SIZE.y * D, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for name: String in Kit.PIECES:
		var r: Array = Kit.PIECES[name][0]
		_paint(name, r[0], r[1], r[2], r[3])
		print("PIECE ", name)
	img.save_png(Kit.PATH)
	_back()
	for skin: String in Kit.SKINS:
		_variant(skin)
		print("SKIN ", skin)
	print("KIT done")
	quit()


func _paint(name: String, x0: int, y0: int, w: int, h: int) -> void:
	ox = x0
	oy = y0
	glass_a = {"frame": GLASS_FRAME, "inset": GLASS_INSET, "slot": GLASS_SLOT, "slot_on": GLASS_SLOT}.get(name, 1.0)
	var f := Callable(self, "_p_" + name)
	for py in h * D:
		for px in w * D:
			var u := (px + 0.5) / D
			var v := (py + 0.5) / D
			var c: Color = f.call(u, v, float(w), float(h))
			img.set_pixel(x0 * D + px, y0 * D + py, c)


# ---------------------------------------------------------------- shapes (negative inside)

func _chamf(p: Vector2, half: Vector2, c: float) -> float:
	var q := p.abs() - half
	return maxf(maxf(q.x, q.y), (q.x + q.y + c) * 0.70711)


func _box(p: Vector2, half: Vector2) -> float:
	var q := p.abs() - half
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)


func _oct(p: Vector2, r: float) -> float:
	var q := p.abs()
	return maxf(maxf(q.x, q.y), (q.x + q.y) * 0.70711) - r


## The outward normal of a shape at p, by differences.
func _grad(sd: Callable, p: Vector2) -> Vector2:
	var e := 0.25
	var g := Vector2(sd.call(p + Vector2(e, 0)) - sd.call(p - Vector2(e, 0)), sd.call(p + Vector2(0, e)) - sd.call(p - Vector2(0, e)))
	return g.normalized() if g.length() > 0.0001 else Vector2.ZERO


func _alpha(sd: float) -> float:
	return clampf(0.5 - sd * D, 0.0, 1.0)


# ---------------------------------------------------------------- materials

func _sh(c: Color, k: float) -> Color:
	var o := c.lightened(k) if k > 0.0 else c.darkened(-k)
	o.a = c.a
	return o


func _ceramic(u: float, v: float) -> Color:
	var x := u + ox * 1.7
	var y := v + oy * 1.3
	var c := Color(0.84, 0.8, 0.71)
	c = _sh(c, nm.get_noise_2d(x, y) * 0.07)
	var s := ns.get_noise_2d(x, y)
	if s > 0.62:
		c = _sh(c, -0.14)
	elif s < -0.7:
		c = _sh(c, 0.05)
	# cracks: thin dark lines where the noise crosses zero
	var k := absf(nc.get_noise_2d(x, y))
	if k < 0.022:
		c = c.lerp(Color(0.5, 0.44, 0.36), 0.75 * (1.0 - k / 0.022))
	var k2 := absf(nc2.get_noise_2d(x, y))
	if k2 < 0.012 and nm.get_noise_2d(y * 0.7, x * 0.7) > 0.1:
		c = c.lerp(Color(0.6, 0.55, 0.47), 0.5)
	return c


func _bronze(u: float, v: float, base := Color(0.38, 0.29, 0.19)) -> Color:
	var x := u + ox * 1.3
	var y := v + oy * 1.9
	var c := _sh(base, nm.get_noise_2d(x * 1.6, y * 1.6) * 0.12)
	var w := ns.get_noise_2d(x * 0.4, y * 0.4)
	if w > 0.45:
		c = c.lerp(Color(0.56, 0.45, 0.31), (w - 0.45) * 1.4) # worn bright
	c = _sh(c, sin((x * 0.9 + y * 0.15) + nm.get_noise_2d(x * 3.0, y) * 4.0) * 0.025) # brushed
	return c


func _glass(u: float, v: float, h: float, k := 1.0) -> Color:
	var t := clampf(v / maxf(h, 1.0), 0.0, 1.0)
	var c := Color(0.085, 0.075, 0.06).lerp(Color(0.05, 0.045, 0.04), t)
	c = _sh(c, nm.get_noise_2d((u + ox) * 2.0, (v + oy) * 2.0) * 0.04)
	return Color(c.r * k, c.g * k, c.b * k, glass_a)


func _teal_glass(u: float, v: float, h: float) -> Color:
	var t := clampf(v / maxf(h, 1.0), 0.0, 1.0)
	var c := Color(0.11, 0.36, 0.34).lerp(Color(0.04, 0.17, 0.17), t)
	if t < 0.42:
		c = _sh(c, 0.06 * (1.0 - t / 0.42)) # a soft sheen on top
	return _sh(c, nm.get_noise_2d((u + ox) * 2.0, (v + oy) * 2.0) * 0.04)


## A raised band from depth a to b: lit on its outer slope by the light, shadowed on its inner slope.
func _band(c: Color, d: float, a: float, b: float, g: Vector2, w: float, k := 0.45) -> Color:
	var lt := g.dot(LIGHT)
	if d - a < w:
		c = _sh(c, lt * k * (1.0 - (d - a) / w))
	if b - d < w:
		c = _sh(c, -lt * k * 0.8 * (1.0 - (b - d) / w))
	return c


func _over(dst: Color, src: Color, a: float) -> Color:
	var o := dst.lerp(src, clampf(a, 0.0, 1.0))
	o.a = lerpf(dst.a, 1.0, clampf(a, 0.0, 1.0)) # (a line painted over see-through glass is solid)
	return o


# ---------------------------------------------------------------- pieces

## The panel: a ceramic band, a bronze lip, glass inside with a thin amber line, heavy bronze corner brackets.
func _p_frame(u: float, v: float, w: float, h: float) -> Color:
	var p := Vector2(u - w * 0.5, v - h * 0.5)
	var half := Vector2(w * 0.5 - 0.5, h * 0.5 - 0.5)
	var sdf := func(q: Vector2) -> float: return _chamf(q, half, 16.0)
	var sd: float = sdf.call(p)
	if sd > 0.5:
		return Color(0, 0, 0, 0)
	var d := -sd
	var g := _grad(sdf, p)
	var c: Color
	# outside in: the ceramic band (rounded, soft light), a step down onto a narrower ceramic ledge, then a bronze lip
	# in two tiers, then the glass with its amber line
	if d < 1.5:
		c = OUTLINE
	elif d < 23.0:
		c = _band(_ceramic(u, v), d, 1.5, 23.0, g, 9.0, 0.3)
	elif d < 23.8:
		c = _sh(_ceramic(u, v), -0.55)
	elif d < 28.5:
		c = _sh(_ceramic(u, v), -0.12 - g.dot(LIGHT) * 0.22 * (1.0 - (d - 23.8) / 4.7))
	elif d < 29.3:
		c = OUTLINE
	elif d < 33.0:
		c = _band(_bronze(u, v), d, 29.3, 33.0, g, 1.6, 0.45)
	elif d < 33.6:
		c = Color(0.1, 0.075, 0.05)
	elif d < 37.0:
		c = _band(_bronze(u, v, Color(0.3, 0.23, 0.15)), d, 33.6, 37.0, g, 1.2, 0.4)
	else:
		c = _glass(u, v, h)
		if d < 39.0:
			c = _sh(c, -0.4)
		elif d < 40.4:
			c = _over(c, AMBER, 0.85)
	c = _bracket(c, u, v, w, h, p, sd, 58.0, 34.0)
	c.a = _alpha(sd) * c.a
	return c


## A heavy plain bronze L at each corner: arms `l` long and `t` thick, a groove along it and one diamond stud.
func _bracket(c: Color, u: float, v: float, w: float, h: float, p: Vector2, frame_sd: float, l: float, t: float) -> Color:
	var bsd := func(q: Vector2) -> float:
		var f := Vector2(minf(q.x + w * 0.5, w * 0.5 - q.x), minf(q.y + h * 0.5, h * 0.5 - q.y))
		var a := _chamf(f - Vector2(l * 0.5, t * 0.5), Vector2(l * 0.5, t * 0.5), 12.0) # (arm ends cut at an angle)
		var b := _chamf(f - Vector2(t * 0.5, l * 0.5), Vector2(t * 0.5, l * 0.5), 12.0)
		return maxf(minf(a, b), _chamf(q, Vector2(w * 0.5 - 0.5, h * 0.5 - 0.5), 16.0))
	var sd: float = bsd.call(p)
	if sd > 0.5:
		# a drop shadow off the bracket onto what is under it, down and right
		var sh: float = bsd.call(p - Vector2(1.6, 2.0))
		if sh < 0.0:
			return _sh(c, -0.35)
		return c
	var d := -sd
	var g := _grad(bsd, p)
	var f := Vector2(minf(u, w - u), minf(v, h - v))
	var b := _band(_bronze(u, v, Color(0.35, 0.265, 0.17)), d, 0.0, 99.0, g, 4.0, 0.4)
	if d < 0.9:
		b = OUTLINE
	# the groove: an L 9 units in from the outer edges
	var gr := (absf(f.y - 12.0) < 0.9 and f.x > 12.0 and f.x < l - 9.0) or (absf(f.x - 12.0) < 0.9 and f.y > 12.0 and f.y < l - 9.0)
	var hi := (absf(f.y - 13.5) < 0.6 and f.x > 13.0 and f.x < l - 9.0) or (absf(f.x - 13.5) < 0.6 and f.y > 13.0 and f.y < l - 9.0)
	if gr:
		b = _sh(b, -0.5)
	elif hi:
		b = _sh(b, 0.18)
	# the stud
	var sdist := absf(f.x - 23.0) + absf(f.y - 23.0)
	if sdist < 6.5:
		b = _sh(_bronze(u, v, Color(0.5, 0.39, 0.25)), 0.12 if (f.x + f.y) < 46.0 else -0.12)
		if sdist > 5.3:
			b = _sh(b, -0.35)
	return c.lerp(b, _alpha(sd))


## A glass well in a bronze rim, an amber line inside, a small bronze joint at each corner.
func _p_inset(u: float, v: float, w: float, h: float) -> Color:
	var p := Vector2(u - w * 0.5, v - h * 0.5)
	var sdf := func(q: Vector2) -> float: return _chamf(q, Vector2(w * 0.5 - 0.5, h * 0.5 - 0.5), 7.0)
	var sd: float = sdf.call(p)
	if sd > 0.5:
		return Color(0, 0, 0, 0)
	var d := -sd
	var g := _grad(sdf, p)
	var c: Color
	if d < 1.2:
		c = OUTLINE
	elif d < 10.0:
		c = _band(_bronze(u, v), d, 1.2, 10.0, g, 2.5, 0.5)
	else:
		c = _glass(u, v, h, 0.8)
		if d < 11.2:
			c = _sh(c, -0.5)
		elif d < 12.6:
			c = _over(c, AMBER, 0.7)
	var f := Vector2(minf(u, w - u), minf(v, h - v))
	if f.x + f.y < 22.0 and d >= 1.2:
		c = _band(_bronze(u, v, Color(0.42, 0.32, 0.21)), 22.0 - f.x - f.y, 0.0, 99.0, -Vector2(signf(p.x), signf(p.y)).normalized(), 2.5, 0.5)
		if f.x + f.y > 21.0:
			c = OUTLINE
	c.a = _alpha(sd) * c.a
	return c


func _slot(u: float, v: float, w: float, h: float, lit: bool) -> Color:
	var p := Vector2(u - w * 0.5, v - h * 0.5)
	var sdf := func(q: Vector2) -> float: return _chamf(q, Vector2(w * 0.5 - 0.5, h * 0.5 - 0.5), 12.0)
	var sd: float = sdf.call(p)
	if sd > 0.5:
		return Color(0, 0, 0, 0)
	var d := -sd
	var g := _grad(sdf, p)
	var c: Color
	if d < 1.0:
		c = OUTLINE
	elif d < 5.5:
		c = _band(_bronze(u, v, Color(0.46, 0.35, 0.22) if lit else Color(0.36, 0.275, 0.18)), d, 1.0, 5.5, g, 1.8, 0.5)
	else:
		c = _glass(u, v, h, 1.25)
		if d < 6.5:
			c = _sh(c, -0.5)
		elif d < (8.0 if lit else 7.5):
			c = _over(c, AMBER, 1.0 if lit else 0.4)
		elif lit and d < 20.0:
			c = _over(c, AMBER, 0.2 * (1.0 - (d - 8.0) / 12.0))
	c.a = _alpha(sd) * c.a
	return c


func _p_slot(u: float, v: float, w: float, h: float) -> Color:
	return _slot(u, v, w, h, false)


func _p_slot_on(u: float, v: float, w: float, h: float) -> Color:
	return _slot(u, v, w, h, true)


## Buttons: 0 bronze, 1 main (teal glass), 2 pressed, 3 off, 4 tab on (bronze with the amber line).
func _btn(u: float, v: float, w: float, h: float, kind: int) -> Color:
	var p := Vector2(u - w * 0.5, v - h * 0.5)
	var sdf := func(q: Vector2) -> float: return _chamf(q, Vector2(w * 0.5 - 0.5, h * 0.5 - 0.5), 10.0)
	var sd: float = sdf.call(p)
	if sd > 0.5:
		return Color(0, 0, 0, 0)
	var d := -sd
	var g := _grad(sdf, p)
	var rim := Color(0.4, 0.3, 0.2)
	if kind == 2:
		rim = Color(0.3, 0.23, 0.15)
	elif kind == 3:
		rim = Color(0.25, 0.225, 0.2)
	var c: Color
	if d < 1.0:
		c = OUTLINE
	elif d < 4.5:
		c = _band(_bronze(u, v, rim), d, 1.0, 4.5, -g if kind == 2 else g, 1.6, 0.55)
	elif d < 5.3:
		c = Color(0.08, 0.06, 0.045)
	else:
		var t := clampf(v / h, 0.0, 1.0)
		match kind:
			1:
				c = _teal_glass(u, v, h)
				if d < 6.6:
					c = _over(c, TEAL, 0.9)
			2:
				c = _sh(_bronze(u, v, Color(0.14, 0.105, 0.07)), -0.1 * (1.0 - t))
				if d < 7.0 and d > 5.8:
					c = _over(c, AMBER, 0.45)
			3:
				c = Color(0.19, 0.17, 0.15).lerp(Color(0.15, 0.135, 0.12), t)
			4:
				c = _sh(_bronze(u, v, Color(0.33, 0.25, 0.165)), 0.06 * (1.0 - t) - 0.04 * t)
				if d < 7.0 and d > 5.8:
					c = _over(c, AMBER, 1.0)
			_:
				# dark bronze, like the concept's glass buttons, with a thin amber edge
				c = _sh(_bronze(u, v, Color(0.2, 0.15, 0.1)).darkened(0.5), 0.05 * (1.0 - t) - 0.03 * t)
				if d < 7.6 and d > 5.6:
					c = _over(c, AMBER, 0.85)
	c.a = _alpha(sd)
	return c


func _p_btn(u: float, v: float, w: float, h: float) -> Color:
	return _btn(u, v, w, h, 0)


func _p_btn_main(u: float, v: float, w: float, h: float) -> Color:
	return _btn(u, v, w, h, 1)


func _p_btn_down(u: float, v: float, w: float, h: float) -> Color:
	return _btn(u, v, w, h, 2)


func _p_btn_off(u: float, v: float, w: float, h: float) -> Color:
	return _btn(u, v, w, h, 3)


func _p_tab_on(u: float, v: float, w: float, h: float) -> Color:
	return _btn(u, v, w, h, 4)


func _round(u: float, v: float, w: float, h: float, main: bool) -> Color:
	var p := Vector2(u - w * 0.5, v - h * 0.5)
	var r := w * 0.5 - 1.0
	var sdf := func(q: Vector2) -> float: return q.length() - r
	var sd: float = sdf.call(p)
	if sd > 0.5:
		return Color(0, 0, 0, 0)
	var d := -sd
	var g := _grad(sdf, p)
	var c: Color
	if d < 1.5:
		c = OUTLINE
	elif d < 8.0:
		c = _band(_bronze(u, v), d, 1.5, 8.0, g, 2.5, 0.55)
	elif d < 9.0:
		c = Color(0.08, 0.06, 0.045)
	elif main:
		c = _teal_glass(u, v, h)
		if d < 10.2:
			c = _over(c, TEAL, 0.9)
	else:
		c = _bronze(u, v, Color(0.42, 0.32, 0.21))
		c = _sh(c, -p.normalized().dot(LIGHT) * 0.12 * (p.length() / r)) # dished
	c.a = _alpha(sd)
	return c


func _p_round(u: float, v: float, w: float, h: float) -> Color:
	return _round(u, v, w, h, false)


func _p_round_main(u: float, v: float, w: float, h: float) -> Color:
	return _round(u, v, w, h, true)


func _p_bar_back(u: float, v: float, w: float, h: float) -> Color:
	var p := Vector2(u - w * 0.5, v - h * 0.5)
	var sdf := func(q: Vector2) -> float: return _chamf(q, Vector2(w * 0.5 - 0.5, h * 0.5 - 0.5), 3.0)
	var sd: float = sdf.call(p)
	if sd > 0.5:
		return Color(0, 0, 0, 0)
	var d := -sd
	var c: Color
	if d < 0.8:
		c = OUTLINE
	elif d < 3.0:
		c = _band(_bronze(u, v), d, 0.8, 3.0, _grad(sdf, p), 1.0, 0.5)
	else:
		c = _glass(u, v, h, 0.7)
	c.a = _alpha(sd)
	return c


## The fill: amber cells, 7 units apart, so the tiled middle (28) repeats whole.
func _p_bar_fill(u: float, v: float, w: float, h: float) -> Color:
	var p := Vector2(u - w * 0.5, v - h * 0.5)
	var sd := _chamf(p, Vector2(w * 0.5 - 0.5, h * 0.5 - 4.5), 2.0)
	if sd > 0.5:
		return Color(0, 0, 0, 0)
	var t := clampf((v - 4.0) / (h - 8.0), 0.0, 1.0)
	var c := Color(1.0, 0.78, 0.42).lerp(Color(0.82, 0.48, 0.16), t)
	if fposmod(u, 7.0) > 5.6:
		c = Color(0.3, 0.17, 0.06)
	c.a = _alpha(sd)
	return c


func _p_divider(u: float, v: float, w: float, h: float) -> Color:
	var end := minf(u, w - u)
	if end < 14.0:
		var p := Vector2(end - 7.0, v - h * 0.5)
		var sdf := func(q: Vector2) -> float: return _chamf(q, Vector2(6.5, h * 0.5 - 0.5), 3.0)
		var sd: float = sdf.call(p)
		if sd > 0.5:
			return Color(0, 0, 0, 0)
		var c := OUTLINE if -sd < 0.9 else _band(_bronze(u, v, Color(0.36, 0.27, 0.18)), -sd, 0.9, 99.0, _grad(sdf, p), 2.0, 0.55)
		c.a = _alpha(sd)
		return c
	var sd2 := absf(v - h * 0.5) - 3.5
	if sd2 > 0.5:
		return Color(0, 0, 0, 0)
	var c2 := OUTLINE if -sd2 < 0.7 else _band(_ceramic(u, v), -sd2, 0.7, 99.0, Vector2(0, signf(v - h * 0.5)), 1.4, 0.4)
	c2.a = _alpha(sd2)
	return c2


## The approve seal: an octagon of ceramic and bronze; lit (teal glass) when the exchange can be approved.
func _seal(u: float, v: float, w: float, h: float, on: bool) -> Color:
	var p := Vector2(u - w * 0.5, v - h * 0.5)
	var sdf := func(q: Vector2) -> float: return _oct(q, w * 0.5 - 1.0)
	var sd: float = sdf.call(p)
	if sd > 0.5:
		return Color(0, 0, 0, 0)
	var d := -sd
	var g := _grad(sdf, p)
	var c: Color
	if d < 1.5:
		c = OUTLINE
	elif d < 17.0:
		c = _band(_ceramic(u, v), d, 1.5, 17.0, g, 3.5)
		# bronze joints at the four flat sides
		if (absf(p.x) < 7.0 or absf(p.y) < 7.0):
			c = _band(_bronze(u, v, Color(0.35, 0.265, 0.17)), d, 1.5, 17.0, g, 3.0, 0.6)
			if absf(absf(p.x) - 7.0) < 0.8 and absf(p.y) > 30.0 or absf(absf(p.y) - 7.0) < 0.8 and absf(p.x) > 30.0:
				c = OUTLINE
	elif d < 17.8:
		c = OUTLINE
	elif d < 23.0:
		c = _band(_bronze(u, v), d, 17.8, 23.0, g, 1.8, 0.5)
	elif d < 25.0:
		c = Color(0.07, 0.055, 0.04)
	elif on:
		c = _teal_glass(u, v + 20.0, h)
		if d < 26.6:
			c = _over(c, TEAL, 0.95)
		elif d < 34.0:
			c = _over(c, TEAL, 0.12 * (1.0 - (d - 26.6) / 7.4))
	else:
		c = _bronze(u, v, Color(0.31, 0.235, 0.155))
		if d > 30.0 and d < 31.2:
			c = _sh(c, -0.45)
		elif d >= 31.2 and d < 31.9:
			c = _sh(c, 0.15)
	c.a = _alpha(sd)
	return c


func _p_seal(u: float, v: float, w: float, h: float) -> Color:
	return _seal(u, v, w, h, false)


func _p_seal_on(u: float, v: float, w: float, h: float) -> Color:
	return _seal(u, v, w, h, true)


## The page backdrop: near-black bronze-brown, faint mottling and panel seams every 64 units; seamless.
func _back() -> void:
	var n := 128 * D
	var b := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for py in n:
		for px in n:
			var u := (px + 0.5) / D
			var v := (py + 0.5) / D
			var ax := TAU * u / 128.0
			var ay := TAU * v / 128.0
			var m := nm.get_noise_3d(cos(ax) * 9.0, sin(ax) * 9.0 + cos(ay) * 9.0, sin(ay) * 9.0)
			var c := _sh(Color(0.085, 0.072, 0.06), m * 0.1)
			var sx := fposmod(u, 64.0)
			var sy := fposmod(v, 64.0)
			if sx < 0.6 or sy < 0.6:
				c = _sh(c, -0.4)
			elif sx < 1.2 or sy < 1.2:
				c = _sh(c, 0.12)
			b.set_pixel(px, py, c)
	b.save_png(Kit.BACK_PATH)


# ---------------------------------------------------------------- the local looks

## Each kind of world repaints the same pieces (shapes and shading kept): every pixel's brightness is mapped through
## the skin's ramp (glass dark, metal, ceramic light), the amber lines become its edge colour, the teal main-action
## glass is kept. Desert is the plain kit.
const LOOKS := {
	"glass": {"ramp": [[0.0, Color(0.01, 0.016, 0.028)], [0.085, Color(0.045, 0.07, 0.11)], [0.2, Color(0.15, 0.2, 0.27)],
			[0.32, Color(0.3, 0.38, 0.47)], [0.5, Color(0.56, 0.66, 0.76)], [0.78, Color(0.86, 0.93, 0.99)], [1.0, Color(1, 1, 1)]],
		"line": Color(0.6, 0.88, 1.0), "back": Color(0.07, 0.12, 0.19)},
	"iron": {"ramp": [[0.0, Color(0.012, 0.012, 0.014)], [0.085, Color(0.06, 0.062, 0.068)], [0.2, Color(0.15, 0.155, 0.165)],
			[0.32, Color(0.27, 0.28, 0.3)], [0.5, Color(0.43, 0.45, 0.48)], [0.78, Color(0.63, 0.65, 0.68)], [1.0, Color(0.85, 0.86, 0.88)]],
		"line": Color(1.0, 0.47, 0.06), "back": Color(0.075, 0.077, 0.082)},
}


func _ramp(ramp: Array, l: float) -> Color:
	for i in range(1, ramp.size()):
		if l <= float(ramp[i][0]):
			var a: float = ramp[i - 1][0]
			var b: float = ramp[i][0]
			return (ramp[i - 1][1] as Color).lerp(ramp[i][1], (l - a) / maxf(b - a, 0.0001))
	return ramp[ramp.size() - 1][1]


func _remap(c: Color, look: Dictionary) -> Color:
	if c.a <= 0.0:
		return c
	var h := c.h
	if h > 0.38 and h < 0.58 and c.s > 0.3:
		return c # teal: the main action stays teal everywhere
	var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	var o := _ramp(look["ramp"], l)
	# the amber lines and bar fill: warm, saturated and bright
	var warm := 1.0 if (h < 0.16 or h > 0.95) else 0.0
	var w := warm * smoothstep(0.3, 0.55, c.s * c.v)
	if w > 0.0:
		var line: Color = look["line"]
		o = o.lerp(line * clampf(c.v * 1.05, 0.0, 1.2), w)
	o.a = c.a
	return o


func _variant(skin: String) -> void:
	var look: Dictionary = LOOKS[skin]
	var v := img.duplicate() as Image
	var fr: Array = Kit.PIECES["bar_fill"][0] # (the bar fill is a meter, tinted by its user: kept as is)
	var keep := Rect2i(fr[0] * D, fr[1] * D, fr[2] * D, fr[3] * D)
	for y in v.get_height():
		for x in v.get_width():
			if not keep.has_point(Vector2i(x, y)):
				v.set_pixel(x, y, _remap(v.get_pixel(x, y), look))
	v.save_png(Kit.path_for(skin))
	var b := Image.load_from_file(ProjectSettings.globalize_path(Kit.BACK_PATH))
	var bc: Color = look["back"]
	for y in b.get_height():
		for x in b.get_width():
			var c := b.get_pixel(x, y)
			var k := (c.r * 0.3 + c.g * 0.59 + c.b * 0.11) / 0.075
			b.set_pixel(x, y, Color(bc.r * k, bc.g * k, bc.b * k, c.a))
	b.save_png(Kit.path_for(skin, true))
