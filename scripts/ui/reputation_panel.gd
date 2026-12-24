class_name ReputationPanel
extends Control
## The factions' reputation screen (the user, 2026-12-23: "We need a reputation screen for the factions then
## probably"). You back one of the four sides; hands sold to a side help it take systems; whoever holds the most
## systems on the last day takes the throne; rivals may try to buy you. Opened from the star chart (the key beside
## the market's, wearing your side's emblem, or a faction's row in the legend), over the chart as the market is.
##
## First view: the race for the throne (a column of held systems per side as hexagons, its emblem, count and trend,
## the leader crowned, yours marked in gold, the days left) and your standing with each side on a five-step scale
## from hostile to sworn, drawn as moon phases (new moon hostile .. full moon sworn, the step you are at ringed).
## Touch a side: its page washed in its colour: its emblem, your moons and step, what that step gives you and the
## next would, the last things that moved it, its open orders, a line on who they are, and a key that shows its
## territory on the chart.
##
## Data: `RunState.rep_view(f)` and `run.side` when the rules give them (afd3bc3's names), else FAKE so the look
## can be judged first. Drawn in code on one canvas in UI units (Skins.zoom), the frame from the panel kit.
## Layout, symbols and the moon scale are Claude's picks.

const STEPS := 5
const INK := Color(1.0, 0.9, 0.72)
const DIM := Color(1.0, 0.9, 0.72, 0.4)
const UP := Color(0.45, 1.0, 0.7)
const DOWN := Color(1.0, 0.42, 0.38)
const GOLD := Color(1.0, 0.8, 0.3)
const DAYS := 150
const PAD := 34.0

## Made-up values in rep_view's shape until the rules are in.
const FAKE_DAY := 61
const FAKE_SIDE := 1
const FAKE := [
	{"step": 2, "step_name": "Neutral", "within": 0.6, "held": 6, "held_start": 5, "trend": 0.6,
		"gives": ["Fair prices"], "next_gives": ["10% off", "Patrols help you"],
		"log": [{"day": 58, "text": "Sold a flush", "delta": 3}, {"day": 52, "text": "Fought a patrol", "delta": -2},
			{"day": 47, "text": "Sold a pair", "delta": 1}],
		"orders": [{"faction": 0, "need": "three", "rank": 0, "by": 70, "prize": 1100}],
		"line": "Old gold of the inner arm", "is_side": false},
	{"step": 4, "step_name": "Sworn", "within": 1.0, "held": 5, "held_start": 5, "trend": 0.0,
		"gives": ["25% off", "Free repairs", "Patrols escort you"], "next_gives": [],
		"log": [{"day": 60, "text": "Sold four of a kind", "delta": 4}, {"day": 55, "text": "Delivered order", "delta": 2}],
		"orders": [{"faction": 1, "need": "flush", "rank": 0, "by": 66, "prize": 1600}],
		"line": "Sapphire fleets of the outer dark", "is_side": true},
	{"step": 0, "step_name": "Hostile", "within": 0.3, "held": 7, "held_start": 4, "trend": 1.0,
		"gives": ["Tolls doubled", "Patrols attack"], "next_gives": ["Patrols ignore you"],
		"log": [{"day": 59, "text": "Sold to Vael", "delta": -2}, {"day": 44, "text": "Refused a bribe", "delta": -3}],
		"orders": [{"faction": 2, "need": "pair_of", "rank": 9, "by": 64, "prize": 700}],
		"line": "Iron and embers at the core", "is_side": false},
	{"step": 1, "step_name": "Cold", "within": 0.4, "held": 4, "held_start": 5, "trend": -0.7,
		"gives": ["10% dearer"], "next_gives": ["Fair prices"],
		"log": [{"day": 57, "text": "Sold to Vael", "delta": -1}, {"day": 51, "text": "Sold a pair", "delta": 1}],
		"orders": [],
		"line": "Pearl courts of the near stars", "is_side": false},
]

signal show_territory(f: int)

var main: Main
var page := -1 # -1 the first view, else the side shown
var _paused_game := false
var _c: Control # the canvas, in UI units
var _close: Button
var _back: Button
var _map_key: Button
var _hits: Array = [] # [Rect2, side]
var _goods_tex := {}
var _peek := -1 # the moon touched on a side's page (-1: your own step)
var _moon_hits: Array = [] # [Rect2, step]
var _map_was := Color.WHITE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.75) # the chart behind is busy: only a faint galaxy shows
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_c = Control.new()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_all)
	add_child(_c)
	theme = Skins.theme("desert")
	_close = Icon.button("cross", Vector2(104, 104))
	_close.pressed.connect(close)
	_c.add_child(_close)
	_back = Icon.button("back", Vector2(104, 104))
	_back.pressed.connect(func() -> void: show_page(-1))
	_c.add_child(_back)
	_map_key = Icon.button("map", Vector2(104, 104))
	_map_key.pressed.connect(func() -> void:
		var f := page
		close()
		show_territory.emit(f))
	_c.add_child(_map_key)
	resized.connect(_fit)
	hide()


func open(f := -1) -> void:
	show()
	if main != null and main.hud != null and main.hud.map != null: # the chart's own keys and names fade right back
		_map_was = main.hud.map.modulate
		main.hud.map.modulate = Color(1, 1, 1, 0.12)
	show_page(f)
	if main != null and main.state != Main.S.PORT and not get_tree().paused:
		get_tree().paused = true
		_paused_game = true


func close() -> void:
	hide()
	if main != null and main.hud != null and main.hud.map != null:
		main.hud.map.modulate = _map_was
	if _paused_game:
		get_tree().paused = false
		_paused_game = false


func show_page(f: int) -> void:
	page = f
	_peek = -1
	_fit()


func _live() -> bool:
	return main != null and main.run != null and main.run.has_method("rep_view")


func _view(f: int) -> Dictionary:
	return main.run.call("rep_view", f) if _live() else FAKE[f]


func _day() -> int:
	return int(main.run.day) if _live() else FAKE_DAY


func _side() -> int:
	return int(main.run.get("side")) if _live() else FAKE_SIDE


func _fit() -> void:
	if not is_inside_tree():
		return
	var k := Skins.zoom(self)
	_c.scale = Vector2(k, k)
	_c.size = size / k
	var w := _c.size
	_close.position = Vector2(w.x - 104 - PAD, PAD)
	_back.visible = page >= 0
	_back.position = Vector2(PAD, PAD)
	_map_key.visible = page >= 0
	_map_key.position = Vector2(w.x - 104 - PAD, w.y - 104 - PAD)
	_c.queue_redraw()


func _gui_input(e: InputEvent) -> void:
	var at := Vector2.INF
	if e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed:
		at = (e as InputEventScreenTouch).position
	elif e is InputEventMouseButton and (e as InputEventMouseButton).pressed and e.device != InputEvent.DEVICE_ID_EMULATION: # (not the mouse copy of a touch)
		at = (e as InputEventMouseButton).position
	if at == Vector2.INF:
		return
	var q := at / _c.scale
	if page >= 0:
		for h: Array in _moon_hits:
			if (h[0] as Rect2).has_point(q):
				_peek = -1 if int(h[1]) == _peek else int(h[1])
				_c.queue_redraw()
				accept_event()
				return
		return
	for h: Array in _hits:
		if (h[0] as Rect2).has_point(q):
			show_page(int(h[1]))
			accept_event()
			return


# ---------------------------------------------------------------- drawing

func _draw_all() -> void:
	_hits.clear()
	var w := _c.size
	var r := Rect2(Vector2(8, 8), w - Vector2(16, 16))
	_c.draw_style_box(Kit.box("frame", Color.WHITE, false, "desert"), r)
	var inner := r.grow(-58)
	_c.draw_rect(inner, Color(0.015, 0.02, 0.035, 0.72)) # darker than the kit glass: the chart behind is busy
	if page >= 0:
		var s: Dictionary = GoodsCard.SUITS[page]
		_c.draw_rect(inner, Color(s["deep"], 0.4))
		_draw_page(inner, page)
	else:
		_draw_first(inner)


func _draw_first(r: Rect2) -> void:
	var wide := r.size.x > r.size.y * 1.05
	var mine := _side()
	# head: the days left (an hourglass and the number), the close key opposite
	_hourglass(r.position + Vector2(36, 66), 30.0, INK)
	_text(r.position + Vector2(80, 86), str(maxi(DAYS - _day(), 0)), 56, INK)
	var top := r.position.y + 150.0
	var race: Rect2
	var stand: Rect2
	if wide:
		var half := (r.size.x - 50.0) * 0.5
		race = Rect2(r.position.x, top, half, r.end.y - top)
		stand = Rect2(r.position.x + half + 50.0, r.position.y + 130.0, half, r.end.y - r.position.y - 130.0)
	else:
		var sh := minf(r.size.y * 0.42, 4 * 150.0)
		race = Rect2(r.position.x, top, r.size.x, r.end.y - top - sh - 30.0)
		stand = Rect2(r.position.x, r.end.y - sh, r.size.x, sh)
	var views: Array = []
	for f in 4:
		views.append(_view(f))
	_draw_race(race, views, mine)
	var rh := stand.size.y / 4.0
	for f in 4:
		var row := Rect2(stand.position.x, stand.position.y + f * rh, stand.size.x, rh)
		_draw_standing_row(row, f, views[f], f == mine)
		_hits.append([row, f])


## The race: a column per side, its held systems a stack of hexagons on one base line (the leader crowned), under
## it the emblem, the count and the trend; yours with a gold base.
func _draw_race(r: Rect2, views: Array, mine: int) -> void:
	# the throne at the top, the goal the columns climb toward: the Emperor's sun crown over a fine dashed line
	var tt := GoodsCard.throne_tex()
	var ts := minf(72.0, r.size.y * 0.16)
	if tt != null:
		var tc := Vector2(r.get_center().x, r.position.y + ts * 0.5)
		_c.draw_texture_rect_region(tt, Rect2(tc - Vector2(ts, ts) * 0.5, Vector2(ts, ts)), Rect2(GoodsCard.THRONE_BIG))
		var ly := r.position.y + ts + 12.0
		var x := r.position.x + r.size.x * 0.06
		while x < r.end.x - r.size.x * 0.06:
			_c.draw_line(Vector2(x, ly), Vector2(minf(x + 14.0, r.end.x - r.size.x * 0.06), ly), Color(Data.EMPEROR_ROW.col, 0.45), 2.0)
			x += 26.0
		r = Rect2(r.position.x, ly + 6.0, r.size.x, r.end.y - ly - 6.0)
	var cw := r.size.x / 4.0
	var base := r.end.y - 170.0
	var lead := 0
	var most := 0
	for f in 4:
		most = maxi(most, int(views[f]["held"]))
		if int(views[f]["held"]) > int(views[lead]["held"]):
			lead = f
	var tie := 0
	for f in 4:
		if int(views[f]["held"]) == most:
			tie += 1
	var rows := maxi(int(ceil(most / 2.0)), 4)
	var pip := clampf((base - r.position.y - 70.0) / (rows * 1.6 + 0.6), 12.0, minf(cw * 0.22, 34.0))
	for f in 4:
		var v: Dictionary = views[f]
		var metal: Color = GoodsCard.SUITS[f]["metal"]
		var deep: Color = GoodsCard.SUITS[f]["deep"]
		var cx := r.position.x + cw * (f + 0.5)
		var held := int(v["held"])
		for k in held: # two to a row
			var row := k / 2
			var odd := held % 2 == 1 and k == held - 1
			var dx := 0.0 if odd else (float(k % 2) - 0.5) * pip * 1.85
			var at := Vector2(cx + dx, base - pip * 1.05 - row * pip * 1.6)
			var hex := _hexagon(at, pip)
			_c.draw_colored_polygon(hex, deep.lerp(metal, 0.3))
			_outline(hex, metal, 2.5)
		if f == lead and held > 0 and tie == 1: # (no crown while two sides are level)
			_crown(Vector2(cx, base - pip * 1.05 - ((held - 1) / 2) * pip * 1.6 - pip * 2.0), pip * 0.9)
		_c.draw_line(Vector2(cx - cw * 0.42, base + 6.0), Vector2(cx + cw * 0.42, base + 6.0),
			GOLD if f == mine else DIM, 6.0 if f == mine else 2.0)
		var ey := base + 62.0
		_emblem(f, Vector2(cx, ey), 76.0)
		_text_c(Vector2(cx - 8.0, ey + 92.0), str(held), 50, metal)
		var t := float(v["trend"])
		if absf(t) > 0.15:
			_chevron(Vector2(cx + 34.0, ey + 74.0), 1 if t > 0 else -1, 11.0, UP if t > 0 else DOWN)
		_hits.append([Rect2(cx - cw * 0.5, r.position.y, cw, r.size.y), f])


## One side's row: its emblem, then the five moons: the step you stand at bright and ringed, those under it dim,
## those above only outlined; a chevron says the row opens.
func _draw_standing_row(r: Rect2, f: int, v: Dictionary, mine: bool) -> void:
	var cy := r.get_center().y
	var band := Rect2(r.position.x, r.position.y + 10.0, r.size.x, r.size.y - 20.0)
	_c.draw_rect(band, Color(GoodsCard.SUITS[f]["deep"], 0.35))
	if mine:
		_c.draw_rect(Rect2(band.position, Vector2(7.0, band.size.y)), GOLD)
	_emblem(f, Vector2(r.position.x + 74.0, cy), minf(92.0, band.size.y - 16.0))
	var x0 := r.position.x + 150.0
	var span := r.size.x - 150.0 - 64.0
	var mr := minf(minf(span / STEPS * 0.34, band.size.y * 0.3), 40.0)
	_moons(Vector2(x0, cy), span, mr, int(v["step"]), f)
	_chevron_right(Vector2(r.end.x - 30.0, cy), 13.0, DIM)


## A side's page: emblem, name and who they are; held then and now; your moons and step; what it gives now and
## next; the last moves; its open orders. Held sideways the moves and orders take the right column.
func _draw_page(r: Rect2, f: int) -> void:
	var v := _view(f)
	var metal: Color = GoodsCard.SUITS[f]["metal"]
	var wide := r.size.x > r.size.y * 1.05
	var col_w := r.size.x if not wide else (r.size.x - 50.0 - 120.0) * 0.5 # (sideways: the keys keep the right edge)
	var lx := r.position.x
	var cx := lx + col_w * 0.5
	var y := r.position.y + 10.0
	var tex := GoodsCard.atlas()
	var es := 190.0 if not wide else 120.0
	if tex != null:
		_c.draw_texture_rect_region(tex, Rect2(Vector2(cx - es * 0.5, y), Vector2(es, es)), Rect2(GoodsCard.emblem_rect(f)))
	y += es + 60.0
	var nm := String(GoodsCard.SUITS[f]["name"])
	_text_c(Vector2(cx, y), nm, Fonts.dsize(66), metal, Fonts.display()) # (the house name)
	if bool(v.get("is_side", false)):
		var nw := Fonts.display().get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, Fonts.dsize(66)).x
		_star(Vector2(cx + nw * 0.5 + 36.0, y - 22.0), 20.0, GOLD)
	y += 12.0
	y += _wrap(Vector2(lx + 40.0, y), col_w - 80.0, String(v.get("line", "")), 36, Color(INK, 0.75))
	if String(v.get("trait", "")) != "":
		y += _wrap(Vector2(lx + 40.0, y + 6.0), col_w - 80.0, String(v["trait"]), 36, metal) + 6.0
	# held now, and at the start in small
	y += 58.0
	var held := "Holds %d" % int(v["held"])
	var hw := Skins.font().get_string_size(held, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
	var st := "started with %d" % int(v.get("held_start", v["held"]))
	var sw := Skins.font().get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	var hx := cx - (hw + 24.0 + sw) * 0.5
	_text(Vector2(hx, y), held, 44, metal)
	_text(Vector2(hx + hw + 24.0, y), st, 30, DIM)
	y += 22.0
	# the moons, large; touch one to see what that step gives
	var step := int(v["step"])
	var shown := step if _peek < 0 else _peek
	var span := col_w - 40.0
	var mr := minf(span / STEPS * 0.36, 56.0)
	var my := y + mr + 14.0
	_moons(Vector2(lx + 20.0, my), span, mr, step, f)
	_moon_hits.clear()
	for k in STEPS:
		var at := Vector2(lx + 20.0 + span * (k + 0.5) / STEPS, my)
		_moon_hits.append([Rect2(at - Vector2(mr + 14.0, mr + 14.0), Vector2(mr + 14.0, mr + 14.0) * 2.0), k])
		if k == shown and _peek >= 0 and k != step:
			_c.draw_arc(at, mr + 9.0, 0.0, TAU, 44, Color(INK, 0.8), 2.5, true)
	y = my + mr + 58.0
	var names: Array = RunState.REP_STEPS if _live() else ["Hostile", "Cold", "Neutral", "Friendly", "Sworn"]
	_text_c(Vector2(cx, y), String(names[shown]), 46, INK if shown == step else Color(INK, 0.6))
	y += 28.0
	var gx := lx
	if wide: # held sideways everything from here takes the right column
		gx = r.position.x + col_w + 50.0
		y = r.position.y + 10.0
	# what the shown step gives, then (on your own step) the next one's, dimmer after a caret
	_rule(gx, y, col_w)
	var gives: Array = v["gives"] if shown == step else _gives_of(shown)
	var faded := shown > step
	for g: Variant in gives:
		y += 54.0
		_c.draw_circle(Vector2(gx + 26.0, y - 14.0), 10.0, Color(metal, 0.5 if faded else 1.0), true, -1.0, true)
		_text(Vector2(gx + 54.0, y), String(g), 40, Color(INK, 0.6) if faded else INK)
	if shown == step:
		for g: Variant in v.get("next_gives", []):
			y += 52.0
			_chevron(Vector2(gx + 26.0, y - 14.0), 1, 10.0, Color(INK, 0.45))
			_text(Vector2(gx + 54.0, y), String(g), 36, Color(INK, 0.45))
	y += 30.0
	var rx := gx
	var ry := y
	# the last moves, newest first (rep_log keeps the latest at 0): up or down, what, the day
	var log: Array = v.get("log", [])
	if not log.is_empty():
		_rule(rx, ry, col_w)
		for m: Dictionary in log.slice(0, 3):
			ry += 52.0
			var d := float(m["delta"])
			_chevron(Vector2(rx + 24.0, ry - 14.0), 1 if d > 0 else -1, 11.0, UP if d > 0 else DOWN)
			_text(Vector2(rx + 54.0, ry), String(m["text"]), 36, INK)
			_text_r(Vector2(rx + col_w - 10.0, ry), str(int(m["day"])), 32, DIM)
		ry += 30.0
	# open orders: the hand asked for, the days left, the prize
	var orders: Array = v.get("orders", [])
	if not orders.is_empty():
		_rule(rx, ry, col_w)
		for o: Dictionary in orders:
			ry += 54.0
			_text(Vector2(rx + 10.0, ry), RunState.demand_text(o), 36, INK)
			_hourglass(Vector2(rx + col_w - 260.0, ry - 13.0), 14.0, DIM)
			_text(Vector2(rx + col_w - 236.0, ry), str(maxi(int(o["by"]) - _day(), 0)), 32, DIM)
			_coin(Vector2(rx + col_w - 156.0, ry - 13.0), 15.0)
			_text(Vector2(rx + col_w - 132.0, ry), str(int(o["prize"])), 36, GOLD)
		ry += 30.0
	# room left at the foot (no history or orders yet): the side's engraved emblem, faint and large
	var room := r.end.y - 130.0 - ry
	if not wide and room > 260.0 and tex != null:
		var s := minf(room - 40.0, col_w * 0.6)
		_c.draw_texture_rect_region(tex, Rect2(Vector2(cx - s * 0.5, ry + (room - s) * 0.5), Vector2(s, s)),
			Rect2(GoodsCard.emblem_rect(f)), Color(1, 1, 1, 0.12))


## What step k gives, by the rules when they are in (RunState.step_gives), else nothing.
func _gives_of(k: int) -> Array:
	return RunState.step_gives(k) if _live() else []


## Text wrapped to width w from `at` (its first line's top); returns the height used.
func _wrap(at: Vector2, w: float, t: String, fs: int, c: Color) -> float:
	if t == "":
		return 0.0
	var font := Skins.font()
	var h := font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, w, fs).y
	var base := at + Vector2(0, font.get_ascent(fs))
	_c.draw_multiline_string_outline(font, base, t, HORIZONTAL_ALIGNMENT_CENTER, w, fs, -1, 6, Color(0, 0, 0, 0.8))
	_c.draw_multiline_string(font, base, t, HORIZONTAL_ALIGNMENT_CENTER, w, fs, -1, c)
	return h


# ---------------------------------------------------------------- pieces

func _moons(left: Vector2, span: float, mr: float, step: int, f: int) -> void:
	for k in STEPS:
		_moon(Vector2(left.x + span * (k + 0.5) / STEPS, left.y), mr, k, k == step, k < step, f)


## A moon for step k (0 new .. 4 full): the lit part in the side's metal; `now` bright and ringed in gold, `past`
## lit dimmer, steps above only outlined. Hostile (the new moon) has a red rim while you are there.
func _moon(at: Vector2, r: float, k: int, now: bool, past: bool, f: int) -> void:
	var metal: Color = GoodsCard.SUITS[f]["metal"]
	var a := 1.0 if now else (0.45 if past else 0.0)
	_c.draw_circle(at, r, Color(0.03, 0.04, 0.06, 0.92), true, -1.0, true)
	if a > 0.0 and k > 0:
		if k == 4:
			_c.draw_circle(at, r, Color(metal, a), true, -1.0, true)
		else:
			var lit := k / 4.0
			var e := (1.0 - 2.0 * lit) * r # the terminator's half-width: + a crescent, - gibbous
			var pts := PackedVector2Array()
			var n := 28
			for j in n + 1: # the lit limb, right half, top to bottom
				var t := -PI * 0.5 + PI * j / n
				pts.append(at + Vector2(cos(t), sin(t)) * r)
			for j in range(1, n): # the terminator back up
				var t := PI * 0.5 - PI * j / n
				pts.append(at + Vector2(cos(t) * e, sin(t) * r))
			_c.draw_colored_polygon(pts, Color(metal, a))
	var rim := Color(DOWN, 0.9) if (k == 0 and now) else Color(metal, 0.85 if now else 0.5)
	_c.draw_arc(at, r, 0.0, TAU, 40, rim, 3.0 if now else 2.0, true)
	if now:
		_c.draw_arc(at, r + 9.0, 0.0, TAU, 44, GOLD, 3.5, true)


func _emblem(f: int, at: Vector2, size_px: float) -> void:
	var tex := GoodsCard.atlas()
	if tex == null:
		return
	_c.draw_texture_rect_region(tex, Rect2(at - Vector2(size_px, size_px) * 0.5, Vector2(size_px, size_px)),
		Rect2(GoodsCard.emblem_small_rect(f)))


func _good_icon(g: int, r: Rect2) -> void:
	var name := String(Data.GOODS[g]["name"]).to_lower()
	if not _goods_tex.has(name):
		var path := "res://assets/ui/goods/%s.png" % name
		_goods_tex[name] = load(path) if ResourceLoader.exists(path) else null
	if _goods_tex[name] != null:
		_c.draw_texture_rect(_goods_tex[name], r, false)
	else:
		_c.draw_rect(r.grow(-8), Color(Data.good_color(g), 0.8))


func _hexagon(at: Vector2, r: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for k in 6:
		p.append(at + Vector2.from_angle(PI / 6.0 + TAU * k / 6.0) * r)
	return p


func _hexagon_mark(at: Vector2, r: float, f: int) -> void:
	var hex := _hexagon(at, r)
	var deep: Color = GoodsCard.SUITS[f]["deep"]
	_c.draw_colored_polygon(hex, deep.lerp(GoodsCard.SUITS[f]["metal"], 0.3))
	_outline(hex, GoodsCard.SUITS[f]["metal"], 2.0)


func _outline(p: PackedVector2Array, c: Color, w: float) -> void:
	var q := p.duplicate()
	q.append(p[0])
	_c.draw_polyline(q, c, w, true)


func _rule(x: float, y: float, w: float) -> void:
	_c.draw_line(Vector2(x, y), Vector2(x + w, y), DIM, 2.0, true)


func _crown(at: Vector2, s: float) -> void:
	var p := PackedVector2Array([at + Vector2(-s, s * 0.5), at + Vector2(-s, -s * 0.4), at + Vector2(-s * 0.5, s * 0.05),
		at + Vector2(0, -s * 0.7), at + Vector2(s * 0.5, s * 0.05), at + Vector2(s, -s * 0.4), at + Vector2(s, s * 0.5)])
	_c.draw_colored_polygon(p, GOLD)


func _star(at: Vector2, s: float, c: Color) -> void:
	var p := PackedVector2Array()
	for k in 10:
		p.append(at + Vector2.from_angle(-PI * 0.5 + TAU * k / 10.0) * (s if k % 2 == 0 else s * 0.45))
	_c.draw_colored_polygon(p, c)


func _coin(at: Vector2, r: float) -> void:
	Icon.draw_coin(_c, at, r) # the coin model; before, a gold disc with a ring


func _hourglass(at: Vector2, s: float, c: Color) -> void:
	_c.draw_colored_polygon(PackedVector2Array([at + Vector2(-s * 0.7, -s), at + Vector2(s * 0.7, -s), at]), Color(c, 0.85))
	_c.draw_colored_polygon(PackedVector2Array([at, at + Vector2(s * 0.7, s), at + Vector2(-s * 0.7, s)]), Color(c, 0.5))
	_c.draw_line(at + Vector2(-s * 0.85, -s), at + Vector2(s * 0.85, -s), c, 4.0)
	_c.draw_line(at + Vector2(-s * 0.85, s), at + Vector2(s * 0.85, s), c, 4.0)


func _chevron(at: Vector2, dir: int, r: float, c: Color) -> void:
	var u := Vector2(0, -r) * float(dir)
	_c.draw_polyline(PackedVector2Array([at - u + Vector2(-r * 1.2, 0), at + u, at - u + Vector2(r * 1.2, 0)]), c,
		maxf(3.5, r * 0.42), true)


func _chevron_right(at: Vector2, r: float, c: Color) -> void:
	_c.draw_polyline(PackedVector2Array([at + Vector2(-r * 0.6, -r), at + Vector2(r * 0.6, 0), at + Vector2(-r * 0.6, r)]), c, 4.0, true)


func _text(at: Vector2, t: String, fs: int, c: Color, f: Font = null) -> void:
	if f == null:
		f = Skins.font()
	_c.draw_string_outline(f, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0, 0, 0.8))
	_c.draw_string(f, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


func _text_r(at: Vector2, t: String, fs: int, c: Color) -> void:
	var w := Skins.font().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(at - Vector2(w, 0), t, fs, c)


func _text_c(at: Vector2, t: String, fs: int, c: Color, f: Font = null) -> void:
	if f == null:
		f = Skins.font()
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(at - Vector2(w * 0.5, 0), t, fs, c, f)


## Standing changes in play (RunState.step_changes, taken and cleared here) go to the flight note row
## (FlightOverlay.push_standing: joined per side, held through a fight), which shows make_note: the side's emblem,
## an up or down caret and the moon of the new step; no pop-up.
func _process(_delta: float) -> void:
	if not _live() or main.hud == null or main.hud.toasts == null:
		return
	var ch: Array = main.run.get("step_changes")
	if ch == null or ch.is_empty():
		return
	for c: Array in ch:
		if main.hud.overlay != null:
			main.hud.overlay.push_standing(int(c[0]), int(c[1]), int(c[2]))
	ch.clear()


func make_note(f: int, old: int, now: int) -> Control:
	var n := Control.new()
	n.custom_minimum_size = Vector2(200, 72)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.draw.connect(func() -> void:
		var cy := n.size.y * 0.5
		var x0 := n.size.x * 0.5 - 96.0
		n.draw_rect(Rect2(x0 - 12.0, 2.0, 216.0, n.size.y - 4.0), Color(GoodsCard.SUITS[f]["deep"], 0.7))
		var tex := GoodsCard.atlas()
		if tex != null:
			n.draw_texture_rect_region(tex, Rect2(Vector2(x0, cy - 30.0), Vector2(60, 60)), Rect2(GoodsCard.emblem_small_rect(f)))
		var up := now > old
		var u := Vector2(0, -12.0 if up else 12.0)
		var at := Vector2(x0 + 96.0, cy)
		n.draw_polyline(PackedVector2Array([at - u + Vector2(-14, 0), at + u, at - u + Vector2(14, 0)]), UP if up else DOWN, 6.0, true)
		var was := _c
		_c = n
		_moon(Vector2(x0 + 162.0, cy), 24.0, now, true, false, f)
		_c = was)
	return n
