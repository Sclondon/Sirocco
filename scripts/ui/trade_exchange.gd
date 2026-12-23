class_name TradeExchange
extends VBoxContainer
## The market page as an exchange (the user, 2026-12-22: "I also want the trading to be more like where one side shows
## the items in your cargo hold and the other shows the shops items and you can drag back and forth and then approve
## the exchange"). Replaces the stall of bays (PortUI's old market and dock, kept but no longer shown).
##
## Since the user's "Can we have the divide of cargo / shop be horizontal instead" and "your cargo is on top, and the
## planets items below, as they should be on top of the planet begind th ui" (2026-12-22): your hold is the upper
## half, over the sky, the shop the lower half, standing on the planet; PortView puts the planet's crest just under
## the deal row (`split_y`). Since 2026-12-23 (the user): no wells round the halves, the cards float over sky and planet
## ("the item cards shouldnt even have the containing box"); tall 3:5 cards ("space tarot cards"; the art is coming,
## all card drawing is in _build_tile and _lit); the shop shows only what the port sells (Data.stock, one to six kinds;
## a good you sell it joins the shop while pending), the hold one row, the shop two (one row, larger, for three or
## fewer); the planet's name on its crest under the deal row. A tap moves one across; an up or down pull picks a good
## up and carries it to the other half (down sells, up buys); a sideways pull scrolls. While carried, the line glows
## and the cards of the half it would land in brighten. Nothing changes hands yet: what is moved shows lit on the
## other half with its count, and the good last moved gets - / + / all on a small bar over its card's foot (no card
## moves). The deal row on the line (the user: "The accept and deny buttons should go here, and then the deal value in
## the middle"): deny, the value (+ green when it earns, - red when it costs), accept, which does the whole exchange
## at once (sales first, so they pay for the buying), never half of it; off while money or space would go below zero
## (the coin or crate on the seal, and the money or hold in PortUI's header, in red: the header previews both). Leaving
## the port drops what is pending.
##
## Held sideways the page is short and wide, so the halves stand side by side (hold left, shop right) with the deal row
## upright between them, and the axes swap: a sideways pull carries, an up-down pull scrolls. Prices are worked out
## over the whole exchange in the order RunState trades (each unit steps the price by RunState.STEP), so splitting an
## exchange gives exactly the same sums. The row layout before this is retired in
## scripts/ui/retired/trade_exchange_rows_v1.gd.txt. Layout, symbols, the amount control and the drag rules are
## Claude's picks.

signal changed # anything pending or traded changed (PortUI refreshes its header)
signal paid(before: int, after: int) # a deal went through: the money before and after (PortUI counts it)
## Places for sound, one per beat of the entrance and the deal: "doors", "line", "lock", "name", "card" (each
## shop card), "berth" (each cargo card), "tabs", "leave", "cross" (a traded card over the line), "land".
signal cue(what: String)

const HOLD_TOP := true # the hold above the shop (the user's call); false swaps them
const DRAG_START := 16.0 # UI units toward the other half before a good is picked up
const TAP := 12.0 # less than this from where the finger came down is a tap
const SCROLL_START := 14.0 # UI units along a half before it scrolls under the finger
const SCROLL_DEAD := 100000 # (the ScrollContainer's own drag is off: the tiles scroll it, so drag and scroll share one rule)
const CARD_W := 0.6 # cards are tall, 3:5 (the user, 2026-12-23: "The item cards need to look more like space tarot
                    # cards"): width a share of height
const CARD_H_MAX := 340.0
const ACROSS := 3 # cards across a half when stacked (the shop: two rows of three, six goods at most)
const GAP := 10.0
const STRIP_H := 112.0 # the deal row: always this tall (stacked), so the halves never jump
const STRIP_W := 130.0 # (side by side: its width, standing upright between the halves)
const NAME_H := 64.0 # the planet's name under the deal row
const KEY := 96.0 # deny and accept (thumb-sized: 52 px on a 390-wide phone)
const AMOUNT_KEY := 88.0 # the amount keys under the deal row
const ENTER_TIME := 1.2 # s: the entrance's length, the one number for its speed (every beat is a share of it)
const LEAVE_TIME := 0.6 # leaving plays it backwards in this
const ENTER_TAB := 0.25 # coming back from another tab
const RISE := 90.0 # UI units a shop card rises from the planet
const CROSS_TIME := 0.45 # s: a traded card flying over the line
const METAL := {"desert": GoodsCard.GOLD, "glass": Color(0.8, 0.9, 1.0), "iron": Color(0.78, 0.8, 0.84)} # the cards' frames by skin

var port: PortUI
var pending: Array[int] = [] # per good: + buying, - selling
var stacked := true # hold above shop (false: side by side, held sideways)

var _cols: Array[Dictionary] = [] # 0 hold, 1 shop: {"panel", "scroll", "list", "box"}
var _rows: Array = [[], []] # [side][good] -> tile dict ("panel" is the tile)
var _split: BoxContainer
var _strip: VBoxContainer
var _strip_row: BoxContainer
var _lines: Array = [] # the deal row's two pieces of line
var _amount: GridContainer
var _amount_pic: TextureRect
var _amount_n: Label
var _place_l: Label
var _strip_all: Button
var _sel := -1 # the good the strip's keys work on (the last one moved)
var _stage: HoloStage
var _pay_icon: Icon
var _pay_l: Label
var _clear_b: Button
var _ok_b: Button
var _ok_icon: Icon
# the finger: which tile it came down on, where, and whether it is carrying a good
var _down_side := -1
var _down_g := -1
var _down_at := Vector2.ZERO
var _finger := Vector2.ZERO
var _carrying := false
var _scrolling := false
var _scroll_from := 0
var _shown: Array = [[], []] # [side] the goods whose tiles are laid out, in order
var _holder: Control
var _u := 1.0 # where the entrance stands: 0 nothing shown, 1 all in
var _u_rate := 0.0 # its speed (+ in, - out, 0 still)
var _u_then := Callable() # run when leaving has played out
var _cued := {}
var _fx: _Fx # sparks and glints over the cards
var _fly: Array = [] # traded cards crossing the line: {card, from (canvas rect), side, g, t, crossed}
var _pay_count: Array = [] # [value, t] while the accepted deal's value counts down on the line
var _bay := Rect2() # where the hold's cards stand when the ship-and-hold scene shows (HoldView.card_rect, canvas units)
var _lift: GoodsCard # the carried good's card, lifted over the finger (its model stands in it); the one at home fades


func _init() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for g in Data.GOODS.size():
		pending.append(0)
	_split = BoxContainer.new()
	_split.vertical = true
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_split)
	for side in 2:
		_build_col(side)
	_build_strip()
	_place_parts()
	_stage = HoloStage.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.top_level = false
	var names: Array = []
	for side in 2:
		for g in Data.GOODS.size():
			names.append(String(Data.GOODS[g]["name"]))
	_stage.set_goods(names, Color(1.0, 0.75, 0.35))
	# the stage floats over the whole page (not in the box's flow)
	_holder = Control.new()
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lift = GoodsCard.new()
	_lift.name = "Lift"
	_lift.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lift.visible = false
	_holder.add_child(_lift) # (under the models: the carried good's model stands in it)
	_holder.add_child(_stage)
	_fx = _Fx.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_holder.add_child(_fx)
	resized.connect(_fit)


func _ready() -> void:
	# (a VBoxContainer lays out its children: the stage goes on the parent page, over this one)
	get_parent().add_child.call_deferred(_holder)


func _label(fs: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", fs)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _ign(c: Control) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _build_col(side: int) -> void:
	# no well round a half (the user, 2026-12-23: "the item cards shouldnt even have the containing box, the item cards
	# should just be on top of the planet"): the cards float over the sky and the planet
	var panel := PanelContainer.new()
	panel.name = "Hold" if side == 0 else "Shop"
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 4)
	panel.add_child(_ign(outer))
	if side == 1:
		# the planet's name on its crest, just under the deal row, like a title for the shop (the user: "The planet
		# name should also be at the top of the planet just below the dividing line"); a soft shade, no box
		_place_l = _label(54, HORIZONTAL_ALIGNMENT_CENTER)
		_place_l.name = "Place"
		_place_l.custom_minimum_size = Vector2(0, NAME_H)
		_place_l.add_theme_constant_override("outline_size", 14)
		_place_l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
		_place_l.add_theme_constant_override("shadow_outline_size", 22)
		_place_l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
		outer.add_child(_place_l)
	var box := BoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(_ign(box))
	var scroll := ScrollContainer.new()
	scroll.scroll_deadzone = SCROLL_DEAD
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(scroll)
	var list := Control.new() # tiles placed by _lay (rows across, more running off sideways)
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(list)
	scroll.resized.connect(_lay.bind(side))
	for g in Data.GOODS.size():
		var r := _build_tile(side, g)
		list.add_child(r["panel"])
		_rows[side].append(r)
	_cols.append({"panel": panel, "scroll": scroll, "list": list, "box": box})


## A good's card: the space tarot card (GoodsCard, the user, 2026-12-23: "The item cards need to look more like space
## tarot cards", then "The cards looks great"), which draws its frame, scene, name, price and badges itself; the
## good's turning model stands in its arch (_process). All card drawing is here and in _lit.
func _build_tile(side: int, g: int) -> Dictionary:
	var card := GoodsCard.new()
	card.name = "%s%d" % ["H" if side == 0 else "S", g]
	card.good = g
	card.visible = false
	card.gui_input.connect(_tile_input.bind(side, g, card))
	return {"panel": card}


func _strip_key(k: String, sz := KEY) -> Button:
	var b := Icon.button(k, Vector2(sz, sz))
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b


## The deal row on the dividing line (the user, 2026-12-23, drawing on it: "The accept and deny buttons should go
## here, and then the deal value in the middle (+ and green if you make money, - and red if its costing you)"): deny
## at one end, accept (the seal) at the other, the deal's value large in a break in the line. Under it the amount
## keys for the good last moved (its picture, - count + and all), in a row of their own so they cover nothing; the
## room is kept while nothing is pending, so nothing jumps. Held sideways it all stands upright between the halves.
## Replaces the totals bar under the page (money and hold after are in PortUI's header).
func _build_strip() -> void:
	_strip = VBoxContainer.new()
	_strip.name = "Strip"
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_theme_constant_override("separation", 4)
	_strip_row = BoxContainer.new()
	_strip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_row.add_theme_constant_override("separation", 10)
	_strip_row.custom_minimum_size = Vector2(0, STRIP_H)
	_strip.add_child(_strip_row)
	_clear_b = Icon.button("cross", Vector2(KEY, KEY))
	_clear_b.name = "Clear"
	_clear_b.theme_type_variation = "RoundButton"
	_clear_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clear_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_clear_b.focus_mode = Control.FOCUS_NONE
	_clear_b.pressed.connect(clear)
	_strip_row.add_child(_clear_b)
	for k in 2:
		# the line, broken either side of the value (it read as a strike-through)
		var line := _Line.new()
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lines.append(line)
		_strip_row.add_child(line)
		if k == 0:
			var mid := HBoxContainer.new()
			mid.alignment = BoxContainer.ALIGNMENT_CENTER
			mid.add_theme_constant_override("separation", 6)
			mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			mid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			_strip_row.add_child(_ign(mid))
			_pay_icon = Icon.make("coin", 52)
			_pay_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			mid.add_child(_pay_icon)
			_pay_l = _label(78)
			_pay_l.name = "Value"
			_pay_l.add_theme_constant_override("outline_size", 14)
			_pay_l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
			mid.add_child(_pay_l)
	_ok_b = Button.new()
	_ok_b.name = "Approve"
	_ok_b.theme_type_variation = "Seal" # the approve seal: teal glass when it can be pressed
	_ok_b.focus_mode = Control.FOCUS_NONE
	_ok_b.custom_minimum_size = Vector2(KEY + 10, KEY + 10)
	_ok_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ok_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ok_icon = Icon.make("check", 52)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(_ok_icon)
	_ok_b.add_child(_ign(c))
	_ok_b.pressed.connect(approve)
	_strip_row.add_child(_ok_b)
	# the amount keys: always this tall, shown only while a good is pending
	_amount = GridContainer.new()
	_amount.name = "Amount"
	_amount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_amount.add_theme_constant_override("h_separation", 8)
	_amount.add_theme_constant_override("v_separation", 8)
	_amount.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_amount.custom_minimum_size = Vector2(0, AMOUNT_KEY)
	_strip.add_child(_amount)
	_amount_pic = TextureRect.new()
	_amount_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_amount_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_amount_pic.custom_minimum_size = Vector2(AMOUNT_KEY, AMOUNT_KEY)
	var minus := _strip_key("minus", AMOUNT_KEY)
	minus.name = "Minus"
	_amount_n = _label(48, HORIZONTAL_ALIGNMENT_CENTER)
	_amount_n.custom_minimum_size = Vector2(80, 0)
	var plus := _strip_key("plus", AMOUNT_KEY)
	plus.name = "Plus"
	_strip_all = _strip_key("all_in", AMOUNT_KEY)
	_strip_all.name = "All"
	for k in [_amount_pic, minus, _amount_n, plus, _strip_all]:
		_amount.add_child(_ign(k) if k is TextureRect or k is Label else k)
	# minus makes the move smaller, plus bigger, all the most it can be (sell all you hold, buy all that fits)
	minus.pressed.connect(func() -> void:
		if _sel >= 0 and pending[_sel] != 0:
			_nudge(_sel, -signi(pending[_sel])))
	plus.pressed.connect(func() -> void:
		if _sel >= 0 and pending[_sel] != 0:
			_nudge(_sel, signi(pending[_sel])))
	_strip_all.pressed.connect(func() -> void:
		if _sel >= 0 and pending[_sel] != 0:
			_all(0 if pending[_sel] > 0 else 1, _sel))


## A thin line along the middle of its rect, across or up and down (the deal row's line, broken by the value).
class _Line extends Control:
	var col := Color(1.0, 0.85, 0.6, 0.75)
	var across := true
	var reveal := 1.0 # how much is drawn, from the end at the value outward (the entrance)
	var from_end := false # drawn from its far end (the piece before the value)

	func _ends() -> Array:
		var a := Vector2(0, size.y * 0.5) if across else Vector2(size.x * 0.5, 0)
		var b := Vector2(size.x, size.y * 0.5) if across else Vector2(size.x * 0.5, size.y)
		return [b, a] if from_end else [a, b]

	func tip_global() -> Vector2:
		var e := _ends()
		return get_global_transform() * (e[0] as Vector2).lerp(e[1], reveal)

	func _draw() -> void:
		if reveal <= 0.0:
			return
		var e := _ends()
		draw_line(e[0], (e[0] as Vector2).lerp(e[1], reveal), col, 3.0, true)


# ---------------------------------------------------------------- layout

## Stacked (hold over shop, the strip between) or side by side (held sideways: hold left, shop right, the strip
## under both), by the page's shape.
func _fit() -> void:
	var want := size.y >= size.x * 0.75
	if want != stacked:
		stacked = want
		_place_parts()
	if stacked:
		_share()


## Stacked, the page's height is shared: one row of cards for the hold, two for the shop (plus the planet's name over
## it), so every card is the same size.
func _share() -> void:
	var room := size.y - STRIP_H - AMOUNT_KEY - 4.0 - NAME_H - 4.0 - get_theme_constant("separation")
	var row := maxf(room / 3.0, 40.0)
	(_cols[0]["panel"] as Control).size_flags_stretch_ratio = row
	(_cols[1]["panel"] as Control).size_flags_stretch_ratio = row * 2.0 + NAME_H + 4.0


func _place_parts() -> void:
	for c in [_cols[0]["panel"], _cols[1]["panel"], _strip]:
		if c.get_parent() != null:
			c.get_parent().remove_child(c)
	var first: int = 0 if HOLD_TOP else 1
	_split.vertical = stacked
	_split.add_theme_constant_override("separation", 0)
	_split.add_child(_cols[first]["panel"])
	_split.add_child(_strip)
	_split.add_child(_cols[1 - first]["panel"])
	# the deal row across the line, or upright between the halves held sideways
	_strip_row.vertical = not stacked
	_strip_row.custom_minimum_size = Vector2(0, STRIP_H) if stacked else Vector2(STRIP_W, 0)
	_strip.alignment = BoxContainer.ALIGNMENT_BEGIN if stacked else BoxContainer.ALIGNMENT_CENTER
	_amount.columns = 5 if stacked else 1
	_amount.custom_minimum_size = Vector2(0, AMOUNT_KEY) if stacked else Vector2(STRIP_W, 0)
	_amount.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_amount_pic.visible = stacked
	for ln in _lines:
		(ln as _Line).across = stacked
		(ln as Control).queue_redraw()
	for side in 2:
		var d: Dictionary = _cols[side]
		(d["box"] as BoxContainer).vertical = not stacked
		(d["panel"] as Control).size_flags_stretch_ratio = 1.0 # (stacked: _share sets them by rows)
		var sc := d["scroll"] as ScrollContainer
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if stacked else ScrollContainer.SCROLL_MODE_DISABLED
		sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if stacked else ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_lay(side)


## Lays out a half's cards, all 3:5. Stacked: the hold one row, the shop two (one, larger, for three or fewer),
## ACROSS to a row, centred, more running off sideways (scrolled, the next card peeking in). Side by side: as many across as fit, rows running down.
func _lay(side: int) -> void:
	var d: Dictionary = _cols[side]
	var sc := d["scroll"] as ScrollContainer
	var list := d["list"] as Control
	var w := sc.size.x
	var h := sc.size.y
	if w < 10.0 or h < 10.0:
		return
	var goods: Array = _shown[side]
	var n := goods.size()
	var th: float
	var tw: float
	var per_row: int
	var rows: int
	if stacked:
		rows = 1 if side == 0 or n <= ACROSS else 2 # (the hold one row; the shop two, one when it sells three or fewer)
		th = minf((h - GAP * (rows - 1)) / rows, CARD_H_MAX)
		tw = th * CARD_W
		if tw * ACROSS + GAP * (ACROSS - 1) > w: # (narrow: the width decides)
			tw = (w - GAP * (ACROSS - 1)) / ACROSS
			th = tw / CARD_W
		per_row = maxi(ACROSS, ceili(float(n) / rows))
	else:
		var across := 2
		tw = (w - GAP * (across - 1)) / across
		th = tw / CARD_W
		per_row = across
		rows = ceili(float(n) / per_row)
	# hung under the ship's rail (HoldView): its card row and card size, centred along it, scrolling past it
	var room := Rect2(0, 0, w, h)
	if side == 0 and stacked and _bay.has_area():
		var inv := sc.get_global_transform_with_canvas().affine_inverse()
		var b := Rect2(inv * _bay.position, inv.basis_xform(_bay.size))
		if b.size.y > 40.0 and b.size.x > 40.0:
			room = b
			th = b.size.y
			tw = th * CARD_W
	var y0 := room.get_center().y - th * 0.5 if room.size.y < h or room.position.y != 0.0 else 0.0
	var row_w := mini(n, per_row) * (tw + GAP) - GAP
	for g in Data.GOODS.size():
		(_rows[side][g]["panel"] as Control).visible = false
	for k in n:
		var t := _rows[side][goods[k]]["panel"] as Control
		t.visible = true
		# each row centred on its own count when it fits (two under three, one under three)
		var in_row := mini(per_row, n - (k / per_row) * per_row)
		var x0 := maxf(0.0, room.position.x + (room.size.x - (in_row * (tw + GAP) - GAP)) * 0.5)
		t.position = Vector2(x0 + (k % per_row) * (tw + GAP), y0 + (k / per_row) * (th + GAP))
		t.set_meta("home", t.position)
		t.set_meta("order", k)
		t.size = Vector2(tw, th)
	if n == 0:
		list.custom_minimum_size = Vector2.ZERO
	else:
		# only the scrolled way asks for room (the other way the cards were fitted to the half: asking for it too would
		# make the half claim its whole content's height from the box and squeeze the other half)
		list.custom_minimum_size = Vector2(maxf(row_w, 0.0), 0.0) if stacked \
				else Vector2(0.0, ceili(float(n) / per_row) * (th + GAP) - GAP)


## The hold half's view (for HoldView's area: the header plus this).
func hold_area() -> Control:
	return _cols[0]["scroll"] as Control


## The row under the ship's rail to hang the cargo cards in (HoldView.card_rect, canvas units; its height is a
## card's), or an empty rect for the plain row.
## The hold's visible cards' centres across (canvas units), for the ship's clamps (HoldView.set_hangers).
func hanger_xs() -> PackedFloat32Array:
	var xs := PackedFloat32Array()
	var clip := _canvas_of(_cols[0]["scroll"] as Control)
	for g in Data.GOODS.size():
		var c := _rows[0][g]["panel"] as Control
		if c.visible and c.modulate.a > 0.5:
			var r := _canvas_of(c)
			if clip.grow(4.0).has_point(r.get_center()):
				xs.append(r.get_center().x)
	return xs


func _canvas_of(c: Control) -> Rect2:
	var t := c.get_global_transform_with_canvas()
	return Rect2(t * Vector2.ZERO, t.basis_xform(c.size))


func set_bay(r: Rect2) -> void:
	if r.is_equal_approx(_bay):
		return
	_bay = r
	_lay(0)


## Where the line between hold and shop is on the screen (canvas pixels), for PortView's horizon; -1 when not shown.
func split_y() -> float:
	if not is_visible_in_tree() or not stacked:
		return -1.0
	return _strip.get_global_rect().end.y


# ---------------------------------------------------------------- the exchange

func _run() -> RunState:
	return port.main.run


## The whole exchange's sums (RunState.quote_deal: the rules live there).
func quote() -> Dictionary:
	return _run().quote_deal(port.planet, pending)


## Does the whole exchange, or nothing (RunState.trade_deal).
func approve() -> bool:
	var gold0 := _run().gold
	var moving: Array = [] # [from side, good, its card's rect] for the payoff
	for g in pending.size():
		if pending[g] != 0:
			var from := 1 if pending[g] > 0 else 0
			var c := _rows[from][g]["panel"] as Control
			if c.is_visible_in_tree():
				moving.append([from, g, _canvas(c)])
	if not _run().trade_deal(port.planet, pending):
		return false
	clear()
	for m in moving:
		_launch_flyer(m[0], m[1], m[2])
	paid.emit(gold0, _run().gold)
	_pay_count = [gold0 - _run().gold, 0.0] # (the deal's value counts to nothing on the line as the cards cross)
	return true


func clear() -> void:
	for g in pending.size():
		pending[g] = 0
	_carrying = false
	_down_side = -1
	_sel = -1
	changed.emit()
	refresh()


## Moves one of good g across from `side` (0 hold -> shop: sell one or take back a bought one; 1 shop -> hold).
func move(side: int, g: int) -> bool:
	var run := _run()
	if side == 0:
		if run.cargo[g] + pending[g] <= 0:
			return false
		pending[g] -= 1
	else:
		if pending[g] >= 0 and not Data.sells(port.planet, g): # (it buys anything, sells only its stock)
			return false
		pending[g] += 1
		if pending[g] > 0 and not _fits():
			pending[g] -= 1 # (no more than money and space allow, counting what the deal sells)
			return false
	_sel = g
	changed.emit()
	refresh()
	return true


func _nudge(g: int, d: int) -> void:
	var run := _run()
	var n := pending[g] + d
	if n < -run.cargo[g] or (n > 0 and not Data.sells(port.planet, g)):
		return
	var was := pending[g]
	pending[g] = n
	if n > was and n > 0 and not _fits():
		pending[g] = was # (plus stops where neither money nor space allows another)
		return
	_sel = g
	changed.emit()
	refresh()


## The most of good g: side 1 (the shop's stack) sells all you hold of it; side 0 (the hold's) buys as many as money
## and space allow.
func _all(side: int, g: int) -> void:
	var run := _run()
	if side == 1:
		pending[g] = -run.cargo[g]
	else:
		pending[g] = maxi(pending[g], 0)
		for k in (400 if Data.sells(port.planet, g) else 0):
			pending[g] += 1
			var q := quote()
			if not q["gold_ok"] or not q["space_ok"]:
				pending[g] -= 1
				break
	_sel = g
	changed.emit()
	refresh()


## Whether the deal as it stands is affordable and fits.
func _fits() -> bool:
	var q := quote()
	return q["gold_ok"] and q["space_ok"]


# ---------------------------------------------------------------- the finger

func _tile_input(e: InputEvent, side: int, g: int, panel: Control) -> void:
	var local: Vector2 = e.position if "position" in e else Vector2.ZERO
	var at: Vector2 = panel.get_global_transform() * local
	var sc := _cols[side]["scroll"] as ScrollContainer
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down_side = side
			_down_g = g
			_down_at = at
			_finger = at
			_carrying = false
			_scrolling = false
			_scroll_from = sc.scroll_horizontal if stacked else sc.scroll_vertical
		elif _down_side == side and _down_g == g and not _carrying: # (a carried good is dropped in _input)
			if not _scrolling and at.distance_to(_down_at) < TAP * _ui_px():
				move(side, g)
			_carrying = false
			_down_side = -1
			refresh()
	elif e is InputEventMouseMotion and _down_side == side and _down_g == g:
		_finger = at
		var d: Vector2 = (at - _down_at) / _ui_px()
		# toward: toward the other half; along: along this half (scrolling)
		var toward := absf(d.y) if stacked else absf(d.x)
		var along := absf(d.x) if stacked else absf(d.y)
		if not _carrying and not _scrolling:
			if toward > DRAG_START and toward >= along * 0.8:
				_carrying = true # a pull toward the other half picks the good up
				refresh() # (its card shows lifted)
			elif along > SCROLL_START and along > toward * 1.25:
				_scrolling = true # a pull along the half scrolls it
		if _scrolling:
			if stacked:
				sc.scroll_horizontal = _scroll_from - roundi(d.x)
			else:
				sc.scroll_vertical = _scroll_from - roundi(d.y)
		panel.accept_event()


## Canvas pixels per UI unit (the port's body is scaled on small screens).
func _ui_px() -> float:
	return get_global_transform().get_scale().x


func _input(e: InputEvent) -> void:
	if (_u_rate != 0.0 or not _fly.is_empty()) and is_visible_in_tree() and (e is InputEventMouseButton or e is InputEventScreenTouch) and e.is_pressed():
		if _u_rate < 0.0:
			get_viewport().set_input_as_handled() # (leaving: nothing more to press)
			return
		finish() # a tap or drag during the entrance ends it at once and counts as the press it is
	# a carried good keeps following the finger even outside its own tile
	if _carrying and e is InputEventMouseMotion:
		_finger = (e as InputEventMouseMotion).position
	elif _carrying and e is InputEventMouseButton and not e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var at: Vector2 = (e as InputEventMouseButton).position
		if _over(1 - _down_side, at):
			move(_down_side, _down_g)
		_carrying = false
		_down_side = -1
		refresh()


## Whether a finger at `at` is over half `side` (stacked: anywhere past the strip's middle on that half's side).
func _over(side: int, at: Vector2) -> bool:
	if not stacked:
		return (_cols[side]["panel"] as Control).get_global_rect().has_point(at)
	var line := _strip.get_global_rect().get_center().y
	var top := side == (0 if HOLD_TOP else 1)
	return (at.y < line) if top else (at.y > line)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_carrying = false
		_down_side = -1
		if _holder != null:
			_holder.visible = false
	elif what == NOTIFICATION_VISIBILITY_CHANGED and _holder != null:
		_holder.visible = true


# ---------------------------------------------------------------- showing it

func refresh() -> void:
	if port == null or port.main == null or port.planet < 0:
		return
	var run := _run()
	var pal := Skins.pal(port.skin)
	var shown: Array = [[], []]
	for g in Data.GOODS.size():
		pending[g] = maxi(pending[g], -run.cargo[g]) # (the tank may have taken hold spice meanwhile)
		var p := pending[g]
		# hold: what you keep of it, and what is coming in (lit, its count on the corner)
		var h: Dictionary = _rows[0][g]
		var keep := run.cargo[g] + mini(p, 0)
		if keep > 0 or p > 0:
			shown[0].append(g)
		(h["panel"] as GoodsCard).count = keep
		var sell := port.sell_price(g)
		(h["panel"] as GoodsCard).price = sell
		(h["panel"] as GoodsCard).price_color = (pal["cheap"] if sell > run.avg_paid(g) else pal["dear"]) if run.cargo[g] > 0 else Color(1, 0.96, 0.9, 0.8)
		_lit(h, p > 0, p, pal)
		# shop: what it sells (Data.stock, six kinds at most) and what you are selling it (lit); it buys anything
		var s: Dictionary = _rows[1][g]
		if Data.sells(port.planet, g) or p < 0:
			shown[1].append(g)
		var buy := run.price(port.planet, g)
		(s["panel"] as GoodsCard).price = buy
		var ratio := float(buy) / Data.good_base(g)
		(s["panel"] as GoodsCard).price_color = pal["cheap"] if ratio < 0.8 else (pal["dear"] if ratio > 1.3 else Color(1, 0.96, 0.9))
		(s["panel"] as GoodsCard).count = 0
		_lit(s, p < 0, -p, pal)
	for side in 2:
		if shown[side] != _shown[side]:
			_shown[side] = shown[side]
			_lay(side)
	_place_l.text = port.place_name()
	_refresh_amount()
	var q := quote()
	var pay: int = q["pay"]
	# the deal's value: + and green when it earns, - and red when it costs, nothing when nothing is pending
	_pay_l.text = ("-%d" % pay) if pay > 0 else (("+%d" % -pay) if pay < 0 else ("0" if q["any"] else ""))
	_pay_l.modulate = pal["dear"] if pay > 0 else (pal["cheap"] if pay < 0 else pal["text"])
	_pay_icon.visible = q["any"]
	_ok_b.disabled = not (q["any"] and q["gold_ok"] and q["space_ok"])
	_clear_b.disabled = not q["any"]
	if not q["gold_ok"]:
		_ok_icon.set_kind("coin", pal["dear"])
	elif not q["space_ok"]:
		_ok_icon.set_kind("crate", pal["dear"])
	elif _ok_b.disabled:
		_ok_icon.set_kind("check", pal["dim"])
	else:
		_ok_icon.set_kind("check", pal["buy_text"])


## The amount keys follow the good last moved (on the half it is moving to); hidden when nothing is pending.
func _refresh_amount() -> void:
	if _sel < 0 or pending[_sel] == 0:
		_sel = -1
		for g in pending.size():
			if pending[g] != 0:
				_sel = g
	for c in _amount.get_children():
		(c as CanvasItem).modulate.a = 1.0 if _sel >= 0 else 0.0 # (the row keeps its room)
		if c is BaseButton:
			(c as BaseButton).disabled = _sel < 0
	if _sel < 0:
		return
	_amount_n.text = str(absi(pending[_sel]))
	_amount_pic.texture = _good_icon(_sel)
	var toward_first := (pending[_sel] > 0) == HOLD_TOP
	for c in _strip_all.get_children():
		if c is Icon:
			(c as Icon).set_kind("all_in" if toward_first else "all_out", Icon.AMBER)


## The good's front-on picture (the galactic market's, baked from its model), for the amount row.
func _good_icon(g: int) -> Texture2D:
	var path := "res://assets/ui/goods/%s.png" % String(Data.GOODS[g]["name"]).to_lower()
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _lit(r: Dictionary, on: bool, n: int, _pal: Dictionary) -> void:
	var card := r["panel"] as GoodsCard
	card.moved = n if on else 0
	card.metal = METAL.get(port.skin, GoodsCard.GOLD)
	var carried: bool = _carrying and card == (_rows[_down_side][_down_g]["panel"] if _down_side >= 0 else null)
	card.self_modulate.a = 0.3 if carried else 1.0 # (the lifted copy rides the finger)
	if carried:
		card.state = GoodsCard.NORMAL
	else:
		card.state = GoodsCard.PENDING if on else GoodsCard.NORMAL


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _stage == null:
		return
	_step_entrance(delta)
	_step_flyers(delta)
	if not _pay_count.is_empty():
		_pay_count[1] = float(_pay_count[1]) + delta / (CROSS_TIME + 0.25)
		var t := clampf(_pay_count[1], 0.0, 1.0)
		var v := roundi(float(_pay_count[0]) * (1.0 - t) * (1.0 - t))
		var any := pending.any(func(n: int) -> bool: return n != 0)
		if any or t >= 1.0:
			_pay_count.clear()
			refresh()
		else:
			var pal := Skins.pal(port.skin)
			_pay_l.text = ("-%d" % v) if v > 0 else (("+%d" % -v) if v < 0 else "0")
			_pay_l.modulate = pal["dear"] if _pay_count[0] > 0 else pal["cheap"]
			_pay_l.modulate.a = 1.0 - t * t
			_pay_icon.visible = true
	var inv := _stage.get_global_transform().affine_inverse()
	for side in 2:
		var clip := (_cols[side]["scroll"] as Control).get_global_rect()
		for g in Data.GOODS.size():
			var i := side * Data.GOODS.size() + g
			var r: Dictionary = _rows[side][g]
			var card := r["panel"] as GoodsCard
			var win := card.window_rect() # (card-local units)
			if _carrying and side == _down_side and g == _down_g:
				# the whole card rides above the finger, its model in it; the one at home waits, faded
				_carry_card(card, delta)
				var lx := _lift.get_global_transform()
				var ls: Array = _lift.model_spot(g)
				_stage.place(i, inv * (lx * (ls[0] as Vector2)), float(ls[1]) * lx.get_scale().y / _ui_px())
				continue
			var fl := _flyer(side, g)
			if fl != null: # a traded card in flight carries its model
				var fx := fl.get_global_transform()
				var fs: Array = fl.model_spot(g)
				_stage.place(i, inv * (fx * (fs[0] as Vector2)), float(fs[1]) * fx.get_scale().y / _ui_px())
				continue
			# the model stands in the card's arch where the card says, fitted by its size (GoodsCard.model_spot)
			var xf := card.get_global_transform()
			var spot: Array = card.model_spot(g)
			var at: Vector2 = xf * (spot[0] as Vector2)
			var on := card.is_visible_in_tree() and clip.size.x > 8.0 and clip.size.y > 8.0 and clip.grow(-4).has_point(at)
			_stage.place(i, inv * at, float(spot[1]) * xf.get_scale().y / _ui_px() * _holo_k(card) if on else 0.0)
	if not _carrying and _lift.visible:
		_lift.visible = false
	_stage.pick(_down_side * Data.GOODS.size() + _down_g if _carrying else -1)
	# where a carried good would land: the line glows and the cards of that half brighten (no box round the half)
	var glow: Color = Skins.pal(port.skin)["glow"]
	var target := 1 - _down_side if _carrying else -1
	var over := target >= 0 and _over(target, _finger)
	for side in 2:
		var want := Color.WHITE
		if side == target:
			want = Color(1.35, 1.3, 1.2) if over else Color(1.12, 1.1, 1.06)
		for g in Data.GOODS.size():
			var t := _rows[side][g]["panel"] as Control
			if t.visible:
				var a := t.modulate.a # (the entrance and the payoff own the fade)
				t.modulate = t.modulate.lerp(want, minf(1.0, delta * 14.0))
				t.modulate.a = a
	var line_want := Color(glow.r * 1.6, glow.g * 1.6, glow.b * 1.6) if over else (Color(1.2, 1.15, 1.0) if _carrying else Color.WHITE)
	for ln in _lines:
		(ln as Control).modulate = (ln as Control).modulate.lerp(line_want, minf(1.0, delta * 14.0))


## Lays the lifted card over the finger: the home card's size, a little bigger, tilted, its foot just above the finger.
func _carry_card(home: GoodsCard, delta: float) -> void:
	var k := _ui_px()
	var hx := _holder.get_global_transform()
	var unit := hx.get_scale().y # (holder units to pixels)
	var sz := home.size * home.get_global_transform().get_scale().y / unit
	if not _lift.visible:
		_lift.visible = true
		_lift.rotation = 0.0
		_lift.scale = Vector2.ONE
		_lift.global_position = home.global_position
	_lift.good = home.good
	_lift.metal = home.metal
	_lift.price = home.price
	_lift.price_color = home.price_color
	_lift.count = home.count
	_lift.moved = home.moved
	_lift.state = GoodsCard.PENDING
	_lift.size = sz
	_lift.pivot_offset = sz * 0.5
	var want := hx.affine_inverse() * (_finger - Vector2(0, 40.0 * k)) - Vector2(sz.x * 0.5, sz.y)
	# kept on the page (the models are drawn only there): over the hold it stands beside the finger's top
	want.x = clampf(want.x, 6.0, maxf(6.0, _holder.size.x - sz.x - 6.0))
	want.y = clampf(want.y, sz.y * 0.06, maxf(0.0, _holder.size.y - sz.y))
	var t := minf(1.0, delta * 22.0)
	_lift.position = _lift.position.lerp(want, t)
	_lift.rotation = lerpf(_lift.rotation, deg_to_rad(-5.0), t)
	_lift.scale = _lift.scale.lerp(Vector2.ONE * 1.08, t)
	_lift.queue_redraw()


func set_glow(c: Color) -> void:
	_stage.set_glow(c)



# ---------------------------------------------------------------- the entrance and the deal's payoff
# Movement, scaling, fading and the glow sprite only (no layout work, no new shader). Beats, as shares of ENTER_TIME:
# the ship and its doors (PortUI, 0-0.4), the deal line drawing out from the middle with a glint (0.15-0.45), deny and
# accept locking in at its ends (0.42-0.58), the name (0.4-0.6), the cargo cards sliding out of the hold into their
# berths (from 0.3, 0.04 apart), the shop's cards rising from the planet (from 0.45, 0.05 = 60 ms apart) turning to
# face with an overshoot, dust in the world's colour, the engraving lit and the model flickering in, the tabs (PortUI,
# 0.8-1).

## Plays the entrance in over `len` seconds (from nothing).
func enter(len := ENTER_TIME) -> void:
	_u = 0.0
	_u_rate = 1.0 / maxf(len, 0.01)
	_u_then = Callable()
	_cued.clear()
	_anim()


## Plays it backwards over `len`, then calls then.
func leave(then: Callable, len := LEAVE_TIME) -> void:
	_u_rate = -1.0 / maxf(len, 0.01)
	_u_then = then
	_cued.clear()
	_cue("leave")


## Ends the entrance and any traded cards in flight at once.
func finish() -> void:
	if _u_rate > 0.0:
		_u = 1.0
		_u_rate = 0.0
		_anim()
	for f in _fly:
		(f["card"] as Control).queue_free()
		var c := _rows[f["side"]][f["g"]]["panel"] as GoodsCard
		c.modulate.a = 1.0
	_fly.clear()


func entering() -> bool:
	return _u_rate != 0.0


## How far beat [a, b] (shares of the entrance) has come, 0 to 1.
func phase(a: float, b: float) -> float:
	return clampf((_u - a) / maxf(b - a, 0.001), 0.0, 1.0)


func _cue(what: String, once := "") -> void:
	var key := once if once != "" else what
	if _cued.has(key):
		return
	_cued[key] = true
	cue.emit(what)


static func _out(e: float) -> float: # ease out
	return 1.0 - pow(1.0 - e, 3.0)


static func _back(e: float) -> float: # ease out past the end and back (the overshoot)
	var c := 1.9
	return 1.0 + (c + 1.0) * pow(e - 1.0, 3.0) + c * pow(e - 1.0, 2.0)


## The shop card's beat by its place in the rows; the cargo's by its place along the hold.
func _card_beat(side: int, card: Control) -> Vector2:
	var k := int(card.get_meta("order", 0))
	if side == 1:
		return Vector2(0.45 + 0.05 * k, 0.45 + 0.05 * k + 0.28)
	var a := 0.3 + 0.04 * mini(k, 6)
	return Vector2(a, a + 0.25)


## The hologram's size while its card comes in: a short flicker, then whole.
func _holo_k(card: Control) -> float:
	if _u >= 1.0:
		return 1.0
	var side := 1 if card.get_parent() == _cols[1]["list"] else 0
	var b := _card_beat(side, card)
	var e := phase(b.x, b.y)
	if e <= 0.0:
		return 0.0
	if e < 0.6:
		return 0.0 if int(Time.get_ticks_msec() / 45) % 3 == 0 else e / 0.6
	return 1.0


func _step_entrance(delta: float) -> void:
	if _u_rate == 0.0:
		return
	_u = clampf(_u + _u_rate * delta, 0.0, 1.0)
	var done := (_u_rate > 0.0 and _u >= 1.0) or (_u_rate < 0.0 and _u <= 0.0)
	_anim()
	if done:
		_u_rate = 0.0
		if _u_then.is_valid():
			var t := _u_then
			_u_then = Callable()
			t.call()


## Sets every part where the entrance stands (_u). At 1 everything is at home, as laid out.
func _anim() -> void:
	var dust: Color = Skins.pal(port.skin)["glow"] if port != null and port.skin != "" else Color(1.0, 0.8, 0.5)
	if port != null and port.planet >= 0:
		var look := Data.planet_look(port.planet)
		dust = (look.get("dot", look.get("chart", dust)) as Color).lerp(Color.WHITE, 0.3)
	# the line, out from the middle, then the keys at its ends
	var lr := phase(0.15, 0.45)
	for ln in _lines:
		(ln as _Line).reveal = lr
		(ln as _Line).from_end = ln == _lines[0]
		(ln as Control).queue_redraw()
	if lr > 0.0 and _u_rate > 0.0:
		_cue("line")
	_pay_l.get_parent().modulate.a = lr
	var kk := phase(0.42, 0.58)
	for b in [_clear_b, _ok_b]:
		var bc := b as Control
		bc.pivot_offset = bc.size * 0.5
		bc.scale = Vector2.ONE * maxf(0.001, _back(kk))
		bc.modulate.a = minf(1.0, kk * 3.0)
	if kk > 0.0 and _u_rate > 0.0:
		_cue("lock")
	_amount.modulate.a = kk
	var nk := phase(0.4, 0.6)
	_place_l.modulate.a = nk
	if nk > 0.0 and _u_rate > 0.0:
		_cue("name")
	# the cards
	for side in 2:
		for g in Data.GOODS.size():
			var c := _rows[side][g]["panel"] as GoodsCard
			if not c.visible or not c.has_meta("home"):
				continue
			var home: Vector2 = c.get_meta("home")
			var b := _card_beat(side, c)
			var e := phase(b.x, b.y)
			c.pivot_offset = c.size * 0.5
			if _u >= 1.0:
				c.position = home
				c.scale = Vector2.ONE
				c.rotation = 0.0
				c.modulate.a = 1.0
				c.self_modulate = Color(1, 1, 1, c.self_modulate.a)
				continue
			if side == 1: # up out of the planet, turning to face, a little past and back; the engraving lit as it comes
				var flip := _out(clampf(e / 0.6, 0.0, 1.0))
				c.position = home + Vector2(0, (1.0 - _out(e)) * RISE)
				c.scale = Vector2(maxf(0.02, flip), 0.85 + 0.15 * _back(e))
				c.modulate.a = clampf(e * 3.0, 0.0, 1.0)
				var lit := 1.0 + 0.9 * sin(PI * clampf(e * 1.2, 0.0, 1.0))
				c.self_modulate = Color(lit, lit, lit * 0.95, c.self_modulate.a)
				if e > 0.0 and _u_rate > 0.0 and not _cued.has("card%d" % g):
					_cue("card", "card%d" % g)
					_fx.burst(_fx_at(c, Vector2(0.5, 1.0)), dust, 12, 260.0)
			else: # out of the hold's back into the berth
				c.position = home + Vector2(0, -(1.0 - _out(e)) * 40.0)
				c.scale = Vector2.ONE * (0.7 + 0.3 * _back(e))
				c.modulate.a = clampf(e * 2.5, 0.0, 1.0)
				if e > 0.0 and _u_rate > 0.0:
					_cue("berth", "berth%d" % g)
	if lr > 0.0 and lr < 1.0:
		for ln in _lines: # the glint on each drawing tip
			_fx.glint((ln as _Line).tip_global(), dust.lerp(Color.WHITE, 0.6))


## A point of card c (fractions of its size) in the effects layer's space.
func _fx_at(c: Control, f: Vector2) -> Vector2:
	return _fx.get_global_transform().affine_inverse() * (c.get_global_transform() * (c.size * f))


func _canvas(c: Control) -> Rect2:
	var t := c.get_global_transform()
	return Rect2(t * Vector2.ZERO, t.basis_xform(c.size))


## A traded card flies from where it was over the line to its card on the other half (which waits faded).
func _launch_flyer(from_side: int, g: int, from: Rect2) -> void:
	var f := GoodsCard.new()
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var src := _rows[from_side][g]["panel"] as GoodsCard
	f.good = g
	f.metal = src.metal
	f.price = src.price
	f.price_color = src.price_color
	f.state = GoodsCard.PENDING
	_holder.add_child(f)
	_holder.move_child(f, _stage.get_index()) # (under the models)
	var hinv := _holder.get_global_transform().affine_inverse()
	f.position = hinv * from.position
	f.size = hinv.basis_xform(from.size)
	_fly.append({"card": f, "from": from, "side": 1 - from_side, "g": g, "t": 0.0, "crossed": false})


func _flyer(side: int, g: int) -> GoodsCard:
	for f in _fly:
		if f["side"] == side and f["g"] == g:
			return f["card"] as GoodsCard
	return null


func _step_flyers(delta: float) -> void:
	if _fly.is_empty():
		return
	var hinv := _holder.get_global_transform().affine_inverse()
	var glow: Color = Skins.pal(port.skin)["glow"]
	for f in _fly.duplicate():
		f["t"] = float(f["t"]) + delta / CROSS_TIME
		var t := clampf(f["t"], 0.0, 1.0)
		var to_card := _rows[f["side"]][f["g"]]["panel"] as GoodsCard
		var to := _canvas(to_card) if to_card.is_visible_in_tree() else (f["from"] as Rect2)
		to_card.modulate.a = 0.0 if t < 1.0 else 1.0
		var from: Rect2 = f["from"]
		var e := t * t * (3.0 - 2.0 * t)
		var pos := from.position.lerp(to.position, e) + Vector2(-sin(PI * t) * 30.0 * _ui_px(), 0)
		var sz := from.size.lerp(to.size, e) * (1.0 + 0.12 * sin(PI * t))
		var card := f["card"] as GoodsCard
		card.position = hinv * pos
		card.size = hinv.basis_xform(sz)
		card.rotation = sin(PI * t) * -0.12
		if t >= 0.5 and not f["crossed"]:
			f["crossed"] = true
			_cue("cross", "cross%d" % _fly.find(f))
			_fx.burst(hinv * (pos + sz * 0.5), glow.lerp(Color.WHITE, 0.4), 16, 340.0)
		if t >= 1.0:
			_cue("land", "land%d" % f["g"])
			card.queue_free()
			_fly.erase(f)
	if _fly.is_empty():
		_cued.clear()


## Sparks and glints: the glow sprite (assets/fx/glow.png), added, moved and faded on the CPU.
class _Fx extends Control:
	var _tex: Texture2D = preload("res://assets/fx/glow.png")
	var _p: Array = [] # [pos, vel, life, max life, colour, size]
	var _glints: Array = [] # [pos, colour] for this frame

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m

	func burst(at: Vector2, col: Color, n: int, speed: float) -> void:
		for i in n:
			var a := randf_range(PI * 1.05, PI * 1.95) # (mostly up and out)
			var v := Vector2(cos(a), sin(a)) * speed * randf_range(0.35, 1.0)
			var life := randf_range(0.35, 0.7)
			_p.append([at, v, life, life, col, randf_range(14.0, 30.0)])
		if _p.size() > 160:
			_p = _p.slice(_p.size() - 160)

	func glint(at: Vector2, col: Color) -> void:
		_glints.append([get_global_transform().affine_inverse() * at, col])

	func _process(delta: float) -> void:
		if _p.is_empty() and _glints.is_empty():
			if visible:
				queue_redraw()
			return
		for q in _p:
			q[0] += q[1] * delta
			q[1] = (q[1] as Vector2) * (1.0 - 2.5 * delta) + Vector2(0, 220.0 * delta)
			q[2] -= delta
		_p = _p.filter(func(q: Array) -> bool: return q[2] > 0.0)
		queue_redraw()

	func _draw() -> void:
		for q in _p:
			var k: float = q[2] / q[3]
			var c: Color = q[4]
			c.a = k
			var r: float = q[5] * (0.5 + 0.5 * k)
			draw_texture_rect(_tex, Rect2(q[0] - Vector2(r, r), Vector2(r, r) * 2.0), false, c)
		for g in _glints:
			var c: Color = g[1]
			draw_texture_rect(_tex, Rect2(g[0] - Vector2(34, 34), Vector2(68, 68)), false, c)
			draw_texture_rect(_tex, Rect2(g[0] - Vector2(70, 8), Vector2(140, 16)), false, c * Color(1, 1, 1, 0.7))
		_glints.clear()
