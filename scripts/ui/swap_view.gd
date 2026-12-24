class_name SwapView
extends Control
## Trading with a lane trader met in flight (the coordinator's brief, 2026-12-23, on afd3's real trader hands:
## LaneTraders.offer / bid / player_buy / player_sell): in the encounter box's place, the trader's cards above with
## what it asks, your hand below with what it bids, and the deal row between, as on the port's trade screen: deny, the
## value (+ green earns, - red costs), accept. A tap moves a card into the deal (lit); at most `deals_left` cards a
## meeting (the trader's two deals). Cards it won't bid on are dimmed, as are its cards you can't pay for or stow.
## Accept buys then sells, through the trader's own calls, and the trader says its line. Deny with nothing pending
## leaves. Opened by Main.meet_lane_trader's "Trade" choice; the bot keeps the old choices.
## Polish (the coordinator, 2026-12-23): the trader's bust, name and faction emblem top left of its row; cards as
## large as the width allows, overlapping as in the hand tray past what fits side by side; dimmed cards stay readable
## (darkened, not faded), a price you can't pay in red, a dash for a card it won't bid on; darker glass behind the
## cards.
## Since the coordinator's call (2026-12-23: "unusable at that size"): as the trade screen, the game held, the world
## dimmed, the whole screen above the desk the table (the ship may be covered); the tray, deal line and ghosts are the
## trade screen's parts (TradeExchange's sizes and _Line, Kit's frame and well, NearSets).
## Layout and numbers Claude's picks.

const ON := true # false: Main.meet_lane_trader offers its cards as the encounter box's choices, as before
const CARD_W := 104.0 # a card at full size (3:5)
const ROW_PAD := 18.0
const DEAL_H := 96.0
const MAX_W := 720.0
const CARD_MAX := 200.0 # the widest a card gets
var _cw := 0.0 # (upright) the one card width for the view; 0 sideways
const HEAD_H := 72.0 # the trader's bust, name and emblem
const TOP_BAR := 40.0 # room at the top: a phone's status bar or notch, where the notice projector hangs (the top strip, 92, is gone since 2026-12-23)
const GAP := 10.0
const TRAY_K := 0.5 # the kit's frame drawn at half weight, as the trade screen's tray
const TRAY_IN := 22.0 # the tray's inside top and foot
const DIM := Color(0.55, 0.55, 0.6) # a card that can't go into the deal: darker, still readable
const DEAR := Color(1.0, 0.42, 0.35)

var main: Main
var trader := -1 # LaneTraders index
var voice := "trader"
var deals_left := 2

var _tcards: Array[GoodsCard] = []
var _hcards: Array[GoodsCard] = []
var _buy: Array = [] # trader hand indices
var _sell: Array = [] # your hand indices
var _offer: Array = []
var _bids: Array = []
var _value: Label
var _deny: Button
var _ok: Button
var _k := 1.0
var _name := ""
var _dim: ColorRect # the world dimmed under the table
var _frame: Panel # the tray's frame and its glass well
var _well: Panel
var _line_a: Control # the deal line either side of the value (TradeExchange._Line)
var _line_b: Control
var _ghosts: Array = [] # NearSets.Ghost in the tray (slim)
var _draws: Array = []
var _head: _Head
var _plate: ColorRect # the ornate hologram plate behind the trader's name


static func open_for(m: Main, i: int, v: String, deals: int) -> SwapView:
	var s: SwapView = m.get_meta("swap_view") if m.has_meta("swap_view") else null
	if s == null or not is_instance_valid(s):
		s = SwapView.new()
		s.main = m
		m.hud.add_child(s)
		m.set_meta("swap_view", s)
	s.open(i, v, deals)
	return s


static func is_up(m: Main) -> bool:
	var s: SwapView = m.get_meta("swap_view") if m.has_meta("swap_view") else null
	return s != null and is_instance_valid(s) and s.visible


## Where the panel's top is, as a share of the screen's height (for the chase camera, as TalkBox.top_share).
static func top_of(m: Main) -> float:
	var s: SwapView = m.get_meta("swap_view") if m.has_meta("swap_view") else null
	return 1.0 # (the table covers the screen above the desk: the ship may be covered, nothing to lift it over)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP # (the flight view under it takes no taps while it is open)
	theme = Skins.theme("desert")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.02, 0.62)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_frame = Panel.new()
	_well = Panel.new()
	for p: Panel in [_frame, _well]:
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.scale = Vector2(TRAY_K, TRAY_K)
		p.z_index = 90
		add_child(p)
	_frame.add_theme_stylebox_override("panel", Kit.box("frame"))
	_well.add_theme_stylebox_override("panel", Kit.box("inset"))
	_line_a = TradeExchange._Line.new()
	_line_b = TradeExchange._Line.new()
	for ln: Control in [_line_a, _line_b]:
		ln.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(ln)
	# the trader's name plate in the encounter box's ornate hologram frame (holo_screen shape 2), in its colour
	_plate = ColorRect.new()
	_plate.name = "Plate"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = TalkBox.SHADER
	pm.set_shader_parameter("mode", 0.0)
	pm.set_shader_parameter("shape", 2.0)
	pm.set_shader_parameter("arch_w", 0.18)
	pm.set_shader_parameter("glass", 0.78)
	pm.set_shader_parameter("open", 1.0)
	_plate.material = pm
	add_child(_plate)
	_head = _Head.new()
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_head)
	_deny = Icon.button("cross", Vector2(DEAL_H, DEAL_H))
	_deny.theme_type_variation = "RoundButton"
	_deny.pressed.connect(_on_deny)
	add_child(_deny)
	_ok = Button.new()
	_ok.theme_type_variation = "Seal"
	_ok.focus_mode = Control.FOCUS_NONE
	var tick := Icon.make("check", 8.0)
	tick.set_anchors_preset(Control.PRESET_FULL_RECT)
	tick.offset_left = 18
	tick.offset_top = 18
	tick.offset_right = -18
	tick.offset_bottom = -18
	_ok.add_child(tick)
	_ok.pressed.connect(_on_accept)
	add_child(_ok)
	_value = Label.new()
	_value.add_theme_font_override("font", Fonts.display()) # (the deal value: its figures fall back to the text face)
	_value.add_theme_font_size_override("font_size", 56)
	_value.add_theme_constant_override("outline_size", 12)
	_value.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_value)
	resized.connect(_lay)
	get_viewport().size_changed.connect(_lay)
	hide()


func open(i: int, v: String, deals: int) -> void:
	trader = i
	voice = v
	deals_left = maxi(0, 2 - deals)
	_name = EncounterLines.trader_name(voice, trader)
	var side := int((_lt().list[trader] as Dictionary).get("side", -1))
	_head.set_who(main._voice_color(voice), _name, side)
	(_plate.material as ShaderMaterial).set_shader_parameter("col", main._voice_color(voice).lerp(Color(1.0, 0.85, 0.55), 0.35))
	_buy.clear()
	_sell.clear()
	_build()
	show()
	_refresh()
	_lay()


func close() -> void:
	hide()


func _lt() -> LaneTraders:
	return main.run.traders


func _build() -> void:
	var t: Dictionary = _lt().list[trader]
	_offer = _lt().offer(trader)
	_bids.clear()
	for c: int in main.run.hand:
		_bids.append(_lt().bid(trader, c))
	_cards(_tcards, (t.hand as Array).size(), true)
	_cards(_hcards, main.run.hand.size(), false)
	for g: GoodsCard in _tcards + _hcards: # (laid fresh: no easing in from the last meeting's places)
		g.remove_meta("home")
		g.rotation = 0.0
	for j in _tcards.size():
		TradeExchange._face(_tcards[j], int(t.hand[j]))
	for k in _hcards.size():
		TradeExchange._face(_hcards[k], main.run.hand[k])


func _cards(list: Array[GoodsCard], n: int, theirs: bool) -> void:
	while list.size() > n:
		list.pop_back().queue_free()
	while list.size() < n:
		var g := GoodsCard.new()
		g.mouse_filter = Control.MOUSE_FILTER_STOP
		var idx := list.size()
		g.gui_input.connect(_card_input.bind(theirs, idx))
		add_child(g)
		list.append(g)


func _card_input(e: InputEvent, theirs: bool, idx: int) -> void:
	if not (e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	# the card drawn on top where the finger is (overlapped cards: the GUI picks by tree order, the eye by z)
	var at: Vector2 = ((_tcards[idx] if theirs else _hcards[idx]) as Control).get_global_transform() * (e as InputEventMouseButton).position
	var best: GoodsCard = null
	for g: GoodsCard in _tcards + _hcards:
		if g.visible and g.get_global_rect().has_point(at) and (best == null or g.z_index > best.z_index):
			best = g
	if best != null:
		theirs = _tcards.has(best)
		idx = _tcards.find(best) if theirs else _hcards.find(best)
	tap(theirs, idx)


## Moves a card into the deal or back out (for tests too).
func tap(theirs: bool, idx: int) -> void:
	var pend := _buy if theirs else _sell
	if pend.has(idx):
		pend.erase(idx)
	elif _can_add(theirs, idx):
		pend.append(idx)
	_refresh()


func _can_add(theirs: bool, idx: int) -> bool:
	if _buy.size() + _sell.size() >= deals_left:
		return false
	if theirs:
		var cost := int(_offer[idx].ask)
		for j in _buy:
			cost += int(_offer[j].ask)
		var gain := 0
		for k in _sell:
			gain += int(_bids[k].gold)
		return main.run.gold + gain - cost >= 0 and main.run.space() + _sell.size() - _buy.size() > 0
	return int(_bids[idx].gold) > 0


func net() -> int:
	var v := 0
	for k in _sell:
		v += int(_bids[k].gold)
	for j in _buy:
		v -= int(_offer[j].ask)
	return v


func _refresh() -> void:
	var full := _buy.size() + _sell.size() >= deals_left
	var gain := 0
	for k in _sell:
		gain += int(_bids[k].gold)
	var cost := 0
	for j in _buy:
		cost += int(_offer[j].ask)
	for j in _tcards.size():
		var g := _tcards[j]
		g.price = int(_offer[j].ask)
		var dear := not _buy.has(j) and main.run.gold + gain - cost - int(_offer[j].ask) < 0
		g.price_color = DEAR if dear else Color(1, 0.96, 0.9)
		g.state = GoodsCard.PENDING if _buy.has(j) else GoodsCard.NORMAL
		g.modulate = Color.WHITE if (_buy.has(j) or (_can_add(true, j) and not full)) else DIM
	for k in _hcards.size():
		var g := _hcards[k]
		var bid := int(_bids[k].gold)
		g.price = bid
		g.price_text = "-" if bid <= 0 else ""
		g.price_color = GoodsCard.TEAL if bool(_bids[k].need) else Color(1, 0.96, 0.9)
		g.state = GoodsCard.PENDING if _sell.has(k) else GoodsCard.NORMAL
		g.modulate = Color.WHITE if (_sell.has(k) or (bid > 0 and not full)) else DIM
	var v := net()
	var pending := not _buy.is_empty() or not _sell.is_empty()
	_value.text = ("+%d" % v if v > 0 else str(v)) if pending else ""
	_value.add_theme_color_override("font_color", Color(0.45, 1.0, 0.6) if v > 0 else (Color(1.0, 0.45, 0.35) if v < 0 else Color(1, 0.9, 0.7)))
	_ok.disabled = not pending
	_lay()


# The whole screen above the desk is the table, as on the port's trade screen (the coordinator, 2026-12-23: the
# frame under the ship left cards ~35 px wide): the world dimmed, the trader's bust, name and emblem at the top, its
# cards large below (rows as the planet's), the deal row, your hand in a tray sized as the trade screen's. Held
# sideways: the trader and its cards left, the deal upright in the middle, the tray right.
func _lay() -> void:
	if main == null or not visible:
		return
	# scaled so a unit is at least half a pixel (Skins.zoom, as the port: held sideways the HUD's units are ~0.3 px)
	var zk := Skins.zoom(self)
	var full := get_parent_area_size()
	scale = Vector2(zk, zk)
	position = Vector2.ZERO
	if not size.is_equal_approx(full / zk):
		size = full / zk
	var vp := size
	var bottom: float = main.hud.console.top() / zk - 10.0 if main.hud.console != null and main.hud.console.is_visible_in_tree() else vp.y - 10.0
	var top := TOP_BAR / zk + 6.0
	top = maxf(top, 20.0 / maxf(get_global_transform_with_canvas().get_scale().x, 0.01) + 12.0) # (the plate's arch and halo, 20 px, under the screen's top)
	var d := DEAL_H # (the keys keep their full 96: the smallest tap)
	var rows := _rows()
	_dim.position = Vector2.ZERO
	_dim.size = vp # (the desk too: the game holds)
	if vp.x > vp.y:
		_cw = 0.0
		var w := vp.x - 24.0
		var x0 := (vp.x - w) * 0.5
		var mid := d + 60.0
		var half := (w - mid) * 0.5
		_head.position = Vector2(x0, top)
		_head.size = Vector2(half, HEAD_H)
		_head.bust = Rect2(Vector2.ZERO, Vector2(HEAD_H, HEAD_H))
		_head.name_at = Vector2(HEAD_H + 14.0, HEAD_H * 0.5)
		_head.fs = 40
		_head.queue_redraw()
		_grid(rows[0], true, Rect2(x0, top + HEAD_H + 10.0, half, bottom - top - HEAD_H - 10.0), 3)
		var tray := Rect2(x0 + half + mid, top, half, bottom - top)
		_lay_tray(tray, rows[1], 3)
		var cx := x0 + half + mid * 0.5
		var cy := (top + bottom) * 0.5
		_deny.position = Vector2(cx - d * 0.5, top + 20.0)
		_ok.position = Vector2(cx - d * 0.5, bottom - 20.0 - d)
		_value.position = Vector2(cx - mid * 0.5, cy - 40.0)
		_value.size = Vector2(mid, 80.0)
		_line_a.across = false
		_line_b.across = false
		_line_a.position = Vector2(cx - 2.0, top + 20.0 + d + 10.0)
		_line_a.size = Vector2(4.0, maxf(0.0, cy - 50.0 - _line_a.position.y))
		_line_b.position = Vector2(cx - 2.0, cy + 50.0)
		_line_b.size = Vector2(4.0, maxf(0.0, bottom - 30.0 - d - cy - 50.0))
	else:
		var w := minf(vp.x - 16.0, MAX_W)
		var x0 := (vp.x - w) * 0.5
		# the tray first: its cards as the trade screen's (a full hold's places at HAND_STEP apart)
		# one card size for the whole view, as the trade screen's (the user, 2026-12-23: "we should try not to change
		# the card sizes, they should all be the same size"): from the screen alone, the largest at which the trader's
		# row and a full hold (TradeExchange.HAND_MOST at MIN_STEP) fit, one row each; more cards overlap
		var inner := w - TradeExchange.TRAY_PAD * 2.0
		var room := bottom - top - HEAD_H - 12.0 - d - 16.0 - 12.0 - TRAY_IN * 2.0
		var hcw := minf(CARD_MAX, inner / (1.0 + (TradeExchange.HAND_MOST - 1) * TradeExchange.MIN_STEP))
		hcw = minf(hcw, (room - GAP) / 2.0 * 0.6)
		_cw = hcw
		var tray_h := hcw * 5.0 / 3.0 + TRAY_IN * 2.0
		var tray := Rect2(x0, bottom - tray_h, w, tray_h)
		_head.position = Vector2(x0, top)
		_head.size = Vector2(w, HEAD_H)
		_head.bust = Rect2(Vector2(ROW_PAD, 0.0), Vector2(HEAD_H, HEAD_H))
		_head.name_at = Vector2(ROW_PAD + HEAD_H + 14.0, HEAD_H * 0.5)
		_head.fs = 40
		_head.queue_redraw()
		var deal_y := tray.position.y - d - 16.0
		_grid(rows[0], true, Rect2(x0, top + HEAD_H + 12.0, w, deal_y - 12.0 - (top + HEAD_H + 12.0)), 3)
		_lay_tray(tray, rows[1], 1, hcw)
		_deny.position = Vector2(x0 + ROW_PAD, deal_y)
		_ok.position = Vector2(x0 + w - ROW_PAD - d, deal_y)
		_value.position = Vector2(x0 + w * 0.5 - 110.0, deal_y)
		_value.size = Vector2(220.0, d)
		var ly := deal_y + d * 0.5 - 2.0
		_line_a.across = true
		_line_b.across = true
		_line_a.position = Vector2(x0 + ROW_PAD + d + 10.0, ly)
		_line_a.size = Vector2(maxf(0.0, _value.position.x - 10.0 - _line_a.position.x), 4.0)
		_line_b.position = Vector2(_value.position.x + _value.size.x + 10.0, ly)
		_line_b.size = Vector2(maxf(0.0, _ok.position.x - 10.0 - _line_b.position.x), 4.0)
	_lay_plate()
	_deny.size = Vector2(d, d)
	_ok.size = Vector2(d, d)
	_value.add_theme_font_size_override("font_size", 56)
	_line_a.queue_redraw()
	_line_b.queue_redraw()
	_glints()


## The ornate plate behind the trader's bust and name (the want tip's small form: arch 12, notch 12.8, halo 8 px).
func _lay_plate() -> void:
	var pad := 8.0
	var arch := 12.0
	var notch := 12.8
	var z := get_global_transform_with_canvas().get_scale().x
	var r := Rect2(_head.position - Vector2(0.0, 6.0), Vector2(_head.size.x, HEAD_H + 12.0))
	_plate.position = r.position - Vector2(pad, pad + arch) / z
	_plate.size = r.size + Vector2(pad * 2.0, pad * 2.0 + arch) / z
	var m := _plate.material as ShaderMaterial
	m.set_shader_parameter("px", _plate.size * z)
	m.set_shader_parameter("pad", pad)
	m.set_shader_parameter("arch", arch * z)
	m.set_shader_parameter("notch", notch * z)


## The trader's cards (and yours being sold) in rows across r, as large as fit: up to max_rows rows, side by side
## while they fit, overlapping past that (each showing at least 0.62 of a card, as before).
func _grid(list: Array, theirs: bool, r: Rect2, max_rows: int) -> void:
	var n := list.size()
	if theirs:
		# a trader with no cards: one empty card's outline where they would be, so the bare half reads as "none"
		var ew := minf(CARD_MAX, r.size.x / 3.0 - GAP)
		_head.empty = Rect2() if n > 0 or not _sell.is_empty() or _tcards.size() > 0 else \
			Rect2(Vector2(r.position.x + r.size.x * 0.5 - ew * 0.5, r.position.y) - _head.position, Vector2(ew, ew * 5.0 / 3.0))
		_head.queue_redraw()
	if n == 0:
		return
	var best := [0.0, 1]
	if _cw > 0.0: # (upright: the one card size, one row, overlapping past what fits side by side)
		best = [_cw, 1]
	for rows in range(1, mini(max_rows, n) + 1):
		if _cw > 0.0:
			break
		var per := ceili(float(n) / rows)
		var by_w := (r.size.x - 2.0 * ROW_PAD - GAP * (per - 1)) / per
		if by_w < CARD_MAX * 0.75 and per > 1: # (overlap rather than shrink)
			by_w = maxf(by_w, (r.size.x - 2.0 * ROW_PAD) / (1.0 + 0.62 * (per - 1)))
		var by_h := (r.size.y - GAP * (rows - 1)) / rows * 0.6
		var cw := minf(CARD_MAX, minf(by_w, by_h))
		if cw > float(best[0]) * 1.02:
			best = [cw, rows]
	var cw: float = best[0]
	var rows: int = best[1]
	var per := ceili(float(n) / rows)
	var ch := cw * 5.0 / 3.0
	_k = cw / CARD_W
	var y0 := r.position.y + maxf(0.0, (r.size.y - rows * ch - (rows - 1) * GAP) * 0.5)
	for q in n:
		var rw := q / per
		var cnt := mini(per, n - rw * per)
		var kk := q % per
		var step := minf(cw + GAP, (r.size.x - 2.0 * ROW_PAD - cw) / maxf(cnt - 1, 1))
		var x := r.position.x + (r.size.x - (cw + step * (cnt - 1))) * 0.5
		var pend := bool(list[q][1])
		_place(list[q][0], Vector2(x + step * kk, y0 + rw * (ch + GAP) + (12.0 * _k if pend else 0.0)), cw, pend, kk,
			step < cw * 0.9 and kk < cnt - 1, rw * 20 + kk)


## Your hand in its tray: the kit's frame at half weight and its glass well (as the trade screen's), the cards in rows
## (one upright), overlapping as the trade screen's; the slim ghost of a strong set one card short after its fellows.
func _lay_tray(r: Rect2, list: Array, max_rows: int, cw0 := 0.0) -> void:
	_frame.position = r.position
	_frame.size = r.size / TRAY_K
	_well.position = r.position + Vector2(TradeExchange.TRAY_PAD * 0.5, 10.0)
	_well.size = (r.size - Vector2(TradeExchange.TRAY_PAD, 20.0)) / TRAY_K
	var inner := Rect2(r.position + Vector2(TradeExchange.TRAY_PAD, TRAY_IN), r.size - Vector2(TradeExchange.TRAY_PAD * 2.0, TRAY_IN * 2.0))
	# the row as it lies, with the ghosts after their fellows
	var cards: Array = list.map(func(e: Array) -> int: return int(e[2]))
	_draws = NearSets.find(cards, main.run.mods())
	var seq: Array = [] # [entry or null, ghost draw index or -1]
	var at := {}
	for d in _draws.size():
		var last := -1
		for q: int in _draws[d].cards:
			last = maxi(last, q)
		at[last] = (at.get(last, []) as Array) + [d]
	for q in list.size():
		seq.append([list[q], -1])
		for d: int in at.get(q, []):
			seq.append([null, d])
	var n := seq.size()
	for gh: Control in _ghosts:
		gh.visible = false
	if n == 0:
		return
	var rows := 1
	var cw := cw0
	if max_rows > 1 or cw <= 0.0:
		var best := [0.0, 1]
		for rr in range(1, mini(max_rows, n) + 1):
			var per := ceili(float(n) / rr)
			var c := minf(inner.size.x / (1.0 + (per - 1) * TradeExchange.MIN_STEP), (inner.size.y - GAP * (rr - 1)) / rr * 0.6)
			c = minf(c, TradeExchange.CARD_H_MAX * TradeExchange.CARD_W)
			if c > float(best[0]) * 1.02:
				best = [c, rr]
		cw = best[0]
		rows = best[1]
	var per := ceili(float(n) / rows)
	var ch := cw * 5.0 / 3.0
	var y0 := inner.position.y + maxf(0.0, (inner.size.y - rows * ch - (rows - 1) * GAP) * 0.5)
	var gw := TradeExchange.GHOST_SHOW * cw # (a ghost's slot)
	for rw in rows:
		var qs := range(rw * per, mini(n, (rw + 1) * per))
		var cnt := qs.size()
		var ng := 0
		for q: int in qs:
			if int(seq[q][1]) >= 0:
				ng += 1
		var nc := cnt - ng
		var step := minf(cw + GAP, (inner.size.x - cw - ng * gw) / maxf(nc - 1, 1))
		if step < TradeExchange.MIN_STEP * cw:
			step = TradeExchange.MIN_STEP * cw
		var span := cw + step * maxi(nc - 1, 0) + ng * gw
		var x := inner.position.x + (inner.size.x - span) * 0.5
		var y := y0 + rw * (ch + GAP)
		var k := 0
		for j in cnt:
			var e: Array = seq[qs[j]]
			if int(e[1]) >= 0:
				_tray_ghost(int(e[1]), Rect2(Vector2(x + step, y), Vector2(cw, ch)) if k > 0 else Rect2(Vector2(x, y), Vector2(cw, ch)), 100 + rw * 20 + k * 2 + 1)
				x += gw
				continue
			if k > 0:
				x += step
			var last := j == cnt - 1
			var pend := bool(e[0][1])
			_place(e[0][0], Vector2(x, y - (12.0 * _k if pend else 0.0)), cw, pend, k, step < cw * 0.9 and not last and not (j + 1 < cnt and int(seq[qs[j + 1]][1]) >= 0), 100 + rw * 20 + k * 2)
			k += 1


func _tray_ghost(d: int, r: Rect2, z: int) -> void:
	while _ghosts.size() <= d:
		var gh := NearSets.Ghost.new()
		add_child(gh)
		_ghosts.append(gh)
	var gh: NearSets.Ghost = _ghosts[d]
	gh.draw_ = _draws[d]
	gh.slim = true
	gh.strong = false
	gh.shown = TradeExchange.GHOST_SHOW
	gh.position = r.position
	gh.size = r.size
	gh.z_index = z
	gh.visible = true


func _place(g: GoodsCard, home: Vector2, cw: float, pend: bool, k: int, covered: bool, z: int) -> void:
	g.size = Vector2(cw, cw * 5.0 / 3.0)
	g.pivot_offset = g.size * 0.5
	if not g.has_meta("home"):
		g.position = home
	g.set_meta("home", home)
	g.set_meta("tilt", deg_to_rad(-2.5 if k % 2 == 0 else 2.5) if pend else 0.0)
	g.covered = covered
	g.z_index = z


## The trader's cards that would complete a strong set your row is one card short of (NearSets, worked out on the
## tray's row by _lay_tray) get a small glint.
func _glints() -> void:
	var t: Dictionary = _lt().list[trader] if trader >= 0 else {"hand": []}
	for j in _tcards.size():
		var g := _tcards[j]
		var on := not _buy.has(j) and j < (t.hand as Array).size() and NearSets.completes(_draws, int(t.hand[j]))
		var gl: Control = g.get_node_or_null("Glint")
		if on and gl == null:
			gl = NearSets.Glint.new()
			gl.name = "Glint"
			gl.phase = j * 0.37
			g.add_child(gl)
		if gl != null:
			gl.visible = on


## The two rows as they lie while the deal is pending (the user, of the trade screen: "The cards should move to other
## side before you click check"): the trader's row is its cards not bought plus your cards being sold (lit, at its
## end); your row is your cards not sold plus its cards being bought, in the hand's sorted order. [GoodsCard, pending]
## (and the card, in your row).
func _rows() -> Array:
	var t: Dictionary = _lt().list[trader] if trader >= 0 else {"hand": []}
	var top: Array = []
	for j in _tcards.size():
		if not _buy.has(j):
			top.append([_tcards[j], false])
	for k: int in _sell:
		if k < _hcards.size():
			top.append([_hcards[k], true])
	var mine: Array = [] # [card, 0 yours | 1 its, index]
	for k in _hcards.size():
		if not _sell.has(k) and k < main.run.hand.size():
			mine.append([main.run.hand[k], 0, k])
	for j: int in _buy:
		if j < _tcards.size():
			mine.append([int(t.hand[j]), 1, j])
	mine.sort_custom(func(a: Array, b: Array) -> bool:
		if TradeExchange.card_less(int(a[0]), int(b[0]), false):
			return true
		if TradeExchange.card_less(int(b[0]), int(a[0]), false):
			return false
		if int(a[1]) != int(b[1]):
			return int(a[1]) < int(b[1])
		return int(a[2]) < int(b[2]))
	var bot: Array = []
	for e: Array in mine:
		bot.append([_tcards[int(e[2])] if int(e[1]) == 1 else _hcards[int(e[2])], int(e[1]) == 1, int(e[0])])
	return [top, bot]


## Cards ease to where they lie (a tapped card crosses the line, and back).
func _process(delta: float) -> void:
	if not visible:
		return
	var e := 1.0 - exp(-delta * 18.0)
	for g: GoodsCard in _tcards + _hcards:
		if g.has_meta("home"):
			g.position = g.position.lerp(g.get_meta("home"), e)
			g.rotation = lerpf(g.rotation, float(g.get_meta("tilt", 0.0)), e)


func _on_deny() -> void:
	if not _buy.is_empty() or not _sell.is_empty():
		_buy.clear()
		_sell.clear()
		_refresh()
		return
	close()
	main._talk().open({"bust": "trader", "color": main._voice_color(voice), "name": _name,
		"who": voice if voice != "trader" else "Free trader", "mood": main.mood_of(int((_lt().list[trader] as Dictionary).get("side", -1))),
		"text": main._say("trader_no", voice),
		"choices": [{"text": EncounterLines.choice("done"), "do": main._resume}]})


## Takes the deal: buys first (its own cards, highest index first so the rest keep their places), then sells.
func approve() -> bool:
	if _buy.is_empty() and _sell.is_empty():
		return false
	if main.run.gold + net() < 0:
		return false
	var lt := _lt()
	var b := _buy.duplicate()
	b.sort()
	b.reverse()
	for j in b:
		lt.player_buy(trader, int(j))
	var s := _sell.duplicate()
	s.sort()
	s.reverse()
	for k in s:
		lt.player_sell(trader, int(k))
	_buy.clear()
	_sell.clear()
	return true


func _on_accept() -> void:
	if not approve():
		return
	close()
	main._talk().open({"bust": "trader", "color": main._voice_color(voice), "name": _name,
		"who": voice if voice != "trader" else "Free trader", "mood": main.mood_of(int((_lt().list[trader] as Dictionary).get("side", -1))),
		"text": main._say("trader_deal", voice),
		"choices": [{"text": EncounterLines.choice("done"), "do": main._resume}]})

## The trader: a hooded bust in its colour (as the encounter box paints traders), its name, its side's emblem.
class _Head extends Control:
	var col := Color.WHITE
	var who := ""
	var side := -1
	var bust := Rect2() # where the bust is drawn, local
	var name_at := Vector2() # the name's left middle, local
	var fs := 40
	var empty := Rect2() # local: an empty card's outline when the trader holds no cards

	func set_who(c: Color, n: String, s: int) -> void:
		col = c
		who = n
		side = s
		queue_redraw()

	func _draw() -> void:
		if empty.size.x > 0.0:
			_draw_empty(empty)
		draw_set_transform(bust.position)
		_draw_bust(bust.size.x)
		draw_set_transform(Vector2.ZERO)
		var x := name_at.x
		var df := Fonts.display() # (a name)
		var dfs := Fonts.dsize(fs)
		var base := name_at.y + (df.get_ascent(dfs) - df.get_descent(dfs)) * 0.5
		draw_string_outline(df, Vector2(x, base), who, HORIZONTAL_ALIGNMENT_LEFT, -1, dfs, 8, Color(0, 0, 0, 0.7))
		draw_string(df, Vector2(x, base), who, HORIZONTAL_ALIGNMENT_LEFT, -1, dfs, Color(1, 0.9, 0.7))
		if side >= 0 and side < 4:
			var e := fs * 1.25
			var nx := x + df.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, dfs).x + 12.0
			draw_texture_rect_region(GoodsCard.atlas(), Rect2(Vector2(nx, name_at.y - e * 0.5), Vector2(e, e)), GoodsCard.emblem_rect(side))

	func _draw_empty(r: Rect2) -> void:
		var c := Color(1.0, 0.9, 0.7, 0.45)
		var lw := maxf(2.0, r.size.x * 0.02)
		var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position])
		for k in 4: # dashed
			var a := pts[k]
			var b := pts[k + 1]
			var n := maxi(2, int(a.distance_to(b) / (lw * 6.0)))
			for j in n:
				if j % 2 == 0:
					draw_line(a.lerp(b, float(j) / n), a.lerp(b, float(j + 1) / n), c, lw)
		var m := r.get_center()
		var s := r.size.x * 0.18 # an empty set: a ring struck through
		draw_arc(m, s, 0.0, TAU, 32, c, lw * 1.5, true)
		draw_line(m + Vector2(-s, s) * 1.3, m + Vector2(s, -s) * 1.3, c, lw * 1.5, true)

	func _draw_bust(hh: float) -> void:
		var pr := Rect2(Vector2.ZERO, Vector2(hh, hh))
		draw_rect(pr, Color(col * 0.15, 1.0))
		draw_rect(Rect2(pr.position, Vector2(hh, hh * 0.5)), Color(col, 0.35))
		var s := hh / 186.0
		var mid := hh * 0.5
		var sil := Color(0.02, 0.03, 0.04)
		var y0 := hh - 234.0 * s
		var p := func(x: float, y: float) -> Vector2: return Vector2(x, y0 + y * s)
		draw_colored_polygon(PackedVector2Array([p.call(8 * s, 234), p.call(22 * s, 204), p.call(mid - 30 * s, 180),
			p.call(mid + 30 * s, 180), p.call(hh - 22 * s, 204), p.call(hh - 8 * s, 234)]), sil)
		draw_rect(Rect2(p.call(mid - 16 * s, 154), Vector2(32, 34) * s), sil)
		draw_circle(p.call(mid, 112), 50.0 * s, sil)
		draw_arc(p.call(mid, 112), 60.0 * s, PI * 1.05, PI * 1.95, 24, Color(col * 0.4, 1.0), 16.0 * s)
		draw_circle(p.call(mid - 16 * s, 110), 5.0 * s, Color(col, 0.9))
		draw_circle(p.call(mid + 16 * s, 110), 5.0 * s, Color(col, 0.9))
		draw_rect(pr, Color(col, 0.9), false, 3.0)
