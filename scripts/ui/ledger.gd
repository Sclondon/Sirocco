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

const INK := ConsoleScreen.INK
const WARN := Color(1.0, 0.3, 0.22)
const FLASH := 0.45
const LINES := [["coin", "gold"], ["crate", "cards"]]
const EXACT := 99999
const SHRINK := 0.72
## Of the glass's height: the digits' height, and where each line's foot sits.
const CAP := 0.2
const FOOT := [0.4, 0.78]
## Of the digits' height: the margin round them, the gap between symbol and number. DIGIT: the font size over the
## height of its figures (Rajdhani Bold).
const MARGIN := 0.45
const GAP := 0.3
const ICON := 1.0
const DIGIT := 1.52

var console: Console
var _font: Font = preload("res://assets/fonts/Rajdhani-Bold.ttf")
var _quad := PackedVector2Array() # TL, TR, BR, BL in canvas units, relative to this control
var _text: Array[String] = []
var _flash: Array[float] = []
var _full := false
var _icons: Array[Icon] = []
## Tools: show these strings instead of the run's (e.g. ["12/12", "123456"]).
var force: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for l in LINES:
		var i := Icon.make(String(l[0]), 8.0, INK)
		add_child(i)
		_icons.append(i)
		_text.append("")
		_flash.append(0.0)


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
	if full != _full:
		_full = full
		_icons[1].set_kind("crate", WARN if full else INK)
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


func _foot(k: int) -> float:
	return (_quad[0].y + _quad[1].y) * 0.5 + _h() * float(FOOT[k])


func _lay() -> void:
	var c := _h() * CAP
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
	return _right(_foot(k) - c) - c * MARGIN - (_x0() + c * ICON + c * GAP)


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
	var x := _x0() + c * ICON + c * GAP
	for k in LINES.size():
		if _text[k] == "":
			continue
		var t := shown(k)
		var col := WARN if (k == 1 and _full) else INK
		var f := _flash[k] / FLASH
		col = col.lerp(Color(1.0, 0.97, 0.88), f * 0.8)
		var at := Vector2(x, _foot(k))
		draw_string_outline(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, maxi(2, sz / 8), Color(col, 0.16 + 0.25 * f))
		draw_string(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)
