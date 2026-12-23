class_name DemandLetter
extends Control
## A great house's demand (RunState.demands) as a small sealed letter in the faction's colour (the throne's in gold):
## on the trade page at a port that takes it, and on the star chart at the faction's seats (MapUI draws it with
## `draw_letter`). A tap opens it (`DemandCard`): who, what set, by when, the prize, and how much of the set your hand
## already holds, lit. Few words: the house's name, numbers and symbols. Look Claude's picks.

signal opened(index: int)

const THRONE_COL := Color(0.98, 0.86, 0.52)
const PAPER := Color(0.86, 0.8, 0.68)

var index := -1 # into RunState.demands
var faction := -1
var near := false # the hand holds the whole set: the seal glows
var _pulse := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(96, 96) # (the tap; the letter is drawn smaller inside it)


func _gui_input(e: InputEvent) -> void:
	if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.is_pressed():
		opened.emit(index)
		accept_event()


func _process(delta: float) -> void:
	if near and is_visible_in_tree():
		_pulse += delta
		queue_redraw()


func _draw() -> void:
	draw_letter(self, size * 0.5, minf(size.x, size.y) * 0.36, faction, 0.0, (0.5 + 0.5 * sin(_pulse * 4.0)) if near else 0.0)


## The faction's colours: [wax, edge] (-1 the throne).
static func colours(f: int) -> Array:
	if f < 0 or f >= 4:
		return [Color(0.72, 0.55, 0.18), THRONE_COL]
	var row: Dictionary = GoodsCard.SUITS[f]
	return [row.deep.lerp(row.metal, 0.35), row.metal]


## A sealed letter centred on c, s its half width: folded paper, the flap, a wax seal in the faction's colour with its
## emblem. `glow` 0..1 lights the seal (the hand holds the set).
static func draw_letter(ci: CanvasItem, c: Vector2, s: float, f: int, _open := 0.0, glow := 0.0) -> void:
	var cols := colours(f)
	var w := s
	var h := s * 0.66
	var r := Rect2(c - Vector2(w, h), Vector2(w, h) * 2.0)
	ci.draw_rect(r.grow(2.0), Color(0, 0, 0, 0.55), true)
	ci.draw_rect(r, PAPER, true)
	ci.draw_polyline(PackedVector2Array([r.position, c + Vector2(0, h * 0.15), Vector2(r.end.x, r.position.y)]),
		PAPER.darkened(0.35), maxf(1.5, s * 0.06), true)
	ci.draw_rect(r, (cols[1] as Color).darkened(0.2), false, maxf(1.5, s * 0.05))
	var sc := c + Vector2(0, h * 0.2)
	var sr := s * 0.36
	if glow > 0.0:
		ci.draw_circle(sc, sr * (1.4 + 0.3 * glow), Color(cols[1], 0.45 * glow), true, -1.0, true)
	ci.draw_circle(sc, sr * 1.08, (cols[0] as Color).darkened(0.35), true, -1.0, true)
	ci.draw_circle(sc, sr, cols[0], true, -1.0, true)
	var tex := GoodsCard.atlas()
	if f >= 0 and f < 4 and tex != null:
		var e := sr * 1.3
		ci.draw_texture_rect_region(tex, Rect2(sc - Vector2(e, e) * 0.5, Vector2(e, e)), GoodsCard.emblem_small_rect(f), Color(1, 1, 1, 0.9))
	elif GoodsCard.throne_tex() != null: # the throne: the Emperor's sun crown
		var e := sr * 1.5
		ci.draw_texture_rect_region(GoodsCard.throne_tex(), Rect2(sc - Vector2(e, e) * 0.5, Vector2(e, e)), Rect2(GoodsCard.THRONE_SMALL), Color(1, 1, 1, 0.95))
