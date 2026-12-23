class_name Icon
extends Control
## Symbols drawn in code, so buttons need no words. Placeholder art; replaced when the UI is designed.

const AMBER := Color(1.0, 0.82, 0.55)
const GOLD := Color(1.0, 0.8, 0.25)
const DARK := Color(0.12, 0.08, 0.06)

var kind := ""
var tint := AMBER
var _s := 1.0
var _o := Vector2.ZERO


static func make(k: String, sz: float, c: Color = AMBER) -> Icon:
	var i := Icon.new()
	i.kind = k
	i.tint = c
	i.custom_minimum_size = Vector2(sz, sz)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


## A button with only a symbol on it.
static func button(k: String, sz := Vector2(96, 96), c: Color = AMBER) -> Button:
	var b := Button.new()
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE
	var i := Icon.make(k, 8.0, c)
	b.add_child(i)
	i.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := minf(sz.x, sz.y) * 0.16
	i.offset_left = m
	i.offset_top = m
	i.offset_right = -m
	i.offset_bottom = -m
	b.set_meta("icon", i)
	return b


## A button with a symbol and a short number or name.
static func button_text(k: String, text: String, sz := Vector2(200, 96), c: Color = AMBER) -> Button:
	var b := Button.new()
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(row)
	var i := Icon.make(k, sz.y * 0.6, c)
	row.add_child(i)
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	b.set_meta("icon", i)
	b.set_meta("label", l)
	return b


## The money icon (the user, 2026-12-23: "The gold icon should have the sirocco logo on the coin"): the coin model
## (tools/build_coin.py, assets/models/coin/coin.glb) rendered from the front. Under COIN_SMALL_PX on screen it is the
## render of the same coin with the mark struck bolder, so the swirl still reads at 10-16 px. Each size is filtered
## down once from the render and kept, so it is sharp whatever the item's texture filter.
const COIN_TEX := "res://assets/ui/coin/coin.png"
const COIN_TEX_SMALL := "res://assets/ui/coin/coin_small.png"
const COIN_SMALL_PX := 40
static var _coins := {}


static func coin_tex(px: float) -> Texture2D:
	var n := clampi(roundi(px), 6, 256)
	if not _coins.has(n):
		var img := (load(COIN_TEX if n >= COIN_SMALL_PX else COIN_TEX_SMALL) as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		img.resize(n, n, Image.INTERPOLATE_LANCZOS)
		_coins[n] = ImageTexture.create_from_image(img)
	return _coins[n]


## Draws the coin on any canvas item, `r` its radius in that item's units (the old drawn coins' circle).
static func draw_coin(ci: CanvasItem, at: Vector2, r: float, mod := Color.WHITE) -> void:
	# (true pixels: the canvas transform and the window's stretch, which get_screen_transform leaves out)
	var px := r * 2.0 * ci.get_global_transform_with_canvas().get_scale().x * ci.get_viewport().get_final_transform().get_scale().x
	ci.draw_texture_rect(coin_tex(px), Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, mod)


## What a caller's coin colour does to the coin: gold (or the default amber) leaves it as rendered; any other colour
## (a red "can't afford") stains it.
static func coin_mod(c: Color) -> Color:
	if c.is_equal_approx(GOLD) or c.is_equal_approx(AMBER):
		return Color.WHITE
	return Color(c.lightened(0.35), c.a)


func set_kind(k: String, c: Color) -> void:
	kind = k
	tint = c
	queue_redraw()


func p(x: float, y: float) -> Vector2:
	return _o + Vector2(x, y) * _s


func _poly(pts: Array, c: Color) -> void:
	var a := PackedVector2Array()
	for q in pts:
		a.append(p(q[0], q[1]))
	draw_colored_polygon(a, c)


func _line(x0: float, y0: float, x1: float, y1: float, c: Color, w := 0.09) -> void:
	draw_line(p(x0, y0), p(x1, y1), c, maxf(2.0, w * _s), true)


func _circle(x: float, y: float, r: float, c: Color) -> void:
	draw_circle(p(x, y), r * _s, c, true, -1.0, true)


func _ring(x: float, y: float, r: float, c: Color, w := 0.08) -> void:
	draw_arc(p(x, y), r * _s, 0.0, TAU, 40, c, maxf(2.0, w * _s), true)


func _draw() -> void:
	_s = minf(size.x, size.y)
	_o = (size - Vector2(_s, _s)) * 0.5
	var c := tint
	if kind.begins_with("desk_"): # the trade desk's inlay symbols (DeskGlyphs)
		DeskGlyphs.draw(self, kind.substr(5), Rect2(_o, Vector2(_s, _s)), c)
		return
	match kind:
		"fuel": # spice as fuel: a glowing vial of grains (the tank, the tow card, the tank upgrade)
			var sp := Data.good_color(Data.SPICE)
			_circle(0.5, 0.56, 0.42, Color(sp, 0.18))
			_poly([[0.4, 0.12], [0.6, 0.12], [0.6, 0.34], [0.76, 0.56], [0.76, 0.86], [0.24, 0.86], [0.24, 0.56], [0.4, 0.34]], DARK.lerp(sp, 0.35))
			_poly([[0.28, 0.58], [0.72, 0.58], [0.72, 0.82], [0.28, 0.82]], sp)
			for g in [[0.36, 0.52], [0.5, 0.48], [0.62, 0.53], [0.44, 0.42], [0.56, 0.4]]:
				_circle(g[0], g[1], 0.03, sp.lightened(0.4))
			_line(0.36, 0.12, 0.64, 0.12, sp.lightened(0.2), 0.06)
		"coin": # the coin model seen from the front (draw_coin), where the old drawn coin was
			draw_coin(self, p(0.5, 0.5), 0.38 * _s, coin_mod(c))
		"coin_v1": # retired 2026-12-23 for the coin model; unused
			_circle(0.5, 0.5, 0.38, GOLD)
			_ring(0.5, 0.5, 0.25, DARK.lerp(GOLD, 0.4), 0.06)
		"crate":
			_poly([[0.14, 0.26], [0.86, 0.26], [0.86, 0.84], [0.14, 0.84]], Color(0.72, 0.5, 0.28))
			_line(0.14, 0.26, 0.86, 0.84, DARK, 0.06)
			_line(0.86, 0.26, 0.14, 0.84, DARK, 0.06)
			_line(0.1, 0.26, 0.9, 0.26, DARK, 0.08)
		"hull":
			_poly([[0.5, 0.08], [0.86, 0.22], [0.8, 0.6], [0.5, 0.92], [0.2, 0.6], [0.14, 0.22]], c)
			_poly([[0.5, 0.2], [0.74, 0.3], [0.7, 0.56], [0.5, 0.78]], DARK.lerp(c, 0.5))
		"day":
			_circle(0.5, 0.5, 0.2, GOLD)
			for k in 8:
				var a := TAU * k / 8.0
				var d := Vector2(cos(a), sin(a))
				_line(0.5 + d.x * 0.29, 0.5 + d.y * 0.29, 0.5 + d.x * 0.42, 0.5 + d.y * 0.42, GOLD, 0.07)
		"map":
			_ring(0.5, 0.5, 0.4, c, 0.05)
			_ring(0.5, 0.5, 0.22, c, 0.05)
			_circle(0.5, 0.5, 0.08, GOLD)
			_circle(0.5 + 0.4 * 0.71, 0.5 - 0.4 * 0.71, 0.08, c)
			_circle(0.28, 0.5, 0.07, c)
		"fire":
			_ring(0.5, 0.5, 0.3, c, 0.08)
			_line(0.5, 0.04, 0.5, 0.3, c)
			_line(0.5, 0.7, 0.5, 0.96, c)
			_line(0.04, 0.5, 0.3, 0.5, c)
			_line(0.7, 0.5, 0.96, 0.5, c)
			_circle(0.5, 0.5, 0.07, c)
		"dock":
			draw_arc(p(0.5, 0.58), 0.34 * _s, -0.9, PI + 0.9, 32, c, maxf(2.0, 0.09 * _s), true)
			_line(0.5, 0.06, 0.5, 0.5, c)
			_poly([[0.34, 0.38], [0.66, 0.38], [0.5, 0.6]], c)
		"leave": # leaving: the flight's leave-orbit pop-up symbol (FlightGlyphs), for the port's launch key
			FlightGlyphs.draw(self, FlightGlyphs.LEAVE, Rect2(Vector2.ZERO, size), c)
		"launch":
			_poly([[0.5, 0.06], [0.7, 0.6], [0.5, 0.5], [0.3, 0.6]], c)
			_poly([[0.4, 0.62], [0.6, 0.62], [0.5, 0.94]], Color(1.0, 0.55, 0.2))
		"plus":
			_line(0.2, 0.5, 0.8, 0.5, c, 0.13)
			_line(0.5, 0.2, 0.5, 0.8, c, 0.13)
		"minus":
			_line(0.2, 0.5, 0.8, 0.5, c, 0.13)
		"up":
			_poly([[0.5, 0.2], [0.86, 0.62], [0.68, 0.62], [0.5, 0.42], [0.32, 0.62], [0.14, 0.62]], c)
		"tri_up":
			_poly([[0.5, 0.16], [0.9, 0.8], [0.1, 0.8]], c)
		"tri_down":
			_poly([[0.1, 0.2], [0.9, 0.2], [0.5, 0.84]], c)
		"left":
			_poly([[0.22, 0.5], [0.72, 0.12], [0.72, 0.88]], c)
		"right":
			_poly([[0.78, 0.5], [0.28, 0.12], [0.28, 0.88]], c)
		"all_in":
			_poly([[0.5, 0.08], [0.84, 0.46], [0.66, 0.46], [0.5, 0.28], [0.34, 0.46], [0.16, 0.46]], c)
			_poly([[0.5, 0.48], [0.84, 0.86], [0.66, 0.86], [0.5, 0.68], [0.34, 0.86], [0.16, 0.86]], c)
		"all_out":
			_poly([[0.5, 0.92], [0.84, 0.54], [0.66, 0.54], [0.5, 0.72], [0.34, 0.54], [0.16, 0.54]], c)
			_poly([[0.5, 0.52], [0.84, 0.14], [0.66, 0.14], [0.5, 0.32], [0.34, 0.14], [0.16, 0.14]], c)
		"wrench":
			_line(0.22, 0.8, 0.6, 0.42, c, 0.14)
			_circle(0.66, 0.34, 0.2, c)
			_circle(0.76, 0.24, 0.1, DARK)
		"engine":
			_poly([[0.5, 0.08], [0.78, 0.55], [0.62, 0.92], [0.38, 0.92], [0.22, 0.55]], Color(1.0, 0.55, 0.2))
			_poly([[0.5, 0.4], [0.62, 0.68], [0.5, 0.88], [0.38, 0.68]], GOLD)
		"pirate":
			_circle(0.5, 0.42, 0.32, c)
			_poly([[0.32, 0.6], [0.68, 0.6], [0.64, 0.86], [0.36, 0.86]], c)
			_circle(0.38, 0.42, 0.09, DARK)
			_circle(0.62, 0.42, 0.09, DARK)
			_line(0.45, 0.72, 0.45, 0.86, DARK, 0.05)
			_line(0.55, 0.72, 0.55, 0.86, DARK, 0.05)
		"check":
			_line(0.16, 0.52, 0.4, 0.76, c, 0.13)
			_line(0.4, 0.76, 0.86, 0.24, c, 0.13)
		"cross":
			_line(0.2, 0.2, 0.8, 0.8, c, 0.13)
			_line(0.8, 0.2, 0.2, 0.8, c, 0.13)
		"play":
			_poly([[0.26, 0.14], [0.86, 0.5], [0.26, 0.86]], c)
		"restart":
			draw_arc(p(0.5, 0.52), 0.32 * _s, -PI * 0.35, PI * 1.45, 32, c, maxf(2.0, 0.1 * _s), true)
			_poly([[0.66, 0.06], [0.86, 0.3], [0.58, 0.34]], c)
		"star":
			var pts: Array = []
			for k in 10:
				var a := -PI / 2.0 + TAU * k / 10.0
				var r := 0.44 if k % 2 == 0 else 0.19
				pts.append([0.5 + cos(a) * r, 0.53 + sin(a) * r])
			_poly(pts, GOLD)
		"derelict":
			_poly([[0.12, 0.4], [0.62, 0.3], [0.58, 0.62], [0.16, 0.7]], c)
			_poly([[0.68, 0.36], [0.9, 0.46], [0.84, 0.66], [0.64, 0.6]], c)
		"trader":
			_poly([[0.5, 0.1], [0.8, 0.8], [0.5, 0.64], [0.2, 0.8]], c)
			draw_coin(self, p(0.78, 0.26), 0.14 * _s)
		"good":
			_poly([[0.5, 0.1], [0.88, 0.5], [0.5, 0.9], [0.12, 0.5]], c)
			_poly([[0.5, 0.24], [0.68, 0.5], [0.5, 0.5], [0.32, 0.5]], c.lightened(0.35))
		"market":
			_line(0.5, 0.12, 0.5, 0.86, c, 0.08)
			_line(0.16, 0.26, 0.84, 0.26, c, 0.08)
			draw_arc(p(0.22, 0.5), 0.14 * _s, 0.0, PI, 12, c, maxf(2.0, 0.07 * _s), true)
			draw_arc(p(0.78, 0.5), 0.14 * _s, 0.0, PI, 12, c, maxf(2.0, 0.07 * _s), true)
			_line(0.3, 0.86, 0.7, 0.86, c, 0.1)
		"ship":
			# seen from above: a long hull between two engine pods
			_poly([[0.5, 0.06], [0.64, 0.4], [0.6, 0.9], [0.4, 0.9], [0.36, 0.4]], c)
			_poly([[0.16, 0.46], [0.3, 0.46], [0.3, 0.86], [0.16, 0.86]], c)
			_poly([[0.7, 0.46], [0.84, 0.46], [0.84, 0.86], [0.7, 0.86]], c)
			_line(0.3, 0.6, 0.38, 0.6, c, 0.07)
			_line(0.62, 0.6, 0.7, 0.6, c, 0.07)
		"fold":
			# the fold drive: a spiral drawn into a point
			var pts := PackedVector2Array()
			for k in 48:
				var t := k / 47.0
				var a := t * TAU * 1.75 + 0.6
				var r := 0.04 + 0.4 * t
				pts.append(p(0.5 + cos(a) * r, 0.5 + sin(a) * r))
			draw_polyline(pts, c, maxf(2.0, 0.085 * _s), true)
			_circle(0.5, 0.5, 0.08, c.lightened(0.4))
		"back":
			_poly([[0.12, 0.5], [0.5, 0.16], [0.5, 0.38], [0.88, 0.38], [0.88, 0.62], [0.5, 0.62], [0.5, 0.84]], c)
		"course": # set course: a dotted way to a target
			for q in [[0.16, 0.84], [0.28, 0.7], [0.4, 0.62], [0.52, 0.52]]:
				_circle(q[0], q[1], 0.05, c)
			_ring(0.7, 0.32, 0.2, c, 0.08)
			_circle(0.7, 0.32, 0.07, c)
		"warn": # can't make it
			_poly([[0.5, 0.1], [0.92, 0.86], [0.08, 0.86]], Color(1.0, 0.35, 0.25))
			_line(0.5, 0.36, 0.5, 0.6, DARK, 0.1)
			_circle(0.5, 0.73, 0.055, DARK)
		"locate": # find your ship: a crosshair round an arrowhead
			_ring(0.5, 0.5, 0.34, c, 0.07)
			for d in [[0.5, 0.04, 0.5, 0.2], [0.5, 0.8, 0.5, 0.96], [0.04, 0.5, 0.2, 0.5], [0.8, 0.5, 0.96, 0.5]]:
				_line(d[0], d[1], d[2], d[3], c, 0.07)
			_poly([[0.5, 0.34], [0.62, 0.64], [0.5, 0.58], [0.38, 0.64]], c)
		"graph": # the galactic market: a price line rising over an axis
			_line(0.14, 0.12, 0.14, 0.86, c, 0.07)
			_line(0.14, 0.86, 0.9, 0.86, c, 0.07)
			var pts := [[0.24, 0.7], [0.42, 0.5], [0.56, 0.6], [0.84, 0.24]]
			for k in pts.size() - 1:
				_line(pts[k][0], pts[k][1], pts[k + 1][0], pts[k + 1][1], c, 0.09)
			_circle(0.84, 0.24, 0.07, c)
		_:
			_ring(0.5, 0.5, 0.35, c)
