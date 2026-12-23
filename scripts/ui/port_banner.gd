class_name PortBanner
extends Control
## One of the trade screen's two long cloth banners (the user, 2026-12-23: "The planet name should have banners on
## both sides, one showing the rank ... the other showing the faction", then "The banners need a nice design and
## should extend down from off screen"). Heavy woven cloth hanging from past the top of the screen, its ogee foot and
## tassel at the bottom of this control's rect; the control's width is the cloth's. `side` 0 is what the port wants
## (dark cloth, a small card on it and the pay under it), 1 who holds the planet (their cloth and emblem).
## Drawn as one bent mesh of the baked cloth (tools/bake_banners.gd, assets/ui/banners/): vertical folds shaded in
## the vertex colours, a slow sway from the top and a stronger swing while it unrolls. No shader. The want banner
## takes a tap over its rect (`tapped`); the faction banner none. Only the pictures in use are loaded (shared by name).

const TEX_W := 160 # the baked cloth, texels (shared with the baker)
const TEX_H := 1120
const TEX_TIP := 1060 # the foot's point, from the top
const TEX_SIDE := 960 # where the sides end and the ogee begins
const TEX_EMB := 770 # the emblem's (or the want card's) middle
const COLS := 8
const ROWS := 28
const FOLDS := 2.5 # folds across the width
const SWAY_ROOM := 0.08 # of the rect's width each side: the cloth is that much narrower, and sways only that far,
		# so it never leaves its rect (the cards beside it are never covered, even as it swings in)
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


signal tapped ## the want banner was tapped (side 0 only; the faction banner takes no touches)


func _init(s := 1) -> void:
	side = s
	mouse_filter = Control.MOUSE_FILTER_STOP if s == 0 else Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_t = 1.7 if s == 0 else 0.0 # (the two never sway in step)
	if side == 0:
		_tex = _load("want")


func _process(delta: float) -> void:
	_t += delta
	_swing = move_toward(_swing, 0.0, delta * 0.35)
	_lit_k = move_toward(_lit_k, 1.0 if lit and not sated else 0.0, delta * 3.0)
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	# touches only: the project makes touches from the mouse (and mice from touches), so this fires once a tap
	if side == 0 and e is InputEventScreenTouch and not e.pressed:
		tapped.emit()
		accept_event()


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
	var d := a * y + lag * u * u * size.x * 0.15
	# kept inside the rect (the cloth is SWAY_ROOM narrower each side), eased toward the limit, never cut
	var room := size.x * SWAY_ROOM
	return d / sqrt(1.0 + d * d / (room * room))


func _draw() -> void:
	if _tex == null:
		return
	draw_set_transform(Vector2(size.x * SWAY_ROOM, 0.0))
	var w := size.x * (1.0 - SWAY_ROOM * 2.0)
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
		_glow(pts, foot - full + TEX_SIDE * s, w)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols, uvs, PackedInt32Array(),
		PackedFloat32Array(), _tex.get_rid())
	if side == 0:
		_want_card(foot, full, len, dim)


## A gold light running down both edges of the cloth (following its sway) while the hand can earn what it wants,
## strongest low down by the card, fading out where the foot's ogee begins (side_y).
func _glow(pts: PackedVector2Array, side_y: float, w: float) -> void:
	var a := _lit_k * (0.75 + 0.25 * sin(_t * 4.0))
	var g := w * 0.26
	var gp := PackedVector2Array()
	var gc := PackedColorArray()
	var y_top := pts[0].y
	for r in ROWS + 1:
		var y := pts[r * (COLS + 1)].y
		var f := clampf((y - y_top) / maxf(side_y - y_top, 1.0), 0.0, 1.0)
		var k := a * smoothstep(0.1, 0.7, f) * (1.0 - smoothstep(0.97, 1.03, f))
		for e in 2:
			var p := pts[r * (COLS + 1) + (0 if e == 0 else COLS)]
			var out := -1.0 if e == 0 else 1.0
			gp.append(p + Vector2(out * g, 0)) # outer, clear
			gp.append(p + Vector2(-out * 2.0, 0)) # on the edge, lit
			gc.append(Color(1.0, 0.75, 0.3, 0.0))
			gc.append(Color(1.0, 0.82, 0.4, k))
	var idx := PackedInt32Array()
	for r in ROWS:
		for e in 2:
			var a0 := r * 4 + e * 2
			var b0 := a0 + 4
			idx.append_array([a0, a0 + 1, b0 + 1, a0, b0 + 1, b0])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, gp, gc)


## The want: a card of the deck in neutral gold on the plate (any house counts), the pay under it, or the days until
## it wants again. A rank: that card, its good's scene, a large numeral on the plate. A faction: a card with its
## emblem large. Runs: three small cards stepping up. Pairs: two alike. Spices: a court card, its crown, a spice's glow.
func _want_card(foot: float, full: float, len: float, dim: float) -> void:
	if want.is_empty() or GoodsCard.atlas() == null:
		return
	var cw := size.x * (1.0 - SWAY_ROOM * 2.0) # the cloth's width (drawn shifted by SWAY_ROOM)
	var s := cw / TEX_W
	var cy := foot - full + TEX_EMB * s
	var y0 := minf(foot - full, size.y - len)
	var c := Vector2(cw * 0.5 + _sway(cy - y0, foot - y0), cy)
	var cs := Vector2(0.66, 1.1) * TEX_W * s
	var r := Rect2(c - cs * 0.5, cs)
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	var gold := Color(1.0, 0.8, 0.5).lerp(Color(1.0, 0.9, 0.55), _lit_k * pulse)
	var m := Color(1, 1, 1) # the card's light: greyed when sated
	if sated:
		gold = Color(0.55, 0.52, 0.48)
		m = Color(0.42, 0.42, 0.45)
	if _lit_k > 0.0: # lit: the deck's own glow round the card, pulsing
		var gk := GoodsCard.GLOW_K * 1.12
		var gr := Rect2(r.get_center() - r.size * gk * 0.5, r.size * gk)
		draw_texture_rect_region(GoodsCard.atlas(), gr, GoodsCard.GLOW, Color(1.0, 0.82, 0.4, _lit_k * (0.75 + 0.25 * pulse)))
		draw_texture_rect_region(GoodsCard.atlas(), gr.grow(r.size.x * 0.12), GoodsCard.GLOW, Color(1.0, 0.7, 0.3, _lit_k * 0.8))
		draw_texture_rect_region(GoodsCard.atlas(), gr.grow(r.size.x * 0.3), GoodsCard.GLOW, Color(1.0, 0.65, 0.25, _lit_k * 0.5 * pulse))
	var lc := gold * m * (1.0 + 0.15 * _lit_k)
	lc.a = 1.0
	if _lit_k > 0.0: # lit: the card stands a little forward
		var g := 1.0 + 0.07 * _lit_k
		r = Rect2(r.get_center() - r.size * g * 0.5, r.size * g)
	match String(want.get("kind", "")):
		"rank":
			var rank := int(want.get("rank", 0))
			_card(r, rank, String(GoodsCard.RANK_GOODS.get(rank, "")), -1, lc, m, true)
		"suit":
			_card(r, 0, "", int(want.get("suit", 0)), lc, m, false)
		"runs":
			var ms := r.size * 0.62
			for j in 3: # stepping up to the right; the lower cards in front, so each corner shows
				var k := 2 - j
				var at := r.position + Vector2(r.size.x * 0.19 * k, r.size.y * 0.19 * (2 - k))
				_card(Rect2(at, ms), 5 + k, "", -1, lc, m, true, true)
		"sets":
			var ms := r.size * 0.74
			for k in 2:
				var at := r.position + Vector2(r.size.x * 0.26 * k, r.size.y * 0.26 * k)
				_card(Rect2(at, ms), 7, "", -1, lc, m, true, true)
		"faces":
			# the spice's glow behind the window, then a court card with its crown and the first spice's scene
			var w := Rect2(r.position + r.size * GoodsCard.WIN.position, r.size * GoodsCard.WIN.size)
			_card(r, 12, String(GoodsCard.RANK_GOODS[11]), -1, lc, m, false)
			var gl := Color(1.0, 0.55, 0.15, (0.35 + 0.2 * sin(_t * 2.2)) * (0.4 if sated else 1.0))
			for k in 3:
				draw_texture_rect_region(GoodsCard.atlas(), w.grow(-w.size.x * (0.05 + 0.12 * k)), GoodsCard.GLOW, gl)
	# under the card: the pay, or the days until it wants again
	var t2 := ("x%s" % (str(int(mult)) if is_equal_approx(mult, roundf(mult)) else "%.1f" % mult)) if not sated else "%dd" % days
	var fs2 := int(size.x * 0.42)
	var tw := FONT.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
	var at2 := Vector2(c.x - tw * 0.5, r.end.y + fs2 * 0.92)
	if _lit_k > 0.0: # lit: the pay glows too
		draw_string_outline(FONT, at2, t2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, maxi(8, fs2 / 3), Color(1.0, 0.7, 0.25, 0.35 * _lit_k))
	draw_string_outline(FONT, at2, t2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, maxi(3, fs2 / 7), Color(0.02, 0.015, 0.03, 0.9))
	draw_string(FONT, at2, t2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, gold)


## One card of the deck in rect r, drawn from the cards atlas like GoodsCard: the dark ground, the good's scene in the
## window, the niches, the frame in gold (lc), a crown on courts, the numeral in the left niche (and large on the plate
## if `big`), the house's emblem in the window for a faction want (emblem >= 0). `mini`: a small card in a group (its
## numeral large in the middle, no scene).
func _card(r: Rect2, rank: int, scene: String, emblem: int, lc: Color, m: Color, big: bool, mini := false) -> void:
	var tex := GoodsCard.atlas()
	var k := r.size / Vector2(GoodsCard.CARD)
	var ground := Color(1.0, 0.96, 0.9) * m
	ground.a = 1.0
	draw_texture_rect_region(tex, r, GoodsCard.GROUND, ground)
	var win := Rect2(r.position + r.size * GoodsCard.WIN.position, r.size * GoodsCard.WIN.size)
	var slot := GoodsCard.SCENES.find(scene)
	if slot >= 0:
		var sc := Color.WHITE.lerp(Color(1.0, 0.8, 0.5), 0.35) * m * 1.15
		sc.a = 1.0
		draw_texture_rect_region(tex, win, GoodsCard.scene_rect(slot), sc)
		for n: Rect2 in [GoodsCard.NICHE_L, GoodsCard.NICHE_R]:
			draw_texture_rect_region(tex, Rect2(r.position + n.position * k, n.size * k), Rect2(Vector2(GoodsCard.GROUND.position) + n.position, n.size), ground)
	var frame := GoodsCard.LINES
	if rank == 14:
		frame = GoodsCard.FRAME_ACE
	elif rank >= 11:
		frame = GoodsCard.FRAME_COURT
	elif rank == 10 or emblem >= 0:
		frame = GoodsCard.FRAME_TEN
	draw_texture_rect_region(tex, r, frame, lc)
	if rank >= 11:
		var cr := GoodsCard.CROWN_ON
		draw_texture_rect_region(tex, Rect2(r.position + r.size * cr.position, r.size * cr.size), GoodsCard.crown_rect(rank - 11), lc)
	if emblem >= 0: # the house large in the window, in its colours
		var e := win.size.x * 1.02
		var em := Color.WHITE * m
		em.a = 1.0
		draw_texture_rect_region(tex, Rect2(win.get_center() - Vector2(e, e) * 0.5 + Vector2(0, win.size.y * 0.06), Vector2(e, e)), GoodsCard.emblem_rect(emblem), em)
	if rank >= 2 and rank <= 14:
		var nr := GoodsCard.numeral_rect(rank - 2)
		if mini: # a small card in a group: the numeral large in its top left corner (what the group leaves in view)
			var e := r.size.x * 0.42
			var bed := Rect2(r.position + r.size.x * Vector2(0.04, 0.04), Vector2(e, e) * 1.08)
			var gk := Vector2(GoodsCard.CARD) / r.size
			draw_texture_rect_region(tex, bed, Rect2(Vector2(GoodsCard.GROUND.position) + (bed.position - r.position) * gk, bed.size * gk), ground)
			draw_texture_rect_region(tex, Rect2(bed.position + Vector2(e, e) * 0.04, Vector2(e, e)), nr, lc)
			return
		var on := GoodsCard.NUM_ON
		draw_texture_rect_region(tex, Rect2(r.position + on.position * k, on.size * k), nr, lc)
		if big: # large on the plate below the window
			var e := r.size.y * 0.27
			var py := r.position.y + r.size.y * 0.845
			draw_texture_rect_region(tex, Rect2(Vector2(r.get_center().x - e * 0.5, py - e * 0.5), Vector2(e, e)), nr, lc)
