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
const SAY := ["One more card in the hold", "Burns a quarter less fuel", "Cheaper parts, a tougher hull",
	"Demands pay far more"]
const FONT := preload("res://assets/fonts/Rajdhani-Bold.ttf")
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
	var seat := String(Data.FACTIONS[f]["systems"][0])
	for i in Data.PLANETS.size():
		if Data.system_name(Data.planet_system(i)) == seat and bool(Data.PLANETS[i].get("capital", false)):
			return i
	return 0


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
	TitleView.style_button(_swear)
	_swear.pressed.connect(func() -> void: sworn.emit(target))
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


func step(dir: int) -> void:
	target = clampi(target + dir, 0, 3)


func _layout() -> void:
	var vp := size
	if vp.x <= 0.0:
		return
	var s := clampf(minf(vp.x, vp.y) / 720.0, 0.55, 1.2)
	var b := 160.0 * s
	var y := vp.y * 0.87
	_swear.size = Vector2(b, b)
	_swear.position = Vector2(vp.x * 0.5 - b * 0.5, y - b * 0.5)
	_swear_mark.size = _swear.size
	for k in 2:
		var a := [_left, _right][k] as Button
		var w := 104.0 * s
		a.size = Vector2(w, w)
		a.position = Vector2(vp.x * 0.5 + (k * 2 - 1) * (b * 0.5 + 40.0 * s + w * 0.5) - w * 0.5, y - w * 0.5)
	var bw := 88.0 * s
	_back.size = Vector2(bw, bw)
	_back.position = Vector2(24.0 * s, 24.0 * s)


## The card's size and middle on screen.
func _card_box() -> Rect2:
	var vp := size
	var w := minf(vp.x * 0.64, vp.y * 0.52 * float(CARD.x) / CARD.y)
	var h := w * CARD.y / CARD.x
	return Rect2(Vector2(vp.x * 0.5 - w * 0.5, vp.y * 0.41 - h * 0.5), Vector2(w, h))


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if not _drag:
		pos = lerpf(pos, float(target), 1.0 - exp(-SETTLE * delta))
		if absf(pos - target) < 0.002:
			pos = target
	_left.disabled = target <= 0
	_right.disabled = target >= 3
	_left.modulate.a = 0.35 if target <= 0 else 1.0
	_right.modulate.a = 0.35 if target >= 3 else 1.0
	# the world behind follows the card once the row is nearly still: dim, move, brighten
	var near := clampi(roundi(pos), 0, 3)
	if _fading_to < 0 and near != _home_f and not _drag and absf(pos - near) < 0.25:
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
	var p := cam.global_position + fwd * 16.0 + right * lerpf(-12.0, 12.0, u) - up * 8.5
	_ship.global_transform = Transform3D(Basis.looking_at(right, up).scaled(Vector3.ONE * 0.4), p)
	_ship.visible = _fade < 0.5


func _draw() -> void:
	if _fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, _fade * 0.85))
	if _tex == null:
		return
	var box := _card_box()
	var gap := box.size.x * 0.9
	var order := [0, 1, 2, 3]
	order.sort_custom(func(a: int, b: int) -> bool: return absf(a - pos) > absf(b - pos)) # far ones first
	for f: int in order:
		var off := f - pos
		if absf(off) > 1.7:
			continue
		var k := lerpf(1.0, 0.8, clampf(absf(off), 0.0, 1.0))
		var c := box.get_center() + Vector2(off * gap, absf(off) * box.size.y * 0.04)
		var r := Rect2(c - box.size * k * 0.5, box.size * k)
		var a := lerpf(1.0, 0.55, clampf(absf(off), 0.0, 1.0))
		draw_texture_rect_region(_tex, r, card_rect(f), Color(a, a, a, 1.0))
	# the line under the card and the four marks
	var s := clampf(minf(size.x, size.y) / 720.0, 0.55, 1.2)
	var f := clampi(roundi(pos), 0, 3)
	var fs := int(38 * s)
	var line := String(SAY[f])
	var w := FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var y := box.end.y + 50.0 * s
	var col: Color = GoodsCard.SUITS[f].metal.lerp(Color.WHITE, 0.7)
	col.a = clampf(1.0 - absf(pos - f) * 3.0, 0.0, 1.0)
	draw_string_outline(FONT, Vector2(size.x * 0.5 - w * 0.5, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(8 * s), Color(0, 0, 0, 0.7 * col.a))
	draw_string(FONT, Vector2(size.x * 0.5 - w * 0.5, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	for k in 4:
		var q := Vector2(size.x * 0.5 + (k - 1.5) * 34.0 * s, y + 34.0 * s)
		var r := (8.0 if k == f else 5.5) * s
		var mc: Color = GoodsCard.SUITS[k].metal
		mc.a = 1.0 if k == f else 0.45
		draw_colored_polygon(PackedVector2Array([q + Vector2(0, -r * 1.3), q + Vector2(r, 0), q + Vector2(0, r * 1.3), q + Vector2(-r, 0)]), mc)


## The swear button's mark: the charter seal with the side's emblem in it (PartPlate's symbol).
func _draw_seal() -> void:
	var f := clampi(roundi(pos), 0, 3)
	var c := _swear_mark.size * 0.5
	PartPlate.draw_symbol(_swear_mark, "charter_%d" % f, c, _swear_mark.size.x * 0.3, Color(0.85, 1.0, 0.95))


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
				target = clampi(roundi(pos - clampf(_vel * 0.15, -0.6, 0.6)), 0, 3)
		accept_event()
	elif (e is InputEventScreenDrag or e is InputEventMouseMotion) and _drag:
		var x: float = e.position.x
		var gap := _card_box().size.x * 0.9
		_moved = maxf(_moved, absf(x - _drag_x))
		var was := pos
		pos = clampf(_drag_from - (x - _drag_x) / gap, -0.3, 3.3)
		_vel = (pos - was) / maxf(get_process_delta_time(), 0.001)
		accept_event()
