class_name Ledger
extends Control
## The money and cards readout on the left desk's screen panel (the user, 2026-12-23: "money and cargo space should go
## on a screen panel right here", then "a little too cramped, needs some margins"; the model's "Ledger", its glass
## between the markers LedgerTL, LedgerTR, LedgerBR, LedgerBL, its right side slanted). Two lines, each the top bar's
## symbol in one column and a number in the next, drawn as light on the dark glass in the radar's amber (a soft wide
## glow under a sharp line). Half a digit's height of glass at least round them. Money on top, cards held below (the
## coordinator's order). Sums are exact up to 99,999 (the digits a little smaller for the widest, never under SHRINK of
## their size: trading needs the exact sum); past that shortened (123.4k, 123k).
## A changed number flashes for a moment; a full hold is drawn in the warning colour. Drawn only when a number
## changes (and through a flash), never every frame. LINES is the one list of what it shows: [icon, what it reads].
## Behind the money a large coin turns (the user, 2026-12-23: "The money logo needs to be bigger on the screen and
## spinning, its okay if its 'behind' the text"): the coin model pre-rendered turning once in COIN_FRAMES pictures
## (assets/ui/coin/coin_spin.png, tools/bake_coin_spin.gd), one drawn at a time by its own small CanvasItem (_Coin,
## behind this one), redrawn only when the frame changes (~7 a second), dimmed into the glass; the figures over it are
## brighter with a thin dark edge. Money in: it spins faster and brightens for a moment; money out: one quick turn the
## other way. The money line has no small icon; the coin sits upper left, about two thirds of the glass high.
## The cards line (the user, 2026-12-23: "The cargo icon should be the back of the card i guess and it should be
## staggered slightly down and to the right of the money label"), then "The card should come up from off the bottom
## of the screen") is a large card back (GoodsCard.back_tex) rising from the glass's foot under the coin, the count
## over its right part, the line further right (INDENT) and lower than the money.

const INK := ConsoleScreen.INK
const WARN := Color(1.0, 0.3, 0.22)
const FLASH := 0.45
const LINES := [["coin", "gold"], ["crate", "cards"]]
const EXACT := 99999
const SHRINK := 0.72
## Of the glass's height: the digits' height, and where each line's foot sits.
const CAP := 0.2
const FOOT := [0.42, 0.86]
## Of the glass's height: where each line's figures start, from the glass's left edge (the cards line further right
## for the stagger; its card before the figures).
const INDENT := [0.2, 0.42]
## The card back (the user, drawing on the stills: "The card should come up from off the bottom of the screen"): of
## the glass's height, its top-left corner from the glass's top-left and its width (3:5); its lower part runs off the
## glass's foot. It rises a little when a card comes in, sinks when one goes, and shakes once when the hold fills.
const CARD_AT := Vector2(0.14, 0.69)
## A clear gap of glass between the coin and the card, at rest and at the top of its bump (the user: "The money screen
## card is too tall it shouldn't touch the coin"). So little of the card shows that its picture starts CARD_SKIP down
## the back (its top band left out), so the swirl's upper half still shows above the glass's foot.
const CARD_SKIP := 0.2
const CARD_WIDE := 0.45
const CARD_BUMP := 0.04
## Of the digits' height: the margin round them, the gap between symbol and number. DIGIT: the font size over the
## height of its figures (Rajdhani Bold).
const MARGIN := 0.45
const GAP := 0.3
const ICON := 1.0
const DIGIT := 1.52
const COIN_TEX := preload("res://assets/ui/coin/coin_spin.png")
const COIN_FRAMES := 32
const COIN_COLS := 8
const COIN_TURN := 4.5 # s a turn at rest
## Of the glass's height: the coin's radius, and its middle from the glass's top-left corner (upper left, behind the
## money figures, partly behind the card). Dimmed only as much as reading the figures over it needs.
const COIN_R := 0.27
const COIN_AT := Vector2(0.29, 0.32)
const COIN_DIM := Color(0.68, 0.58, 0.46, 0.8)
## The figures: brighter than the coin under them (the radar's amber lifted toward cream).
const FIGURES := Color(1.0, 0.88, 0.66)

var console: Console
var _font: Font = preload("res://assets/fonts/Rajdhani-Bold.ttf")
var _quad := PackedVector2Array() # TL, TR, BR, BL in canvas units, relative to this control
var _text: Array[String] = []
var _flash: Array[float] = []
var _full := false
var _count := -1
var _card_y := 0.0 # the card's bump (of the glass's height: - up), and its speed
var _card_v := 0.0
var _shake := 0.0
var _icons: Array[Icon] = []
var _coin: _Coin
var _gold := -1
## Tools: show these strings instead of the run's (e.g. ["12/12", "123456"]).
var force: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for l in LINES:
		var i := Icon.make(String(l[0]), 8.0, INK)
		add_child(i)
		_icons.append(i)
		_text.append("")
		_flash.append(0.0)
	_icons[0].visible = false
	_icons[1].visible = false
	_coin = _Coin.new()
	_coin.show_behind_parent = true
	add_child(_coin)


## Each frame from Console: the glass's corners as drawn (canvas units: TL, TR, BR, BL) and the run.
func step(delta: float, quad: PackedVector2Array, run: RunState) -> void:
	if run == null or quad.size() != 4 or quad[0].distance_to(quad[2]) < 6.0:
		visible = false
		return
	visible = true
	var box := Rect2(quad[0], Vector2.ZERO)
	for q in quad:
		box = box.expand(q)
	var local := PackedVector2Array()
	for q in quad:
		local.append(q - box.position)
	if position != box.position or local != _quad:
		position = box.position
		size = box.size
		_quad = local
		_lay()
	var dirty := false
	var full := run.cargo_count() >= run.capacity()
	for k in LINES.size():
		var t := String(force[k]) if k < force.size() else _value(String(LINES[k][1]), run)
		if t != _text[k]:
			if _text[k] != "":
				_flash[k] = FLASH
			_text[k] = t
			dirty = true
		if _flash[k] > 0.0:
			_flash[k] = maxf(0.0, _flash[k] - delta)
			dirty = true
	_coin.step(delta)
	if force.is_empty():
		if _gold >= 0 and run.gold > _gold:
			_coin.gain()
		elif _gold >= 0 and run.gold < _gold:
			_coin.spend()
		_gold = run.gold
	var n := run.cargo_count() if force.is_empty() else _count
	if _count >= 0 and n != _count:
		_card_v += -CARD_BUMP * 14.0 * signf(n - _count)
	_count = n
	if full and not _full:
		_shake = 1.0
	if absf(_card_y) > 0.0005 or absf(_card_v) > 0.001 or _shake > 0.0:
		_card_v += (-_card_y * 160.0 - _card_v * 14.0) * delta
		_card_y += _card_v * delta
		_shake = maxf(0.0, _shake - delta * 2.5)
		dirty = true
	if full != _full:
		_full = full
		dirty = true
	if dirty:
		queue_redraw()


func _value(what: String, run: RunState) -> String:
	match what:
		"gold":
			return str(run.gold)
		"cards":
			return "%d/%d" % [run.cargo_count(), run.capacity()]
	return ""


func _h() -> float:
	return (_quad[3].y + _quad[2].y) * 0.5 - (_quad[0].y + _quad[1].y) * 0.5


# The glass's right side at a height (it slants).
func _right(y: float) -> float:
	var t := clampf((y - _quad[1].y) / maxf(_quad[2].y - _quad[1].y, 1.0), 0.0, 1.0)
	return lerpf(_quad[1].x, _quad[2].x, t)


func _x0() -> float:
	return maxf(_quad[0].x, _quad[3].x) + _h() * CAP * MARGIN


func _left() -> float:
	return maxf(_quad[0].x, _quad[3].x)


func _top() -> float:
	return (_quad[0].y + _quad[1].y) * 0.5


# Where line k's figures start.
func _tx(k: int) -> float:
	return _left() + _h() * float(INDENT[k])


func _foot(k: int) -> float:
	return (_quad[0].y + _quad[1].y) * 0.5 + _h() * float(FOOT[k])


func _lay() -> void:
	var c := _h() * CAP
	var r := _h() * COIN_R
	_coin.position = Vector2(_left(), _top()) + COIN_AT * _h() - Vector2(r, r)
	_coin.size = Vector2(r, r) * 2.0
	_coin.queue_redraw()
	for k in _icons.size():
		_icons[k].position = Vector2(_x0(), _foot(k) - c * (ICON * 0.5 + 0.5))
		_icons[k].size = Vector2(c * ICON, c * ICON)
	queue_redraw()


# A sum past EXACT shortened until it fits `room` at size `sz`.
func _fit(t: String, room: float, sz: int) -> String:
	if not t.is_valid_int() or t.to_int() <= EXACT or _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x <= room:
		return t
	var v := float(t.to_int())
	var tries := ["%.1fk" % (v / 1000.0), "%dk" % int(v / 1000.0)] if v < 1.0e6 else ["%.1fM" % (v / 1.0e6), "%dM" % int(v / 1.0e6)]
	for s: String in tries:
		if _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x <= room:
			return s
	return tries[-1]


func _room(k: int) -> float:
	var c := _h() * CAP
	return _right(_foot(k) - c) - c * MARGIN - _tx(k)


# The digits' size: CAP of the glass, a little less (down to SHRINK) if a line that must be exact (money to EXACT,
# the cards) would not fit its room. Both lines keep one size.
func _size() -> int:
	var sz := int(round(_h() * CAP * DIGIT))
	var least := int(sz * SHRINK)
	while sz > least and not _fits_all(sz):
		sz -= 1
	return sz


func _fits_all(sz: int) -> bool:
	for k in LINES.size():
		var t := _text[k]
		if t.is_valid_int() and t.to_int() > EXACT:
			continue
		if _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > _room(k):
			return false
	return true


## What a line shows as drawn (after any shortening), for tools.
func shown(k: int) -> String:
	if _quad.size() != 4 or k >= _text.size():
		return ""
	return _fit(_text[k], _room(k), _size())


func _draw() -> void:
	if _quad.size() != 4:
		return
	var c := _h() * CAP
	var sz := _size()
	# the card back: its top part, cut by the glass's foot, a dark edge and a gold one; red-tinted when the hold is full
	var back := GoodsCard.back_tex()
	if back != null:
		var h := _h()
		var cw := h * CARD_WIDE
		var ch := cw * 5.0 / 3.0
		var at := Vector2(_left(), _top()) + CARD_AT * h + Vector2(sin(_shake * 40.0) * _shake * h * 0.03, _card_y * h)
		var foot := (_quad[2].y + _quad[3].y) * 0.5
		var shown_h := clampf(foot - at.y, 0.0, ch)
		if shown_h > 1.0:
			var r := Rect2(at, Vector2(cw, shown_h))
			var bh := float(back.get_height())
			var src := Rect2(0.0, bh * CARD_SKIP, back.get_width(), minf(bh * shown_h / ch, bh * (1.0 - CARD_SKIP)))
			var e := maxf(1.0, h * 0.012)
			draw_rect(Rect2(r.position - Vector2(e, e), r.size + Vector2(e * 2.0, e)), Color(0.05, 0.03, 0.02, 0.85))
			draw_texture_rect_region(back, r, src, Color(1.5, 1.2, 1.05) if _full else Color(1.45, 1.35, 1.15, 0.92))
			var g := Color(1.0, 0.82, 0.45)
			var gw := maxf(1.0, h * 0.014)
			draw_polyline(PackedVector2Array([r.position + Vector2(0, shown_h), r.position, r.position + Vector2(cw, 0),
				r.position + Vector2(cw, shown_h)]), g, gw)
	for k in LINES.size():
		var x := _tx(k)
		if _text[k] == "":
			continue
		var t := shown(k)
		var col := WARN if (k == 1 and _full) else FIGURES
		var f := _flash[k] / FLASH
		col = col.lerp(Color(1.0, 0.97, 0.88), f * 0.8)
		var at := Vector2(x, _foot(k))
		draw_string_outline(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, maxi(2, sz / 7), Color(0.05, 0.03, 0.02, 0.85))
		draw_string_outline(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, maxi(2, sz / 8), Color(col, 0.16 + 0.25 * f))
		draw_string(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


## The turning coin behind the money (see the header). Its own CanvasItem, so a new frame redraws only it.
class _Coin extends Control:
	var _turn := 0.0 # turns, any real number
	var _boost := 0.0 # 1 just after money came in, easing to 0
	var _back := 0.0 # turns still to go backwards (money out)
	var _frame := -1
	var _lit := -1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func gain() -> void:
		_boost = 1.0

	func spend() -> void:
		_back = 1.0

	func step(delta: float) -> void:
		var rate := 1.0 / COIN_TURN * (1.0 + 4.0 * _boost)
		_boost = maxf(0.0, _boost - delta * 0.9)
		if _back > 0.0:
			var d := minf(_back, delta * 2.2)
			_back -= d
			_turn -= d
		else:
			_turn += rate * delta
		var f := posmod(int(floor(_turn * COIN_FRAMES)), COIN_FRAMES)
		var lit := snappedf(_boost, 0.05)
		if f != _frame or lit != _lit:
			_frame = f
			_lit = lit
			queue_redraw()

	func _draw() -> void:
		if _frame < 0:
			return
		var px := COIN_TEX.get_width() / COIN_COLS
		var src := Rect2((_frame % COIN_COLS) * px, (_frame / COIN_COLS) * px, px, px)
		var col := COIN_DIM.lerp(Color(1.0, 0.92, 0.75, 1.0), _lit * 0.7)
		draw_texture_rect_region(COIN_TEX, Rect2(Vector2.ZERO, size), src, col)
