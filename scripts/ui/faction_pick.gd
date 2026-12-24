class_name FactionPick
extends Control
## Choosing a side before a run (the user, 2026-12-23: "I think you should just pick a faction at the beginning"):
## the four faction arcana, one large at a time with its neighbours peeking in, swiped or stepped through; behind the
## card the faction's home world with one of its ships drifting past (the title's camera, moved to that world:
## TitleView.home); one line saying what the side is good at; a seal to swear to it. Opens on last run's side.
## The card art is one picture (ARCANA_PATH, tools/bake_cards.gd --arcana), loaded when this opens and freed when
## it closes. Built by TitleView. Look, layout and numbers are Claude's picks.

signal sworn(f: int)
signal back

const ARCANA_PATH := "res://assets/ui/cards/arcana.png"
const CARD := Vector2i(288, 480) # one arcana, texels; the picture is two across, two down
const SIDE_CFG := "user://side.cfg" # last run's side
## What each side is good at, in a line (afd3's draft traits, 2026-12-23; the rules are RunState's).
const SAY := ["Cards carried far sell for more", "Fuel costs 15% less", "Cheaper ships and parts, a tougher hull",
	"Planets' wants pay far more"]
var FONT: Font = Fonts.text()
const LOGO_PATH := "res://assets/ui/title/mark.png" # the game's mark (Gust), small at the top (tools/bake_title.gd); loaded when drawn, not held by the script (retired screen)
const SETTLE := 9.0 # how fast the row eases onto a card (per second)
const FADE := 0.22 # s, the backdrop dimming out and in while it moves to another world

var title: TitleView
var pos := 0.0 # the card shown, as a float while moving
var target := 0
var _tex: Texture2D
var _drag := false
var _drag_from := 0.0
var _drag_x := 0.0
var _moved := 0.0
var _vel := 0.0
var _home_f := -1 # the side whose world is behind
var _fade := 0.0 # 0 clear .. 1 dark
var _fading_to := -1
var _ship: Node3D
var _ship_f := -1
var _t := 0.0
var _swear: Button
var _left: Button
var _right: Button
var _back: Button
var _swear_mark: Control


static func card_rect(f: int) -> Rect2i:
	return Rect2i(Vector2i((f % 2) * CARD.x, (f / 2) * CARD.y), CARD)


## The capital world of faction f's seat (the first of its systems).
static func home_world(f: int) -> int:
	return RunState.home_port(f) # (where the run starts docked: the screen stands over it, the glide lands there)


static func last_side() -> int:
	var cf := ConfigFile.new()
	if cf.load(SIDE_CFG) == OK:
		return clampi(int(cf.get_value("run", "side", 0)), 0, 3)
	return 0


static func save_side(f: int) -> void:
	var cf := ConfigFile.new()
	cf.set_value("run", "side", f)
	cf.save(SIDE_CFG)


func setup(tv: TitleView) -> void:
	title = tv
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_swear = Button.new()
	_swear.name = "Swear"
	_swear.theme = Skins.theme("desert")
	_swear.theme_type_variation = "BuyButton" # (the kit's main teal action, wider than the arrows)
	_swear.pressed.connect(func() -> void: sworn.emit(side()))
	add_child(_swear)
	_swear_mark = Control.new()
	_swear_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_swear_mark.draw.connect(_draw_seal)
	_swear.add_child(_swear_mark)
	_left = Icon.button("left", Vector2(110, 110))
	_left.pressed.connect(func() -> void: step(-1))
	add_child(_left)
	_right = Icon.button("right", Vector2(110, 110))
	_right.pressed.connect(func() -> void: step(1))
	add_child(_right)
	_back = Icon.button("back", Vector2(96, 96))
	_back.pressed.connect(func() -> void: back.emit())
	add_child(_back)
	for b in [_left, _right, _back]:
		TitleView.style_button(b)
	resized.connect(_layout)
	hide()


func open() -> void:
	if _tex == null and ResourceLoader.exists(ARCANA_PATH):
		var img: Image = (load(ARCANA_PATH) as Image).duplicate()
		img.generate_mipmaps()
		_tex = ImageTexture.create_from_image(img)
	target = last_side()
	pos = target
	_home_f = -1
	_fade = 0.0
	_fading_to = -1
	_show_world(target)
	show()
	_layout()


## Frees what only this screen uses: the card picture and the drifting ship.
func close() -> void:
	hide()
	_tex = null
	if _ship != null:
		_ship.queue_free()
		_ship = null
		_ship_f = -1


## The side shown (the row goes round: target and pos run on past 3 and below 0).
func side() -> int:
	return posmod(target, 4)


func step(dir: int) -> void:
	target += dir


func _layout() -> void:
	var vp := size
	if vp.x <= 0.0:
		return
	var s := clampf(minf(vp.x, vp.y) / 720.0, 0.55, 1.2)
	var b := 130.0 * s
	var y := vp.y * 0.89
	_swear.size = Vector2(b * 2.1, b)
	_swear.position = Vector2(vp.x * 0.5 - b * 1.05, y - b * 0.5)
	_swear_mark.size = _swear.size
	for k in 2:
		var a := [_left, _right][k] as Button
		var w := 104.0 * s
		a.size = Vector2(w, w)
		a.position = Vector2(vp.x * 0.5 + (k * 2 - 1) * (b * 1.05 + 30.0 * s + w * 0.5) - w * 0.5, y - w * 0.5)
	var bw := 88.0 * s
	_back.size = Vector2(bw, bw)
	_back.position = Vector2(24.0 * s, 24.0 * s)


## The card's size and middle on screen.
func _card_box() -> Rect2:
	var vp := size
	var w := minf(vp.x * 0.75, vp.y * 0.6 * float(CARD.x) / CARD.y)
	var h := w * CARD.y / CARD.x
	return Rect2(Vector2(vp.x * 0.5 - w * 0.5, vp.y * 0.4 - h * 0.5), Vector2(w, h))


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if not _drag:
		pos = lerpf(pos, float(target), 1.0 - exp(-SETTLE * delta))
		if absf(pos - target) < 0.002:
			pos = target
	# the world behind follows the card once the row is nearly still: dim, move, brighten
	var near := posmod(roundi(pos), 4)
	if _fading_to < 0 and near != _home_f and not _drag and absf(pos - roundi(pos)) < 0.25:
		_fading_to = near
	if _fading_to >= 0:
		_fade = minf(1.0, _fade + delta / FADE)
		if _fade >= 1.0:
			_show_world(_fading_to)
			_fading_to = -1
	else:
		_fade = maxf(0.0, _fade - delta / FADE)
	_drift_ship()
	_swear_mark.queue_redraw()
	queue_redraw()


func _show_world(f: int) -> void:
	_home_f = f
	title.set_home(home_world(f))
	if _ship_f != f:
		if _ship != null:
			_ship.queue_free()
		var seat := String(Data.FACTIONS[f]["systems"][0])
		_ship = Models.house_ship(String(Data.HOUSE_SHIPS[seat]["model"]))
		title.main.add_child(_ship)
		_ship_f = f


## The side's ship crossing the view slowly under the card, once every 40 s.
func _drift_ship() -> void:
	if _ship == null or title.main == null:
		return
	var cam := title.main.cam
	var u := fmod(_t / 40.0, 1.0)
	var fwd := -cam.global_basis.z
	var right := cam.global_basis.x
	var up := cam.global_basis.y
	var dir := (fwd * 16.0 + right * lerpf(-12.0, 12.0, u) - up * 10.5)
	var p := cam.global_position + dir
	var wc := Data.planet_pos(title.home) # (the planet's place is not moved on the title; drawn at its title size)
	var wr := Data.planet_radius(title.home) * title.main.planet_scale(title.home) + 3.0
	for i in 12: # a big world close under the camera: come nearer the camera until clear of it
		if p.distance_to(wc) > wr:
			break
		p = cam.global_position + dir * (0.9 - i * 0.07)
	# Ossuren's crescent is laid flat (horns first), so it is tipped to show its face, not its edge
	var top := (up - fwd * 1.6).normalized() if _ship_f == 0 else up
	_ship.global_transform = Transform3D(Basis.looking_at(right, top).scaled(Vector3.ONE * 0.4), p)
	_ship.visible = _fade < 0.5


func _draw() -> void:
	if _fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, _fade * 0.85))
	var ls := clampf(minf(size.x, size.y) / 720.0, 0.55, 1.2) * 118.0 # the mark, top middle, level with the back key
	ls = minf(ls, _card_box().position.y * 0.86) # (held sideways the card stands higher: the mark shrinks to fit over it)
	if ls > 40.0:
		draw_texture_rect(load(LOGO_PATH), Rect2(Vector2(size.x * 0.5 - ls * 0.5, ls * 0.08), Vector2(ls, ls)), false)
	if _tex == null:
		return
	var box := _card_box()
	var gap := box.size.x * 0.9
	var order := [0, 1, 2, 3]
	order.sort_custom(func(a: int, b: int) -> bool: return absf(_off(a)) > absf(_off(b))) # far ones first
	for f: int in order:
		var off := _off(f)
		if absf(off) > 1.7:
			continue
		var k := lerpf(1.0, 0.8, clampf(absf(off), 0.0, 1.0))
		var c := box.get_center() + Vector2(off * gap, absf(off) * box.size.y * 0.04)
		var r := Rect2(c - box.size * k * 0.5, box.size * k)
		var a := lerpf(1.0, 0.55, clampf(absf(off), 0.0, 1.0))
		draw_texture_rect_region(_tex, r, card_rect(f), Color(a, a, a, 1.0))
	# the line under the card and the four marks
	var s := clampf(minf(size.x, size.y) / 720.0, 0.55, 1.2)
	var f := posmod(roundi(pos), 4)
	var fs := int(46 * s)
	var line := String(SAY[f])
	var w := FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if w > size.x - 80.0 * s: # a long line steps down to fit inside its shade
		fs = int(fs * (size.x - 80.0 * s) / w)
		w = FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var y := box.end.y + 62.0 * s
	var col: Color = GoodsCard.SUITS[f].metal.lerp(Color.WHITE, 0.7)
	col.a = clampf(1.0 - absf(_off(f)) * 3.0, 0.0, 1.0)
	var shade := StyleBoxFlat.new() # a soft dark shade under the line
	shade.bg_color = Color(0, 0, 0, 0.42 * col.a)
	shade.set_corner_radius_all(int(28 * s))
	shade.shadow_color = Color(0, 0, 0, 0.25 * col.a)
	shade.shadow_size = int(14 * s)
	draw_style_box(shade, Rect2(size.x * 0.5 - w * 0.5 - 22.0 * s, y - fs * 0.95, w + 44.0 * s, fs * 1.35))
	draw_string(FONT, Vector2(size.x * 0.5 - w * 0.5, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	for k in 4:
		var q := Vector2(size.x * 0.5 + (k - 1.5) * 34.0 * s, y + 42.0 * s)
		var r := (8.0 if k == f else 5.5) * s
		var mc: Color = GoodsCard.SUITS[k].metal
		mc.a = 1.0 if k == f else 0.45
		draw_colored_polygon(PackedVector2Array([q + Vector2(0, -r * 1.3), q + Vector2(r, 0), q + Vector2(0, r * 1.3), q + Vector2(-r, 0)]), mc)


## How far side f is from the card shown, the short way round the row (-2..2).
func _off(f: int) -> float:
	return fposmod(f - pos + 2.0, 4.0) - 2.0


## The swear key's mark: a tick beside the side's emblem (the cards' small bold emblem, in its colour).
func _draw_seal() -> void:
	var f := posmod(roundi(pos), 4)
	var sz := _swear_mark.size
	var h := sz.y * 0.5
	var c := Vector2(sz.x * 0.5, sz.y * 0.5)
	var ink := Color(0.85, 1.0, 0.95)
	var t := c + Vector2(-h * 0.62, 0)
	_swear_mark.draw_polyline(PackedVector2Array([t + Vector2(-h * 0.34, 0), t + Vector2(-h * 0.08, h * 0.28), t + Vector2(h * 0.4, -h * 0.3)]), ink, h * 0.13, true)
	var e := Rect2(c + Vector2(h * 0.62 - h * 0.42, -h * 0.42), Vector2(h, h) * 0.84)
	_swear_mark.draw_texture_rect_region(GoodsCard.atlas(), e, GoodsCard.emblem_small_rect(f), GoodsCard.SUITS[f].metal.lerp(Color.WHITE, 0.25))


func _gui_input(e: InputEvent) -> void:
	var press := e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if e is InputEventScreenTouch or press:
		var down: bool = e.pressed
		var x: float = e.position.x
		if down:
			_drag = true
			_drag_from = pos
			_drag_x = x
			_moved = 0.0
			_vel = 0.0
		elif _drag:
			_drag = false
			if _moved < 12.0: # a tap: on a neighbour, step to it
				var box := _card_box()
				if x < box.position.x:
					step(-1)
				elif x > box.end.x:
					step(1)
			else:
				target = roundi(pos - clampf(_vel * 0.15, -0.6, 0.6))
		accept_event()
	elif (e is InputEventScreenDrag or e is InputEventMouseMotion) and _drag:
		var x: float = e.position.x
		var gap := _card_box().size.x * 0.9
		_moved = maxf(_moved, absf(x - _drag_x))
		var was := pos
		pos = _drag_from - (x - _drag_x) / gap
		_vel = (pos - was) / maxf(get_process_delta_time(), 0.001)
		accept_event()
