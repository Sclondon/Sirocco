class_name DemandCard
extends Control
## An opened demand letter (DemandLetter): over a dim, one small panel in the kit that says plainly what is wanted
## (the coordinator: "7 7" said nothing): the seal and who asks; the set's name ("Pair of Silk"); the set as small
## goods cards (GoodsCard), the ones your hand already holds lit (RunState.toward); where to bring it (the asker's
## emblem, "Any Ossuren port", or Sol, the Emperor's seat, for the throne); the days left and the prize; a key to set course to the
## nearest port that takes it. A tap off the key closes it. Look and words Claude's picks.

var FONT: Font = Fonts.text() # (figures and marks; names and the title in Fonts.display())
const W := 560.0
const H := 600.0
const CW := 112.0 # a small card's width at most (3:5); narrower for five
const SHOW := 0.86 # how much of a small card shows over the well's floor (its price row tucked away)
const AMBER := Color(1.0, 0.86, 0.55)
const DIM := Color(0.85, 0.78, 0.62)

var run: RunState
var d := {}
var skin := "desert"
var here := -1 # the port you are docked at (nearest port that takes it is measured from here)
var course: Callable # course.call(p): set course to port p (TradeExchange wires it to the chart's planner)
var _frame: Panel
var _well: Panel
var _day_i: Icon
var _coin_i: Icon
var _cards: Array[GoodsCard] = []
var _slots: Array[Control] = [] # each small card in a clip, so its price row stays under the well's floor
var _rects: Array[Rect2] = [] # the places, in this Control
var _have := 0
var _pat: Array = []
var _go: Button
var _to := -1 # the port the key sets course to
var _opened_at := 0 # (msec) a touch is both a touch and an emulated click: the same press must not close it at once


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 40
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_frame = Panel.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.scale = Vector2(0.5, 0.5)
	_frame.size = Vector2(W, H) * 2.0
	_frame.show_behind_parent = true
	add_child(_frame)
	_well = Panel.new()
	_well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_well.scale = Vector2(0.5, 0.5)
	_well.show_behind_parent = true
	add_child(_well)
	_day_i = Icon.make("day", 40)
	_coin_i = Icon.make("coin", 48)
	for ic: Icon in [_day_i, _coin_i]:
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(ic)
	for k in 5:
		var clip := Control.new()
		clip.clip_contents = true
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.visible = false
		add_child(clip)
		_slots.append(clip)
		var c := GoodsCard.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.add_child(c)
		_cards.append(c)
	_go = Icon.button("course", Vector2(120, 96))
	_go.theme_type_variation = "BuyButton"
	_go.tooltip_text = "Set course"
	_go.pressed.connect(_set_course)
	add_child(_go)
	resized.connect(_place)


func open(run_: RunState, i: int, skin_: String, here_ := -1) -> void:
	if i < 0 or i >= run_.demands.size():
		return
	run = run_
	d = run.demands[i]
	here = here_
	skin = skin_ if skin_ != "" else "desert"
	_frame.add_theme_stylebox_override("panel", Kit.box("frame", Color.WHITE, false, skin))
	_well.add_theme_stylebox_override("panel", Kit.box("inset", Color.WHITE, false, skin))
	_to = nearest_port(int(d.faction), here)
	_go.disabled = _to < 0 or not course.is_valid()
	_go.visible = _to != here # (docked where it is taken: nowhere to go)
	(_go.get_meta("icon") as Icon).set_kind("course", AMBER if not _go.disabled else Color(AMBER, 0.4))
	_pat = pattern(d)
	_have = roundi(run.toward(d) * _pat.size())
	var used := {}
	for k in _cards.size():
		var c := _cards[k]
		c.treat = 0
		var p: Array = _pat[k] if k < _pat.size() else [0, -1]
		_slots[k].visible = k < _pat.size() and int(p[0]) > 0 # (a place with no particular good is drawn blank, _draw)
		if not _slots[k].visible:
			continue
		c.deal(int(p[1]), int(p[0]))
		c.kind = Cards.name_of(Cards.make(0, int(p[0]))) # (the good from the data, Cards.RANK_GOOD)
		c.count = 0
		if k < _have: # (the card of yours that fills this place, with its treatment)
			for h in run.hand.size():
				var hc: int = run.hand[h]
				if not used.has(h) and not Cards.is_joker(hc) and (Cards.rank(hc) == int(p[0]) or (String(d.need) == "spices" and Cards.rank(hc) >= Cards.FACE_RANK)):
					used[h] = true
					c.deal(Cards.suit(hc), Cards.rank(hc))
					c.kind = Cards.name_of(hc)
					c.treat = Cards.treat(hc)
					break
		c.state = GoodsCard.PENDING if k < _have else GoodsCard.NORMAL
		c.modulate = Color.WHITE if k < _have else Color(0.62, 0.62, 0.62, 0.85)
	visible = true
	_opened_at = Time.get_ticks_msec()
	_place()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)
	queue_redraw()


func _place() -> void:
	var o := ((size - Vector2(W, H)) * 0.5).floor()
	_frame.position = o
	var n := _pat.size()
	var gap := 12.0
	var cw := minf(CW, (W - 80.0 - (n - 1) * gap) / maxf(n, 1))
	var ch := cw / 0.6
	var x0 := o.x + (W - (n * cw + (n - 1) * gap)) * 0.5
	var cy := o.y + 176.0
	var wh := CW / 0.6 * SHOW + 22.0
	_well.position = Vector2(o.x + 28.0, cy - 14.0)
	_well.size = Vector2(W - 56.0, wh) * 2.0
	_rects.clear()
	var floor_y := cy - 14.0 + wh - 8.0 # the cards stand on the well's floor, their price rows under it
	for k in n:
		var r := Rect2(Vector2(x0 + k * (cw + gap), floor_y - ch * SHOW), Vector2(cw, ch))
		_rects.append(r)
		_slots[k].position = r.position - Vector2(cw, cw) * 0.15
		_slots[k].size = Vector2(cw * 1.3, ch * SHOW + cw * 0.15) # (room for the lit glow round it)
		_cards[k].position = Vector2(cw, cw) * 0.15
		_cards[k].size = Vector2(cw, ch)
	_day_i.position = o + Vector2(40, H - 92)
	_go.position = Vector2(o.x + W - 36.0 - 120.0, _well.position.y + _well.size.y * 0.5 + 16.0)
	_go.size = Vector2(120, 96)
	if not d.is_empty():
		var pw := FONT.get_string_size(str(int(d.prize)), HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
		_coin_i.position = o + Vector2(W - 40 - pw - 56, H - 96)


func _gui_input(e: InputEvent) -> void:
	if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.is_pressed():
		accept_event()
		if Time.get_ticks_msec() - _opened_at > 250:
			visible = false


func _set_course() -> void:
	if _to < 0 or not course.is_valid():
		return
	course.call(_to)
	(_go.get_meta("icon") as Icon).set_kind("check", Color(0.45, 0.97, 0.87))
	var t := create_tween()
	t.tween_interval(0.35)
	t.tween_property(self, "modulate:a", 0.0, 0.15)
	t.tween_callback(func() -> void: visible = false)


## The nearest market (by straight distance from `from`, else the first) that takes faction f's demands
## (RunState.takes: any port of its systems; the throne's at the Emperor's seat, Sol).
static func nearest_port(f: int, from: int) -> int:
	var best := -1
	var bd := INF
	var at := Data.planet_pos(from) if from >= 0 else Vector3.ZERO
	for p in Data.markets():
		if not RunState.takes(f, p):
			continue
		var dd := at.distance_to(Data.planet_pos(p)) if from >= 0 else float(p)
		if dd < bd:
			bd = dd
			best = p
	return best


## The set's name, plainly ("Pair of Silk", "Ossuren flush").
static func title(d_: Dictionary) -> String:
	match String(d_.need):
		"pair_of":
			return "Pair of %s" % Cards.name_of(Cards.make(0, int(d_.rank)))
		"three":
			return "Three of a kind"
		"flush":
			return "%s flush" % Cards.SUITS[int(d_.faction)]
		"run":
			return "Run of 4"
		"spices":
			return "Pair of spices"
		"full_house":
			return "Full house"
	return RunState.demand_text(d_)


## The set as cards: [rank (0: any), suit (-1: any)] per card. Generic places show a blank card with a mark (_draw).
static func pattern(d_: Dictionary) -> Array:
	var f := int(d_.faction)
	match String(d_.need):
		"pair_of":
			return [[int(d_.rank), -1], [int(d_.rank), -1]]
		"three":
			return [[0, -1], [0, -1], [0, -1]]
		"flush":
			return [[0, f], [0, f], [0, f], [0, f]]
		"run":
			return [[0, -1], [0, -1], [0, -1], [0, -1]]
		"spices":
			return [[11, -1], [11, -1]]
		"full_house":
			return [[0, -1], [0, -1], [0, -1], [0, -1], [0, -1]]
	return []


## What a generic place says over its blank card: = same rank, n.. climbing, + the other rank, J+ any spice.
static func marks(d_: Dictionary) -> Array:
	match String(d_.need):
		"three":
			return ["=", "=", "="]
		"run":
			return ["n", "+1", "+2", "+3"]
		"full_house":
			return ["=", "=", "=", "+", "+"]
		"spices":
			return ["J+", "J+"]
	return []


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.5), true)
	if d.is_empty():
		return
	var o := _frame.position
	var f := int(d.faction)
	var cols: Array = DemandLetter.colours(f)
	# who asks: the seal and the house
	DemandLetter.draw_letter(self, o + Vector2(84, 72), 44, f)
	var who: String = GoodsCard.SUITS[f].name if f >= 0 and f < 4 else "Emperor"
	draw_string(Fonts.display(), o + Vector2(150, 88), who, HORIZONTAL_ALIGNMENT_LEFT, W - 180, Fonts.dsize(44), cols[1])
	# what: the set's name
	var t := title(d)
	var fs := Fonts.dsize(52)
	var df := Fonts.display()
	var tw := df.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	while fs > 24 and tw > W - 60.0: # (shrink rather than clip)
		fs -= 2
		tw = df.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string_outline(df, o + Vector2((W - tw) * 0.5, 150), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.6))
	draw_string(df, o + Vector2((W - tw) * 0.5, 150), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, AMBER)
	# the places with no particular good: a blank card in the asker's or the plain metal, with its mark or emblem
	var mk := marks(d)
	var tex := GoodsCard.atlas()
	for k in mini(_rects.size(), _have): # (held already: teal behind, as the trade screen's lit sets)
		var r := _rects[k]
		draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * SHOW)).grow(6.0), Color(0.45, 0.97, 0.87, 0.4), true)
	for k in mini(_rects.size(), _pat.size()):
		if _slots[k].visible or tex == null:
			continue
		var r := _rects[k]
		var face := int(_pat[k][1])
		var lit := k < _have
		var metal: Color = GoodsCard.SUITS[face].metal if face >= 0 else GoodsCard.GOLD
		var a := 1.0 if lit else 0.55
		var cut := Rect2(r.position, Vector2(r.size.x, r.size.y * SHOW)) # (the same part shows as of the goods cards)
		var src_k := Vector2(GoodsCard.CARD) / r.size
		if lit:
			draw_texture_rect_region(tex, Rect2(r.position - r.size * (GoodsCard.GLOW_K - 1.0) * 0.5, Vector2(r.size.x, r.size.y * SHOW) * GoodsCard.GLOW_K),
				Rect2(GoodsCard.GLOW.position, Vector2(GoodsCard.GLOW.size) * Vector2(1.0, SHOW)), Color(metal, 0.7))
		draw_texture_rect_region(tex, cut, Rect2(Vector2(GoodsCard.GROUND.position), cut.size * src_k), Color(1, 1, 1, a))
		if face >= 0: # a house card: its ground in the house's colour, the frame in the deck's gold (as GoodsCard)
			var tc: Color = GoodsCard.SUITS[face].tint
			draw_rect(cut.grow(-r.size.x * 0.03), Color(tc.r, tc.g, tc.b, minf(tc.a * 1.4, 0.45) * a), true)
		var fc := GoodsCard.AGED_GOLD if face >= 0 else metal
		draw_texture_rect_region(tex, cut, Rect2(Vector2(GoodsCard.LINES.position), cut.size * src_k), Color(fc, a))
		var mid := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.4)
		if face >= 0:
			var e := r.size.x * 0.62
			draw_texture_rect_region(tex, Rect2(mid - Vector2(e, e) * 0.5, Vector2(e, e)), GoodsCard.emblem_rect(face), Color(1, 1, 1, a))
		elif k < mk.size():
			var s := String(mk[k])
			var mw := FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x
			draw_string(FONT, mid + Vector2(-mw * 0.5, 16), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 48, Color(metal, a))
	if String(d.need) == "spices": # (any spice: J, Q, K or A)
		for k in mini(_rects.size(), mk.size()):
			var r := _rects[k]
			var s := String(mk[k])
			var mw := FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
			draw_string_outline(FONT, r.position + Vector2(r.size.x - mw - 4, 34), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, 8, Color(0, 0, 0, 0.9))
			draw_string(FONT, r.position + Vector2(r.size.x - mw - 4, 34), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, AMBER)
	# where: the asker's emblem and which ports take it
	var wy := _go.position.y + 62.0
	var where := "Any %s port" % who if f >= 0 else String(Data.EMPEROR_ROW.seat)
	var wfs := Fonts.dsize(40) # (smaller till it fits: a long house name)
	while wfs > 26 and Fonts.display().get_string_size(where, HORIZONTAL_ALIGNMENT_LEFT, -1, wfs).x > W - 260.0:
		wfs -= 2
	var x := o.x + 44.0
	if f >= 0 and GoodsCard.atlas() != null:
		draw_texture_rect_region(GoodsCard.atlas(), Rect2(Vector2(x, wy - 34), Vector2(40, 40)), GoodsCard.emblem_small_rect(f))
	else:
		DemandLetter.draw_letter(self, Vector2(x + 20, wy - 14), 18, f)
	draw_string(Fonts.display(), Vector2(x + 48, wy), where, HORIZONTAL_ALIGNMENT_LEFT, W - 260.0, wfs, cols[1].lerp(Color.WHITE, 0.25))
	# when: days left; the prize
	var left := maxi(0, ceili(float(d.by) - run.day)) if run != null else 0
	draw_string(FONT, o + Vector2(88, H - 58), "%d days left" % left if left != 1 else "1 day left",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 34, AMBER if left > 3 else Color(1.0, 0.5, 0.4))
	var prize := str(int(d.prize))
	var pw := FONT.get_string_size(prize, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
	draw_string(FONT, o + Vector2(W - 40 - pw, H - 52), prize, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, Color(1.0, 0.8, 0.35))
