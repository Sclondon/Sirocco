class_name SwapView
extends Control
## Trading with a lane trader met in flight (the coordinator's brief, 2026-12-23, on afd3's real trader hands:
## LaneTraders.offer / bid / player_buy / player_sell): in the encounter box's place, the trader's cards above with
## what it asks, your hand below with what it bids, and the deal row between, as on the port's trade screen: deny, the
## value (+ green earns, - red costs), accept. A tap moves a card into the deal (lit); at most `deals_left` cards a
## meeting (the trader's two deals). Cards it won't bid on are dimmed, as are its cards you can't pay for or stow.
## Accept buys then sells, through the trader's own calls, and the trader says its line. Deny with nothing pending
## leaves. Opened by Main.meet_lane_trader's "Trade" choice; the bot keeps the old choices.
## Layout and numbers Claude's picks.

const ON := true # false: Main.meet_lane_trader offers its cards as the encounter box's choices, as before
const CARD_W := 104.0 # a card at full size (3:5)
const ROW_PAD := 18.0
const DEAL_H := 96.0
const MAX_W := 720.0

var main: Main
var trader := -1 # LaneTraders index
var voice := "trader"
var deals_left := 2

var _panel: PanelContainer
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
	if s == null or not is_instance_valid(s) or not s.visible:
		return 1.0
	return s._panel.get_global_rect().position.y / maxf(s.size.y, 1.0)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP # (the flight view under it takes no taps while it is open)
	theme = Skins.theme("desert")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_panel = PanelContainer.new() # (the kit frame, see-through glass, as the encounter box)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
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
	_value.add_theme_font_override("font", GoodsCard.FONT)
	_value.add_theme_font_size_override("font_size", 56)
	_value.add_theme_constant_override("outline_size", 12)
	_value.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_value)
	resized.connect(_lay)
	hide()


func open(i: int, v: String, deals: int) -> void:
	trader = i
	voice = v
	deals_left = maxi(0, 2 - deals)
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
	for j in _tcards.size():
		var g := _tcards[j]
		g.price = int(_offer[j].ask)
		g.price_color = Color(1.0, 0.6, 0.45) if bool(_offer[j].need) else Color(1, 0.96, 0.9)
		g.state = GoodsCard.PENDING if _buy.has(j) else (GoodsCard.SHORT if not _can_add(true, j) and not full else GoodsCard.NORMAL)
		if full and not _buy.has(j):
			g.state = GoodsCard.SHORT
	for k in _hcards.size():
		var g := _hcards[k]
		g.price = int(_bids[k].gold)
		g.price_color = GoodsCard.TEAL if bool(_bids[k].need) else Color(1, 0.96, 0.9)
		g.state = GoodsCard.PENDING if _sell.has(k) else (GoodsCard.SHORT if int(_bids[k].gold) <= 0 or full else GoodsCard.NORMAL)
	var v := net()
	var pending := not _buy.is_empty() or not _sell.is_empty()
	_value.text = ("+%d" % v if v > 0 else str(v)) if pending else ""
	_value.add_theme_color_override("font_color", Color(0.45, 1.0, 0.6) if v > 0 else (Color(1.0, 0.45, 0.35) if v < 0 else Color(1, 0.9, 0.7)))
	_ok.disabled = not pending
	_lay()


# Trader's row, the deal row, your row, bottom up from the console's top; scaled down to fit the room above it.
func _lay() -> void:
	if main == null or not visible:
		return
	var vp := size
	var bottom: float = main.hud.console.top() - 12.0 if main.hud.console != null and main.hud.console.is_visible_in_tree() else vp.y - 12.0
	var room := bottom - 110.0
	var ch := CARD_W * 5.0 / 3.0
	var d := DEAL_H # (the keys keep their full 96: the smallest tap)
	if vp.x > vp.y:
		# held sideways: its cards left, the deal upright in the middle, your hand right, one band
		var w := minf(vp.x - 24.0, 1280.0)
		_k = clampf((room - ROW_PAD * 2.0) / ch, 0.5, 1.0)
		var h := ch * _k + ROW_PAD * 2.0
		h = maxf(h, d * 2.0 + 60.0 + ROW_PAD * 2.0)
		var x0 := (vp.x - w) * 0.5
		var top := bottom - h
		_panel.position = Vector2(x0, top)
		_panel.size = Vector2(w, h)
		var mid := d + 40.0
		var half := (w - mid) * 0.5
		var y := top + (h - ch * _k) * 0.5
		_row(_tcards, x0, half, y, CARD_W * _k, _buy)
		_row(_hcards, x0 + half + mid, half, y, CARD_W * _k, _sell)
		var cx := x0 + half + mid * 0.5
		_deny.position = Vector2(cx - d * 0.5, top + ROW_PAD)
		_ok.position = Vector2(cx - d * 0.5, top + h - ROW_PAD - d)
		_value.position = Vector2(cx - 90.0, top + h * 0.5 - 30.0)
		_value.size = Vector2(180.0, 60.0)
	else:
		var w := minf(vp.x - 24.0, MAX_W - 24.0)
		var need := ROW_PAD * 4.0 + ch * 2.0
		_k = clampf((room - d) / need, 0.5, 1.0)
		var h := need * _k + d
		var x0 := (vp.x - w) * 0.5
		var top := bottom - h
		_panel.position = Vector2(x0, top)
		_panel.size = Vector2(w, h)
		var y := top + ROW_PAD * _k
		_row(_tcards, x0, w, y, CARD_W * _k, _buy)
		y += ch * _k + ROW_PAD * _k
		_deny.position = Vector2(x0 + ROW_PAD, y)
		_ok.position = Vector2(x0 + w - ROW_PAD - d, y)
		_value.position = Vector2(x0 + d + ROW_PAD, y)
		_value.size = Vector2(w - 2.0 * (d + ROW_PAD), d)
		y += d + ROW_PAD * _k
		_row(_hcards, x0, w, y, CARD_W * _k, _sell)
	_deny.size = Vector2(d, d)
	_ok.size = Vector2(d, d)
	_value.add_theme_font_size_override("font_size", 56)


func _row(list: Array[GoodsCard], x0: float, w: float, y: float, cw: float, pend: Array) -> void:
	var n := list.size()
	if n == 0:
		return
	var avail := w - 2.0 * ROW_PAD
	var step := minf(cw + 8.0, (avail - cw) / maxf(n - 1, 1))
	var span := cw + step * (n - 1)
	var x := x0 + (w - span) * 0.5
	for k in n:
		var g := list[k]
		g.size = Vector2(cw, cw * 5.0 / 3.0)
		g.position = Vector2(x + step * k, y - (10.0 * _k if pend.has(k) else 0.0))
		g.covered = step < cw * 0.9 and k < n - 1
		g.z_index = 0


func _on_deny() -> void:
	if not _buy.is_empty() or not _sell.is_empty():
		_buy.clear()
		_sell.clear()
		_refresh()
		return
	close()
	main._talk().open({"bust": "trader", "color": main._voice_color(voice), "name": EncounterLines.name_for(voice, main.rng),
		"who": voice if voice != "trader" else "Free trader", "text": main._say("trader_no", voice),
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
	main._talk().open({"bust": "trader", "color": main._voice_color(voice), "name": EncounterLines.name_for(voice, main.rng),
		"who": voice if voice != "trader" else "Free trader", "text": main._say("trader_deal", voice),
		"choices": [{"text": EncounterLines.choice("done"), "do": main._resume}]})
