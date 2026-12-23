class_name TradeExchange
extends VBoxContainer
## The market page as an exchange (the user, 2026-12-22: "I also want the trading to be more like where one side shows
## the items in your cargo hold and the other shows the shops items and you can drag back and forth and then approve
## the exchange"). Replaces the stall of bays (PortUI's old market and dock, kept but no longer shown).
##
## Left, your hold; right, the shop. Every good is its turning full-colour hologram (one HoloStage over the page) with
## its count and price, spice with its grade pips. Pull a good sideways across to the other side, or tap it, to move
## one; nothing changes hands yet. What is moved shows on the other side as a pending stack (lit) with - / + and an
## "all" end (all you hold, or as many as fit), and can be pulled back. Below: one running total (what you pay or get),
## your money after and the hold space after, a clear key and one approve key, which does the whole exchange at once
## (sales first, so they pay for the buying), never half of it. Approve is off while money or space would go below
## zero, showing the coin or the crate in red. Leaving the port drops what is pending.
##
## Drag and scroll share the lists, one rule for touch and mouse: an up-down pull past SCROLL_START scrolls the list,
## a sideways pull past DRAG_START picks the good up; whichever comes first holds until the finger lifts. The good rides above the finger, and the side it will land
## on lights up. Prices are worked out over the whole exchange in the order RunState trades (each unit steps the price
## by RunState.STEP), so splitting an exchange gives exactly the same sums.
## Layout, symbols, the amount control and the drag rules are Claude's picks.

signal changed # anything pending or traded changed (PortUI refreshes its header)

const DRAG_START := 16.0 # UI units sideways before a good is picked up
const TAP := 12.0 # less than this from where the finger came down is a tap
const SCROLL_START := 14.0 # UI units up or down before a list scrolls under the finger
const SCROLL_DEAD := 100000 # (the ScrollContainer's own drag is off: the rows scroll it, so drag and scroll share one rule)
const ROW_H := 124.0
const SPOT := 120.0 # the hologram spot in a row (was 100; bigger at the goods agent's ask, 2026-12-22)

var port: PortUI
var pending: Array[int] = [] # per good: + buying, - selling

var _backs: Array[TextureRect] = [] # the wells' backdrops, in the market's own look
var _cols: Array[Dictionary] = [] # 0 hold, 1 shop: {"panel", "scroll", "list", "glow"}
var _rows: Array = [[], []] # [side][good] -> row dict
var _stage: HoloStage
var _pay_icon: Icon
var _pay_l: Label
var _after_l: Label
var _space_l: Label
var _space_icon: Icon
var _clear_b: Button
var _ok_b: Button
var _ok_icon: Icon
# the finger: which row it came down on, where, and whether it is carrying a good
var _down_side := -1
var _down_g := -1
var _down_at := Vector2.ZERO
var _finger := Vector2.ZERO
var _carrying := false
var _scrolling := false
var _scroll_from := 0


func _init() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for g in Data.GOODS.size():
		pending.append(0)
	var both := HBoxContainer.new()
	both.add_theme_constant_override("separation", 10)
	both.size_flags_vertical = Control.SIZE_EXPAND_FILL
	both.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(both)
	for side in 2:
		both.add_child(_build_col(side))
	_build_bar()
	_stage = HoloStage.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.top_level = false
	var names: Array = []
	for side in 2:
		for g in Data.GOODS.size():
			names.append(String(Data.GOODS[g]["name"]))
	_stage.set_goods(names, Color(1.0, 0.75, 0.35))
	# the stage floats over the whole page (not in the box's flow)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(_stage)
	_holder = holder


var _holder: Control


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


func _build_col(side: int) -> Control:
	var panel := PanelContainer.new()
	panel.name = "Hold" if side == 0 else "Shop"
	panel.theme_type_variation = "Inset"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# the well's backdrop shows faintly behind the rows (the empty part of a column is not a void)
	var back := TextureRect.new()
	back.texture = Kit.back()
	back.stretch_mode = TextureRect.STRETCH_TILE
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.modulate = Color(1.4, 1.3, 1.2, 0.5)
	_backs.append(back)
	panel.add_child(_ign(back))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(_ign(col))
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(Icon.make("crate" if side == 0 else "market", 50))
	col.add_child(_ign(head))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.scroll_deadzone = SCROLL_DEAD
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(list)
	for g in Data.GOODS.size():
		var r := _build_row(side, g)
		list.add_child(r["panel"])
		_rows[side].append(r)
	# lit while a good is carried toward this side
	var glow := ColorRect.new()
	glow.color = Color(1, 0.8, 0.4, 0.0)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(glow)
	_cols.append({"panel": panel, "scroll": scroll, "list": list, "glow": glow})
	return panel


func _build_row(side: int, g: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = "%s%d" % ["H" if side == 0 else "S", g]
	panel.theme_type_variation = "BayPanel"
	panel.custom_minimum_size = Vector2(0, ROW_H)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.gui_input.connect(_row_input.bind(side, g, panel))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	panel.add_child(_ign(col))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	col.add_child(_ign(top))
	var spot := Control.new()
	spot.custom_minimum_size = Vector2(SPOT * 0.9, SPOT)
	top.add_child(_ign(spot))
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(_ign(info))
	var nr := HBoxContainer.new()
	nr.add_theme_constant_override("separation", 4)
	var n := _label(34)
	n.text = String(Data.GOODS[g]["name"])
	n.clip_text = true
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nr.add_child(n)
	if Data.grade(g) > 0:
		var pips := Pips.new()
		pips.count = Data.grade(g)
		pips.col = Data.good_color(g)
		pips.custom_minimum_size = Vector2(18.0 * pips.count + 6, 30)
		nr.add_child(_ign(pips))
	info.add_child(_ign(nr))
	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 4)
	pr.add_child(Icon.make("coin", 30))
	var price := _label(36)
	pr.add_child(price)
	info.add_child(_ign(pr))
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 4)
	cr.add_child(Icon.make("crate", 28))
	var count := _label(34)
	cr.add_child(count)
	info.add_child(_ign(cr))
	# the pending stack's amount: - n + and all (only on a row holding what was moved to this side)
	var amt := HBoxContainer.new()
	amt.add_theme_constant_override("separation", 6)
	amt.alignment = BoxContainer.ALIGNMENT_CENTER
	var minus := _small("minus")
	var moved := _label(36, HORIZONTAL_ALIGNMENT_CENTER)
	moved.custom_minimum_size = Vector2(56, 0)
	var plus := _small("plus")
	var all := _small("all_in" if side == 0 else "all_out")
	for c in [minus, moved, plus, all]:
		amt.add_child(c)
	col.add_child(amt)
	# on the hold side the stack is goods being bought (+), on the shop side goods being sold (- in `pending`)
	var sgn := 1 if side == 0 else -1
	minus.pressed.connect(func() -> void: _nudge(g, -sgn))
	plus.pressed.connect(func() -> void: _nudge(g, sgn))
	all.pressed.connect(func() -> void: _all(side, g))
	return {"panel": panel, "spot": spot, "price": price, "count": count, "amt": amt, "moved": moved,
		"plus": plus, "minus": minus, "all": all, "cr": cr}


func _small(k: String) -> Button:
	var b := Icon.button(k, Vector2(64, 64))
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b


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
	changed.emit()
	refresh()
	return true


func _nudge(g: int, d: int) -> void:
	var run := _run()
	var n := pending[g] + d
	if n < -run.cargo[g]:
		return
	pending[g] = n
	changed.emit()
	refresh()


## The stack's far end: on the shop side sell all you hold of it; on the hold side buy as many as money and space allow.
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
	changed.emit()
	refresh()


# ---------------------------------------------------------------- the finger

func _row_input(e: InputEvent, side: int, g: int, panel: Control) -> void:
	var local: Vector2 = e.position if "position" in e else Vector2.ZERO
	var at: Vector2 = panel.get_global_transform() * local
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down_side = side
			_down_g = g
			_down_at = at
			_finger = at
			_carrying = false
			_scrolling = false
			_scroll_from = (_cols[side]["scroll"] as ScrollContainer).scroll_vertical
		elif _down_side == side and _down_g == g and not _carrying: # (a carried good is dropped in _input)
			if not _scrolling and at.distance_to(_down_at) < TAP * _ui_px():
				move(side, g)
			_carrying = false
			_down_side = -1
			refresh()
	elif e is InputEventMouseMotion and _down_side == side and _down_g == g:
		_finger = at
		var d: Vector2 = (at - _down_at) / _ui_px()
		if not _carrying and not _scrolling:
			if absf(d.x) > DRAG_START and absf(d.x) >= absf(d.y) * 0.8:
				_carrying = true # a sideways pull picks the good up
			elif absf(d.y) > SCROLL_START and absf(d.y) > absf(d.x) * 1.25:
				_scrolling = true # an up-down pull scrolls its list
		if _scrolling:
			(_cols[side]["scroll"] as ScrollContainer).scroll_vertical = _scroll_from - roundi(d.y)
		panel.accept_event()


## Canvas pixels per UI unit (the port's body is scaled on small screens).
func _ui_px() -> float:
	return get_global_transform().get_scale().x


func _input(e: InputEvent) -> void:
	# a carried good keeps following the finger even outside its own row
	if _carrying and e is InputEventMouseMotion:
		_finger = (e as InputEventMouseMotion).position
	elif _carrying and e is InputEventMouseButton and not e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var at: Vector2 = (e as InputEventMouseButton).position
		var to := 1 - _down_side
		if (_cols[to]["panel"] as Control).get_global_rect().has_point(at):
			move(_down_side, _down_g)
		_carrying = false
		_down_side = -1
		refresh()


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
	for g in Data.GOODS.size():
		pending[g] = maxi(pending[g], -run.cargo[g]) # (the tank may have taken hold spice meanwhile)
		var p := pending[g]
		# hold: what you keep of it (and what is coming in, as its stack)
		var h: Dictionary = _rows[0][g]
		var keep := run.cargo[g] + mini(p, 0)
		(h["panel"] as Control).visible = keep > 0 or p > 0
		(h["count"] as Label).text = str(keep)
		(h["cr"] as Control).modulate.a = 1.0 if keep > 0 else 0.35
		var sell := port.sell_price(g)
		(h["price"] as Label).text = str(sell)
		(h["price"] as Label).modulate = (pal["cheap"] if sell > run.avg_paid(g) else pal["dear"]) if run.cargo[g] > 0 else Color(1, 1, 1, 0.75)
		_stack(h, p > 0, p)
		# shop: every good it trades, its price, and what you are selling it as a stack
		var s: Dictionary = _rows[1][g]
		var buy := run.price(port.planet, g)
		(s["price"] as Label).text = str(buy)
		var ratio := float(buy) / Data.good_base(g)
		(s["price"] as Label).modulate = pal["cheap"] if ratio < 0.8 else (pal["dear"] if ratio > 1.3 else Color.WHITE)
		(s["cr"] as Control).visible = false
		_stack(s, p < 0, -p)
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


func _stack(r: Dictionary, on: bool, n: int) -> void:
	(r["amt"] as Control).visible = on
	(r["moved"] as Label).text = "+%d" % n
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
				_stage.place(i, inv * (_finger - Vector2(0, 120) * _ui_px()), SPOT * 1.6)
				continue
			var rect := spot.get_global_rect()
			var on := (r["panel"] as Control).is_visible_in_tree() and clip.size.x > 8.0 and clip.size.y > 8.0 and clip.grow(-4).has_point(rect.get_center())
			_stage.place(i, inv * rect.get_center(), minf(spot.size.y, spot.size.x * 1.1) if on else 0.0)
	_stage.pick(_down_side * Data.GOODS.size() + _down_g if _carrying else -1)
	for side in 2:
		var glow := _cols[side]["glow"] as ColorRect
		var want := 0.0
		if _carrying and side == 1 - _down_side:
			want = 0.28 if (_cols[side]["panel"] as Control).get_global_rect().has_point(_finger) else 0.12
		glow.color = Color(Skins.pal(port.skin)["glow"], lerpf(glow.color.a, want, minf(1.0, delta * 14.0)))


func set_glow(c: Color) -> void:
	_stage.set_glow(c)
	for b in _backs:
		b.texture = Kit.back(port.skin if port != null else "desert")


## Grade pips: one to three dots in the good's colour.
class Pips extends Control:
	var count := 1
	var col := Color.WHITE

	func _draw() -> void:
		for i in count:
			var c := Vector2(10.0 + i * 18.0, size.y * 0.5)
			draw_circle(c, 8.0, Color(0, 0, 0, 0.6))
			draw_circle(c, 6.0, col.lightened(0.25))
