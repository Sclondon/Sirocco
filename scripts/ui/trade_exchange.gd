class_name TradeExchange
extends VBoxContainer
## The market page as an exchange (the user, 2026-12-22: "I also want the trading to be more like where one side shows
## the items in your cargo hold and the other shows the shops items and you can drag back and forth and then approve
## the exchange"). Replaces the stall of bays (PortUI's old market and dock, kept but no longer shown).
##
## Since the user's "Can we have the divide of cargo / shop be horizontal instead" and "your cargo is on top, and the
## planets items below, as they should be on top of the planet begind th ui" (2026-12-22): your hold is the upper
## half, over the sky, the shop the lower half, its goods over the planet seen through the glass; PortView lines the
## planet's horizon up with the line between them (`split_y`). Each half is full width, its goods tiles (the turning
## full-colour hologram on top, name, grade pips, price; the hold's count on the model's corner) in rows; a half with
## more goods than fit scrolls sideways. A tap moves one across; an up or down pull picks a good up and carries it to
## the other half (down sells, up buys); a sideways pull scrolls. Nothing changes hands yet: what is moved shows lit on
## the other half with its count, and the good last moved gets - / + / all in one strip on the dividing line (tiles
## are too small for thumb-sized keys, and the strip keeps them from jumping about). Below: one running total (what
## you pay or get), your money after and the hold space after, a clear key and one approve key, which does the whole
## exchange at once (sales first, so they pay for the buying), never half of it. Approve is off while money or space
## would go below zero, showing the coin or the crate in red. Leaving the port drops what is pending.
##
## Held sideways the page is short and wide, so the halves stand side by side (hold left, shop right) and the axes
## swap: a sideways pull carries, an up-down pull scrolls; the strip sits under both. Prices are worked out over the
## whole exchange in the order RunState trades (each unit steps the price by RunState.STEP), so splitting an exchange
## gives exactly the same sums. The row layout before this is retired in scripts/ui/retired/trade_exchange_rows_v1.gd.txt.
## Layout, symbols, the amount control and the drag rules are Claude's picks.

signal changed # anything pending or traded changed (PortUI refreshes its header)

const HOLD_TOP := true # the hold above the shop (the user's call); false swaps them
const DRAG_START := 16.0 # UI units toward the other half before a good is picked up
const TAP := 12.0 # less than this from where the finger came down is a tap
const SCROLL_START := 14.0 # UI units along a half before it scrolls under the finger
const SCROLL_DEAD := 100000 # (the ScrollContainer's own drag is off: the tiles scroll it, so drag and scroll share one rule)
const TILE_W := 150.0 # the narrowest a tile gets (more across when the half is wider)
const TILE_H := 140.0 # the shortest a tile gets
const TILE_H_MAX := 180.0
const GAP := 8.0
const STRIP_H := 104.0 # the dividing strip: always this tall, so the halves never jump
const KEY := 96.0 # its keys (thumb-sized: 52 px on a 390-wide phone)

var port: PortUI
var pending: Array[int] = [] # per good: + buying, - selling
var stacked := true # hold above shop (false: side by side, held sideways)

var _cols: Array[Dictionary] = [] # 0 hold, 1 shop: {"panel", "scroll", "list", "glow", "box", "head"}
var _rows: Array = [[], []] # [side][good] -> tile dict ("panel" is the tile)
var _split: BoxContainer
var _strip: PanelContainer
var _strip_row: HBoxContainer
var _strip_line: Control
var _strip_pic: TextureRect
var _strip_dir: Icon
var _strip_n: Label
var _strip_all: Button
var _sel := -1 # the good the strip's keys work on (the last one moved)
var _stage: HoloStage
var _bar: Control
var _pay_icon: Icon
var _pay_l: Label
var _after_l: Label
var _space_l: Label
var _space_icon: Icon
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
	_build_bar()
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
	_holder.add_child(_stage)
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
	var panel := PanelContainer.new()
	panel.name = "Hold" if side == 0 else "Shop"
	panel.theme_type_variation = "Inset"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := BoxContainer.new()
	panel.add_child(_ign(box))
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
	# lit while a good is carried toward this half
	var glow := ColorRect.new()
	glow.color = Color(1, 0.8, 0.4, 0.0)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(glow)
	# the half's symbol sits on its corner, over the frame, so it takes no room from the tiles
	var over := Control.new()
	panel.add_child(_ign(over))
	var head := Icon.make("crate" if side == 0 else "market", 40)
	head.position = Vector2(-30, -30)
	over.add_child(head)
	_cols.append({"panel": panel, "scroll": scroll, "list": list, "glow": glow, "box": box, "head": head})


func _build_tile(side: int, g: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = "%s%d" % ["H" if side == 0 else "S", g]
	panel.theme_type_variation = "BayPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.visible = false
	panel.gui_input.connect(_tile_input.bind(side, g, panel))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	panel.add_child(_ign(col))
	var spot := Control.new() # the hologram stands here
	spot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_ign(spot))
	# the hold's count on the model's top left, what is moved here (lit) on its top right
	var count := _label(34)
	count.position = Vector2(-4, -10)
	spot.add_child(count)
	var moved := _label(36, HORIZONTAL_ALIGNMENT_RIGHT)
	moved.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	moved.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	moved.offset_left = -80
	moved.offset_right = 4
	moved.offset_top = -10
	spot.add_child(moved)
	var nr := HBoxContainer.new()
	nr.add_theme_constant_override("separation", 4)
	nr.alignment = BoxContainer.ALIGNMENT_CENTER
	var n := _label(32, HORIZONTAL_ALIGNMENT_CENTER)
	n.text = String(Data.GOODS[g]["name"])
	nr.add_child(n)
	if Data.grade(g) > 0:
		var pips := Pips.new()
		pips.count = Data.grade(g)
		pips.col = Data.good_color(g)
		pips.custom_minimum_size = Vector2(18.0 * pips.count + 2, 30)
		nr.add_child(_ign(pips))
	col.add_child(_ign(nr))
	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 4)
	pr.alignment = BoxContainer.ALIGNMENT_CENTER
	pr.add_child(Icon.make("coin", 28))
	var price := _label(34)
	pr.add_child(price)
	col.add_child(_ign(pr))
	return {"panel": panel, "spot": spot, "price": price, "count": count, "moved": moved}


func _strip_key(k: String) -> Button:
	var b := Icon.button(k, Vector2(KEY, KEY))
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b


## The dividing strip: the amount keys for the good last moved, else a plain line.
func _build_strip() -> void:
	_strip = PanelContainer.new()
	_strip.name = "Strip"
	_strip.custom_minimum_size = Vector2(0, STRIP_H)
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_strip_line = HSeparator.new()
	_strip_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_strip.add_child(_ign(_strip_line))
	_strip_row = HBoxContainer.new()
	_strip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_strip_row.add_theme_constant_override("separation", 8)
	_strip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(_strip_row)
	_strip_pic = TextureRect.new()
	_strip_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_strip_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_strip_pic.custom_minimum_size = Vector2(84, 84)
	_strip_pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_strip_row.add_child(_ign(_strip_pic))
	_strip_dir = Icon.make("up", 44)
	_strip_dir.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_strip_row.add_child(_strip_dir)
	var minus := _strip_key("minus")
	minus.name = "Minus"
	_strip_n = _label(40, HORIZONTAL_ALIGNMENT_CENTER)
	_strip_n.custom_minimum_size = Vector2(76, 0)
	var plus := _strip_key("plus")
	plus.name = "Plus"
	_strip_all = _strip_key("all_in")
	_strip_all.name = "All"
	for c in [minus, _strip_n, plus, _strip_all]:
		_strip_row.add_child(c)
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


func _build_bar() -> void:
	var bar := PanelContainer.new() # (the kit's ceramic frame)
	bar.name = "Total"
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	bar.add_child(_ign(row))
	var nums := VBoxContainer.new()
	nums.add_theme_constant_override("separation", 0)
	nums.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_ign(nums))
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 6)
	_pay_icon = Icon.make("coin", 38)
	r1.add_child(_pay_icon)
	_pay_l = _label(40)
	_pay_l.custom_minimum_size = Vector2(120, 0)
	r1.add_child(_pay_l)
	r1.add_child(Icon.make("right", 26))
	r1.add_child(Icon.make("coin", 38))
	_after_l = _label(40)
	r1.add_child(_after_l)
	nums.add_child(_ign(r1))
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 6)
	_space_icon = Icon.make("crate", 36)
	r2.add_child(_space_icon)
	_space_l = _label(38)
	r2.add_child(_space_l)
	nums.add_child(_ign(r2))
	_clear_b = Icon.button("cross", Vector2(100, 100))
	_clear_b.name = "Clear"
	_clear_b.theme_type_variation = "RoundButton"
	_clear_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clear_b.focus_mode = Control.FOCUS_NONE
	_clear_b.pressed.connect(clear)
	row.add_child(_clear_b)
	_ok_b = Button.new()
	_ok_b.name = "Approve"
	_ok_b.theme_type_variation = "Seal" # the approve seal: teal glass when it can be pressed
	_ok_b.focus_mode = Control.FOCUS_NONE
	_ok_b.custom_minimum_size = Vector2(124, 124)
	_ok_icon = Icon.make("check", 60)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(_ok_icon)
	_ok_b.add_child(_ign(c))
	_ok_b.pressed.connect(approve)
	row.add_child(_ok_b)
	_bar = bar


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


## Stacked, the page's height in rows of tiles is shared out: the hold one row (two on tall screens), the shop the
## rest (three rows show all nine goods on a phone); each half's height follows its rows, so tiles are alike in both.
func _share() -> void:
	var pad := 52.0 # (an Inset's glass margins, top and bottom)
	var room := size.y - _bar.get_combined_minimum_size().y - STRIP_H - get_theme_constant("separation") - pad * 2.0
	var rows := maxi(2, int((room + GAP * 2.0) / (TILE_H + GAP)))
	var hold := 2 if rows >= 6 else 1
	var shop := rows - hold
	for side in 2:
		var n := hold if side == 0 else shop
		(_cols[side]["panel"] as Control).size_flags_stretch_ratio = n * (TILE_H + GAP) - GAP + pad


func _place_parts() -> void:
	for c in [_cols[0]["panel"], _cols[1]["panel"], _strip]:
		if c.get_parent() != null:
			c.get_parent().remove_child(c)
	var first: int = 0 if HOLD_TOP else 1
	_split.vertical = stacked
	_split.add_theme_constant_override("separation", 0 if stacked else 10)
	_split.add_child(_cols[first]["panel"])
	if stacked:
		_split.add_child(_strip)
	_split.add_child(_cols[1 - first]["panel"])
	if not stacked:
		add_child(_strip)
		move_child(_strip, _split.get_index() + 1)
	for side in 2:
		var d: Dictionary = _cols[side]
		(d["box"] as BoxContainer).vertical = not stacked
		(d["panel"] as Control).size_flags_stretch_ratio = 1.0 # (stacked: _share sets them by rows)
		var sc := d["scroll"] as ScrollContainer
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if stacked else ScrollContainer.SCROLL_MODE_DISABLED
		sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if stacked else ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_lay(side)


## Lays out a half's tiles: stacked, as many rows as its height takes and as many across as its width takes, more
## running off sideways (scrolled); side by side, as many across as fit and rows running down.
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
	var across := maxi(1, int((w + GAP) / (TILE_W + GAP)))
	var tw := (w - GAP * (across - 1)) / across
	var th: float
	var per_row: int
	if stacked:
		var rows := maxi(1, int((h + GAP) / (TILE_H + GAP)))
		th = minf((h - GAP * (rows - 1)) / rows, TILE_H_MAX)
		per_row = maxi(across, ceili(float(n) / rows))
		if per_row > across:
			tw = maxf(TILE_W * 0.9, tw * 0.88) # (a peek of the next tile shows there is more sideways)
	else:
		th = clampf(tw * 1.25, TILE_H, TILE_H_MAX)
		per_row = across
	for g in Data.GOODS.size():
		(_rows[side][g]["panel"] as Control).visible = false
	for k in n:
		var t := _rows[side][goods[k]]["panel"] as Control
		t.visible = true
		t.position = Vector2((k % per_row) * (tw + GAP), (k / per_row) * (th + GAP))
		t.size = Vector2(tw, th)
	if n == 0:
		list.custom_minimum_size = Vector2.ZERO
	else:
		# only the scrolled way asks for room (the other way the tiles were fitted to the half: asking for it too would
		# make the half claim its whole content's height from the box and squeeze the other half)
		var used := mini(n, per_row)
		list.custom_minimum_size = Vector2(used * (tw + GAP) - GAP, 0.0) if stacked \
				else Vector2(0.0, ceili(float(n) / per_row) * (th + GAP) - GAP)


## Where the line between hold and shop is on the screen (canvas pixels), for PortView's horizon; -1 when not shown.
func split_y() -> float:
	if not is_visible_in_tree() or not stacked:
		return -1.0
	return _strip.get_global_rect().get_center().y


# ---------------------------------------------------------------- the exchange

func _run() -> RunState:
	return port.main.run


## The whole exchange's sums: pay (+ you pay, - you get), gold and space after, and whether each holds up. Sales are
## worked first, as approve() trades them, each unit stepping its price as RunState.sell / buy do.
func quote() -> Dictionary:
	var run := _run()
	var p := port.planet
	var keep: Array = (run.factors[p] as Array).duplicate()
	var got := 0
	var paid := 0
	var net := 0
	for g in pending.size():
		for k in maxi(0, -pending[g]):
			run.factors[p][g] = float(run.factors[p][g]) / RunState.STEP
			got += run.price(p, g)
		net += pending[g]
	for g in pending.size():
		for k in maxi(0, pending[g]):
			paid += run.price(p, g)
			run.factors[p][g] = float(run.factors[p][g]) * RunState.STEP
	run.factors[p] = keep
	var gold_after := run.gold + got - paid
	var space_after := run.space() - net
	return {"pay": paid - got, "gold": gold_after, "space": space_after, "gold_ok": gold_after >= 0,
		"space_ok": space_after >= 0, "any": pending.any(func(n: int) -> bool: return n != 0)}


## Does the whole exchange, or nothing.
func approve() -> bool:
	var q := quote()
	if not q["any"] or not q["gold_ok"] or not q["space_ok"]:
		return false
	var run := _run()
	var p := port.planet
	for g in pending.size():
		for k in maxi(0, -pending[g]):
			run.sell(p, g)
	for g in pending.size():
		for k in maxi(0, pending[g]):
			run.buy(p, g)
	clear()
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
		pending[g] += 1
	_sel = g
	changed.emit()
	refresh()
	return true


func _nudge(g: int, d: int) -> void:
	var run := _run()
	var n := pending[g] + d
	if n < -run.cargo[g]:
		return
	pending[g] = n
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
		for k in 400:
			pending[g] += 1
			var q := quote()
			if not q["gold_ok"] or not q["space_ok"]:
				pending[g] -= 1
				break
	_sel = g
	changed.emit()
	refresh()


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
		(h["count"] as Label).text = str(keep) if keep > 0 else ""
		var sell := port.sell_price(g)
		(h["price"] as Label).text = str(sell)
		(h["price"] as Label).modulate = (pal["cheap"] if sell > run.avg_paid(g) else pal["dear"]) if run.cargo[g] > 0 else Color(1, 1, 1, 0.75)
		_lit(h, p > 0, p, pal)
		# shop: every good it trades, its price, and what you are selling it (lit)
		var s: Dictionary = _rows[1][g]
		shown[1].append(g)
		var buy := run.price(port.planet, g)
		(s["price"] as Label).text = str(buy)
		var ratio := float(buy) / Data.good_base(g)
		(s["price"] as Label).modulate = pal["cheap"] if ratio < 0.8 else (pal["dear"] if ratio > 1.3 else Color.WHITE)
		(s["count"] as Label).text = ""
		_lit(s, p < 0, -p, pal)
	for side in 2:
		if shown[side] != _shown[side]:
			_shown[side] = shown[side]
			_lay(side)
	_refresh_strip(pal)
	var q := quote()
	var pay: int = q["pay"]
	_pay_l.text = ("-%d" % pay) if pay > 0 else ("+%d" % -pay)
	_pay_l.modulate = pal["dear"] if pay > 0 else (pal["cheap"] if pay < 0 else pal["text"])
	_after_l.text = str(q["gold"])
	_after_l.modulate = pal["text"] if q["gold_ok"] else pal["dear"]
	_space_l.text = "%d/%d" % [run.capacity() - int(q["space"]), run.capacity()]
	_space_l.modulate = pal["text"] if q["space_ok"] else pal["dear"]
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


func _refresh_strip(pal: Dictionary) -> void:
	if _sel < 0 or pending[_sel] == 0:
		_sel = -1
		for g in pending.size():
			if pending[g] != 0:
				_sel = g
	var on := _sel >= 0
	_strip_row.visible = on
	_strip_line.visible = not on
	if not on:
		return
	var p := pending[_sel]
	var path := "res://assets/ui/goods/%s.png" % String(Data.GOODS[_sel]["name"]).to_lower()
	_strip_pic.texture = load(path) if ResourceLoader.exists(path) else null
	# which way it goes on screen: buying runs toward the hold, selling toward the shop
	var toward_first := (p > 0) == HOLD_TOP
	var arrow := ("tri_up" if toward_first else "tri_down") if stacked else ("left" if toward_first else "right")
	_strip_dir.set_kind(arrow, pal["buy_text"] if p > 0 else pal["text"])
	_strip_n.text = str(absi(p))
	for c in _strip_all.get_children():
		if c is Icon:
			(c as Icon).set_kind("all_in" if toward_first else "all_out", Icon.AMBER)


func _lit(r: Dictionary, on: bool, n: int, pal: Dictionary) -> void:
	(r["moved"] as Label).text = ("+%d" % n) if on else ""
	(r["moved"] as Label).modulate = pal["buy_text"]
	(r["panel"] as Control).theme_type_variation = "SlotLit" if on else "BayPanel"


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _stage == null:
		return
	var inv := _stage.get_global_transform().affine_inverse()
	for side in 2:
		var clip := (_cols[side]["scroll"] as Control).get_global_rect()
		for g in Data.GOODS.size():
			var i := side * Data.GOODS.size() + g
			var r: Dictionary = _rows[side][g]
			var spot := r["spot"] as Control
			if _carrying and side == _down_side and g == _down_g:
				# the carried good rides above the finger, a little bigger
				_stage.place(i, inv * (_finger - Vector2(0, 120) * _ui_px()), maxf(spot.size.y, 110.0) * 1.4)
				continue
			var rect := spot.get_global_rect()
			var on := (r["panel"] as Control).is_visible_in_tree() and clip.size.x > 8.0 and clip.size.y > 8.0 and clip.grow(-4).has_point(rect.get_center())
			# (a little bigger than its spot, standing up into the tile's top margin)
			var mid := rect.get_center() - Vector2(0, rect.size.y * 0.08)
			_stage.place(i, inv * mid, minf(rect.size.y * (1.12 if stacked else 0.95), rect.size.x * 0.72) if on else 0.0)
	_stage.pick(_down_side * Data.GOODS.size() + _down_g if _carrying else -1)
	for side in 2:
		var glow := _cols[side]["glow"] as ColorRect
		var want := 0.0
		if _carrying and side == 1 - _down_side:
			want = 0.28 if _over(side, _finger) else 0.12
		glow.color = Color(Skins.pal(port.skin)["glow"], lerpf(glow.color.a, want, minf(1.0, delta * 14.0)))


func set_glow(c: Color) -> void:
	_stage.set_glow(c)


## Grade pips: one to three dots in the good's colour.
class Pips extends Control:
	var count := 1
	var col := Color.WHITE

	func _draw() -> void:
		for i in count:
			var c := Vector2(10.0 + i * 18.0, size.y * 0.5)
			draw_circle(c, 8.0, Color(0, 0, 0, 0.6))
			draw_circle(c, 6.0, col.lightened(0.25))
