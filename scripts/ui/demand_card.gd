class_name DemandCard
extends Control
## An opened demand letter (DemandLetter): over a dim, one small card in the panel kit. Its seal and the house's name;
## the set asked for as small cards, the ones your hand already holds lit (RunState.toward); the days left; the prize.
## A tap anywhere closes it. Few words: the house's name and numbers. Look Claude's picks.

const FONT := preload("res://assets/fonts/Rajdhani-Bold.ttf")
const W := 600.0
const H := 520.0

var run: RunState
var d := {}
var skin := "desert"
var _frame: Panel
var _day_i: Icon
var _coin_i: Icon


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 40
	visible = false
	_frame = Panel.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.scale = Vector2(0.5, 0.5)
	_frame.size = Vector2(W, H) * 2.0
	_frame.show_behind_parent = true
	add_child(_frame)
	_day_i = Icon.make("day", 48)
	_coin_i = Icon.make("coin", 56)
	for ic: Icon in [_day_i, _coin_i]:
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(ic)
	resized.connect(_place)


func open(run_: RunState, i: int, skin_: String) -> void:
	if i < 0 or i >= run_.demands.size():
		return
	run = run_
	d = run.demands[i]
	skin = skin_ if skin_ != "" else "desert"
	_frame.add_theme_stylebox_override("panel", Kit.box("frame", Color.WHITE, false, skin))
	visible = true
	_place()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)
	queue_redraw()


func _place() -> void:
	_frame.position = (size - Vector2(W, H)) * 0.5
	_day_i.position = _frame.position + Vector2(50, H - 100)
	if not d.is_empty():
		var pw := FONT.get_string_size(str(int(d.prize)), HORIZONTAL_ALIGNMENT_LEFT, -1, 72).x
		_coin_i.position = _frame.position + Vector2(W - 60 - pw - 66, H - 104)


func _gui_input(e: InputEvent) -> void:
	if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.is_pressed():
		visible = false
		accept_event()


## The set asked for, as card faces: [text, faction (-1 any)] per card.
static func pattern(d_: Dictionary) -> Array:
	var f := int(d_.faction)
	match String(d_.need):
		"pair_of":
			var t: String = Cards.RANKS[int(d_.rank) - 2]
			return [[t, -1], [t, -1]]
		"three":
			return [["=", -1], ["=", -1], ["=", -1]]
		"flush":
			return [["", f], ["", f], ["", f], ["", f]]
		"run":
			return [["n", -1], ["+1", -1], ["+2", -1], ["+3", -1]]
		"spices":
			return [["J", -1], ["J", -1]]
		"full_house":
			return [["=", -1], ["=", -1], ["=", -1], ["+", -1], ["+", -1]]
	return []


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45), true)
	if d.is_empty():
		return
	var o := _frame.position
	var f := int(d.faction)
	var cols: Array = DemandLetter.colours(f)
	# the seal and the house
	DemandLetter.draw_letter(self, o + Vector2(100, 96), 56, f)
	var who: String = GoodsCard.SUITS[f].name if f >= 0 and f < 4 else "Corith"
	draw_string(FONT, o + Vector2(186, 114), who, HORIZONTAL_ALIGNMENT_LEFT, W - 220, 56, cols[1])
	# the set, the cards already held lit
	var pat := pattern(d)
	var n := pat.size()
	var have := roundi(run.toward(d) * n) if run != null else 0
	var cw := 82.0
	var ch := 128.0
	var gap := 12.0
	var x0 := o.x + (W - (n * cw + (n - 1) * gap)) * 0.5
	var y := o.y + 180.0
	for k in n:
		var r := Rect2(Vector2(x0 + k * (cw + gap), y), Vector2(cw, ch))
		var lit := k < have
		var face: int = pat[k][1]
		var metal: Color = GoodsCard.SUITS[face].metal if face >= 0 else Color(0.95, 0.85, 0.6)
		if lit:
			draw_rect(r.grow(6.0), Color(0.45, 0.97, 0.87, 0.35), true)
		draw_rect(r, Color(0.03, 0.035, 0.08), true)
		draw_rect(r, metal if lit else Color(metal, 0.45), false, 3.0)
		var t := String(pat[k][0])
		if face >= 0 and GoodsCard.atlas() != null:
			var e := cw * 0.6
			draw_texture_rect_region(GoodsCard.atlas(), Rect2(r.get_center() - Vector2(e, e) * 0.5, Vector2(e, e)),
				GoodsCard.emblem_rect(face), Color(1, 1, 1, 1.0 if lit else 0.45))
		elif t != "":
			var tw := FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
			draw_string(FONT, r.get_center() + Vector2(-tw * 0.5, 20), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 56,
				Color(metal, 1.0 if lit else 0.5))
	# by when (days left), and the prize
	var left := maxi(0, ceili(float(d.by) - run.day)) if run != null else 0
	draw_string(FONT, o + Vector2(110, H - 58), str(left), HORIZONTAL_ALIGNMENT_LEFT, -1, 56, Color(1.0, 0.86, 0.55))
	var prize := str(int(d.prize))
	var pw := FONT.get_string_size(prize, HORIZONTAL_ALIGNMENT_LEFT, -1, 72).x
	draw_string(FONT, o + Vector2(W - 60 - pw, H - 54), prize, HORIZONTAL_ALIGNMENT_LEFT, -1, 72, Color(1.0, 0.8, 0.35))
