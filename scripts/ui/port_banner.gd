class_name PortBanner
extends Control
## One of the trade screen's two long cloth banners (the user, 2026-12-23: "The planet name should have banners on
## both sides, one showing the rank ... the other showing the faction", then "The banners need a nice design and
## should extend down from off screen"). Heavy woven cloth hanging from past the top of the screen, its ogee foot and
## tassel at the bottom of this control's rect; the control's width is the cloth's. `side` 0 is what the port wants
## (dark cloth, a small card on it and the pay under it), 1 who holds the planet (their cloth and emblem).
## Drawn as one bent mesh of the baked cloth (tools/bake_banners.gd, assets/ui/banners/): vertical folds shaded in
## the vertex colours, a slow sway from the top and a stronger swing while it unrolls. No shader, no touches of its
## own (mouse_filter IGNORE: the screen's owner handles a tap). Only the pictures in use are loaded (shared by name).

const TEX_W := 160 # the baked cloth, texels (shared with the baker)
const TEX_H := 1120
const TEX_TIP := 1060 # the foot's point, from the top
const TEX_SIDE := 960 # where the sides end and the ogee begins
const TEX_EMB := 770 # the emblem's (or the want card's) middle
const COLS := 8
const ROWS := 28
const FOLDS := 2.5 # folds across the width
const FONT := preload("res://assets/fonts/Rajdhani-Bold.ttf")

var side := 1
var holder := -1 # set_side: 0-3 a faction, 4 the Emperor, -1 nobody
var want := {}
var sated := false
var days := 0
var lit := false
var mult := 2.0
var _k := 1.0 # unroll: 0 up out of sight, 1 hanging
var _swing := 0.0 # extra swing, set by unroll and dying away
var _t := 0.0
var _tex: Texture2D
var _lit_k := 0.0
static var _cache := {} # picture name -> ImageTexture (only what is in use stays referenced)


func _init(s := 1) -> void:
	side = s
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_t = 1.7 if s == 0 else 0.0 # (the two never sway in step)
	if side == 0:
		_tex = _load("want")


func _process(delta: float) -> void:
	_t += delta
	_swing = move_toward(_swing, 0.0, delta * 0.35)
	_lit_k = move_toward(_lit_k, 1.0 if lit and not sated else 0.0, delta * 3.0)
	queue_redraw()


## What the port wants: a Cards.want dictionary ({} for nothing), sated (paid lately: dim, days until it wants
## again), lit (the hand can earn it: it glows), and the pay shown under the card.
func set_want(w: Dictionary, is_sated := false, days_left := 0, is_lit := false, pay := 2.0) -> void:
	want = w
	sated = is_sated
	days = days_left
	lit = is_lit
	mult = pay


## Who holds the planet: 0-3 a faction (GoodsCard.SUITS), 4 the Emperor, -1 nobody.
func set_side(h: int) -> void:
	holder = h
	_tex = _load("faction_%d" % h if h >= 0 and h <= 3 else ("emperor" if h == 4 else "nobody"))


## The entrance: 0 up out of sight, 1 hanging; it swings harder while it comes down.
func unroll(k: float) -> void:
	if k < _k:
		_swing = 1.0
	elif k > _k:
		_swing = maxf(_swing, 1.0 - k * 0.5)
	_k = clampf(k, 0.0, 1.0)


static func _load(name: String) -> Texture2D:
	if _cache.has(name):
		var t = _cache[name].get_ref()
		if t != null:
			return t
	var path := "res://assets/ui/banners/%s.png" % name
	if not ResourceLoader.exists(path):
		return null
	var img: Image = (load(path) as Image).duplicate()
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[name] = weakref(tex)
	return tex


## The cloth's drawn length in this control's units (the foot at the rect's bottom, the top past the screen's top).
func _length() -> float:
	var top := get_global_transform_with_canvas().affine_inverse() * Vector2.ZERO
	return size.y - top.y + 40.0


## The sideways shift at depth y (0 at the top): a pendulum from the top with the lower cloth lagging.
func _sway(y: float, len: float) -> float:
	var u := y / len
	var a := 0.012 * sin(_t * 1.1) + 0.007 * sin(_t * 0.63 + 1.3) # radians, slow
	a += _swing * 0.09 * sin(_t * 3.4)
	var lag := 0.6 * _swing * sin(_t * 3.4 - 1.2) + 0.25 * sin(_t * 0.9 + 0.4) * 0.02
	return a * y + lag * u * u * size.x * 0.15


func _draw() -> void:
	if _tex == null:
		return
	var w := size.x
	var s := w / TEX_W # units a texel
	var full := TEX_H * s
	var len := _length()
	var drop := (1.0 - _k) * (size.y + 60.0) # unrolled: the foot comes down from above
	var foot := size.y - drop # where the texture's bottom edge lands
	var top := foot - full # the texture's top (may be below the screen's top on a short drop: then the cloth runs on)
	var y0 := minf(top, size.y - len)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var dim := 0.55 if (side == 0 and sated) else 1.0
	for r in ROWS + 1:
		# rows: denser toward the foot, where the sway bends most; above the texture's top the cloth repeats its top
		var v := float(r) / ROWS
		v = 1.0 - pow(1.0 - v, 1.6)
		var y := lerpf(y0, foot, v)
		var tv := clampf((y - top) / full, 0.0, 1.0) # (past the picture's top, off screen, its top row stretched)
		var depth := y - y0
		var dx := _sway(depth, foot - y0)
		for c in COLS + 1:
			var u := float(c) / COLS
			# folds: the cloth pulled into a few soft pleats, deeper toward the foot (heavy cloth hangs straighter up top)
			var ph := u * TAU * FOLDS + 0.6
			var fold := sin(ph)
			var x := u * w + fold * w * 0.012 * (0.4 + 0.6 * v)
			var shade := 0.82 + 0.18 * cos(ph - 0.8) # lit from the upper left
			shade *= 1.0 - 0.18 * absf(u - 0.5) * 2.0 * 0.5
			var g := shade * dim
			pts.append(Vector2(x + dx, y))
			uvs.append(Vector2(u, tv))
			cols.append(Color(g, g, g, 1.0))
	var idx := PackedInt32Array()
	for r in ROWS:
		for c in COLS:
			var a := r * (COLS + 1) + c
			var b := a + COLS + 1
			idx.append_array([a, a + 1, b + 1, a, b + 1, b])
	if _lit_k > 0.0:
		_glow(foot, full, w)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols, uvs, PackedInt32Array(),
		PackedFloat32Array(), _tex.get_rid())
	if side == 0:
		_want_card(foot, full, len, dim)


## A soft gold light round the cloth while the hand can earn what it wants.
func _glow(foot: float, full: float, w: float) -> void:
	var a := 0.22 * _lit_k * (0.75 + 0.25 * sin(_t * 3.0))
	for k in 4:
		var g := 3.0 + k * 3.0
		draw_rect(Rect2(-g, foot - full * 0.45 - g, w + g * 2.0, full * 0.45 + g * 2.0 - 20.0), Color(1.0, 0.8, 0.4, a / (k + 1.5)), false, 3.0)


## The want: a small dark card on the plate (a rank with its good's scene, a faction's emblem, a run, a pair, a spice),
## the pay under it, or the days until it wants again.
func _want_card(foot: float, full: float, len: float, dim: float) -> void:
	var s := size.x / TEX_W
	var cy := foot - full + TEX_EMB * s
	var depth := cy - minf(foot - full, size.y - len)
	var c := Vector2(size.x * 0.5 + _sway(depth, foot - minf(foot - full, size.y - len)), cy)
	var ch := TEX_W * 0.36 * 2.5 * s
	var cw := ch * 0.6
	var r := Rect2(c - Vector2(cw, ch) * 0.5 - Vector2(0, ch * 0.08), Vector2(cw, ch))
	var gold := Color(1.0, 0.82, 0.48)
	if sated:
		gold = Color(0.6, 0.56, 0.5)
	var tex := GoodsCard.atlas()
	if want.is_empty():
		return
	if _lit_k > 0.0:
		for k in 3:
			draw_rect(r.grow(2.0 + k * 2.5), Color(1.0, 0.85, 0.45, 0.28 * _lit_k / (k + 1)), false, 2.5)
	draw_rect(r, Color(0.03, 0.03, 0.06, 0.95 * dim + 0.05), true)
	draw_rect(r.grow(-1.5), gold * Color(1, 1, 1, 0.9), false, 1.6)
	var inner := r.grow(-4.0)
	var tint := Color(1, 1, 1, 0.5) if sated else Color.WHITE
	var fs := int(ch * 0.3)
	match String(want.get("kind", "")):
		"rank":
			var rank := int(want.get("rank", 0))
			var gname := String(GoodsCard.RANK_GOODS.get(rank, ""))
			var slot := GoodsCard.SCENES.find(gname)
			if tex != null and slot >= 0:
				var sr := GoodsCard.scene_rect(slot)
				var sh := inner.size.x * sr.size.y / sr.size.x
				draw_texture_rect_region(tex, Rect2(inner.position + Vector2(0, inner.size.y - sh), Vector2(inner.size.x, sh)), sr, tint * Color(1, 1, 1, 0.85))
			var t: String = Cards.RANKS[rank - 2] if rank >= 2 else ""
			draw_string(FONT, inner.position + Vector2(1, fs * 0.92), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, gold)
		"suit":
			if tex != null:
				var e := inner.size.x * 0.95
				draw_texture_rect_region(tex, Rect2(inner.get_center() - Vector2(e, e) * 0.5, Vector2(e, e)), GoodsCard.emblem_rect(int(want.suit)), tint)
		"runs":
			for k in 3:
				var bh := inner.size.y * (0.3 + 0.18 * k)
				draw_rect(Rect2(inner.position + Vector2(inner.size.x * (0.08 + k * 0.31), inner.size.y * 0.85 - bh), Vector2(inner.size.x * 0.22, bh)), gold)
		"sets":
			for k in 2:
				var o := Vector2(-inner.size.x * 0.14 + k * inner.size.x * 0.28, -inner.size.y * 0.06 + k * inner.size.y * 0.12)
				var rr := Rect2(inner.get_center() + o - Vector2(inner.size.x * 0.28, inner.size.y * 0.3), Vector2(inner.size.x * 0.56, inner.size.y * 0.6))
				draw_rect(rr, Color(0.03, 0.03, 0.07), true)
				draw_rect(rr, gold, false, 1.4)
		"faces":
			if tex != null:
				var e := Vector2(inner.size.x, inner.size.x * 56.0 / 80.0)
				draw_texture_rect_region(tex, Rect2(inner.get_center() - e * 0.5, e), GoodsCard.crown_rect(2), gold)
	# under the card: the pay, or the days until it wants again
	var t2 := ("x%s" % (str(int(mult)) if is_equal_approx(mult, roundf(mult)) else "%.1f" % mult)) if not sated else "%dd" % days
	var fs2 := int(size.x * 0.3)
	var tw := FONT.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
	var at := Vector2(c.x - tw * 0.5, r.end.y + fs2 * 1.0)
	draw_string(FONT, at + Vector2(1.5, 1.5), t2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(0, 0, 0, 0.6))
	draw_string(FONT, at, t2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, gold)
